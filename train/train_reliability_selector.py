#!/usr/bin/env python3
"""Train the neural AMG model with a learned fallback (learned_reliability_<set>.model; "Neural choice" in
the table), one Flow model file per training set: all5 and the five hold-out sets noSPE11A, noSPE11B,
noSPE9, noNORNE, noSMEAHEIA.

What the model is.  The Seed 0 neural AMG model of the same set (5in_lodo_<set>_p1, inputs 25 1 21 24 4)
with its weights copied unchanged, and three more inputs that say whether the linear system looks like one
of the training decks: slot 5 (nonzeros per matrix row), slot 11 (block size) and slot 14 (number of
phases).
  - On a familiar system the file returns the Seed 0 model's scores, so Flow picks the AMG setting as with
    the Seed 0 model.
  - On an unfamiliar system it picks between the tuned setting (prolongation damping 1.3, coarsen target
    1200) and Flow's default setting.

What is fitted here.
  - Familiarity: the centre of the three inputs on each training deck and a weighted distance to it, fitted so
    that a deck's own states are near its centre and the other decks' centres are far.
  - Fallback: the gain of the tuned setting over the default on each training deck (mean of
    log(default time / tuned time) over the deck's windows in training_windows.csv), joined by straight lines
    in slot 5 and held constant outside the training range.  Tuned is picked where the gain is above 2 %.
Both parts are written as ReLU layers into the one model file (input layout 25 1 21 24 4 5 11 14, in .meta).

The same parts also give learned_reliability_default_fallback_<set>.model ("Neural choice (Fallback to Flow
default only)" in the table), with one change in the last layer: on an unfamiliar system it always picks
Flow's default setting, never the tuned one.  On a familiar system it picks as learned_reliability_<set>.

Input files, beside this script (see README.md):
  states/<deck>/<first>-<end>.csv   solver state before each linear solve of a window of report steps
                                    (Flow's sweep log); up to 64 evenly spaced rows of each file are used
  training_windows.csv              wall time of each window with the Seed 0 model, the tuned setting
                                    and the default setting ("stock"), timed for all5, noSPE11A and
                                    noSPE11B.  noSPE9, noNORNE and noSMEAHEIA have no windows of their
                                    own: they take the all5 rows without the left-out deck (the fit uses
                                    only the tuned and default times, and these do not depend on a model)

Usage: train_reliability_selector.py AMG_DIR REPORT.json
Reads the Seed 0 models AMG_DIR/5in_lodo_<set>_p1.model, writes AMG_DIR/learned_reliability_<set>.model,
AMG_DIR/learned_reliability_default_fallback_<set>.model and their .model.meta files, and REPORT.json (fitted values and, per deck, how many states take which branch; the values of
the committed models are in training.json here).
Environment: NC = folder of the training programs (default programs/ here).  Needs numpy and scipy.
"""
from itertools import combinations
import csv
import json
import os
from pathlib import Path
import struct
import sys
from types import SimpleNamespace

import numpy as np
from scipy.optimize import minimize

HERE = Path(__file__).resolve().parent
sys.path.insert(0, os.environ.get('NC') or str(HERE / 'programs'))
from eval_model import predict, read_model
from train_cpr_policy import export_binary_fallback, normalise

EXCLUDED = {'all5': None, 'noSPE11A': 'spe11a', 'noSPE11B': 'spe11b',   # set -> deck left out
            'noSPE9': 'spe9', 'noNORNE': 'norne', 'noSMEAHEIA': 'smeaheia'}
SEED_LAYOUT = [25, 1, 21, 24, 4]
SUPPORT_SLOTS = [5, 11, 14]  # matrix sparsity, block width, active phase count
LAYOUT = SEED_LAYOUT + SUPPORT_SLOTS
TUNED = 3                    # AMG setting 3 of the nine: prolongation damping 1.3, coarsen target 1200
SWITCH_GAIN = np.log(1.02)


def read_csv(path):
    with path.open(newline='') as handle:
        return list(csv.DictReader(handle))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + '\n')


def teacher(models, fold):
    return models / f'5in_lodo_{fold}_p1.model'


def load_layers(path):
    with path.open('rb') as stream:
        if struct.unpack('<I', stream.read(4)) != (3,):
            raise ValueError(f'{path} must have three dense layers')
        layers = []
        for expected in (2, 2, 1):
            kind, n_inputs, n_outputs, n_biases = struct.unpack('<IIII', stream.read(16))
            if kind != 3 or n_outputs != n_biases:
                raise ValueError(f'{path} has a layer outside the supported dense layout')
            weights = np.frombuffer(stream.read(4 * n_inputs * n_outputs), dtype='<f4')
            biases = np.frombuffer(stream.read(4 * n_outputs), dtype='<f4')
            activation, = struct.unpack('<I', stream.read(4))
            if activation != expected:
                raise ValueError(f'{path} must have two ReLU layers and a linear output')
            layers.append((weights.reshape(n_inputs, n_outputs).T, biases))
        if stream.read(1):
            raise ValueError(f'{path} contains unexpected trailing data')
    return layers


def output_bound(layers):
    # The metadata slots are log features clipped to [-30, 30], plus two
    # normalised ratios in [0, 1]. Propagate their bounds through the expert.
    lo = np.array([-30, 0, -30, -30, 0], dtype=np.float64)
    hi = np.array([30, 1, 30, 30, 1], dtype=np.float64)
    for i, (weight, bias) in enumerate(layers):
        positive, negative = np.maximum(weight, 0), np.minimum(weight, 0)
        lo, hi = positive @ lo + negative @ hi + bias, positive @ hi + negative @ lo + bias
        if i < len(layers) - 1:
            lo, hi = np.maximum(lo, 0), np.maximum(hi, 0)
    return float(2.0 * max(np.max(np.abs(lo)), np.max(np.abs(hi))) + 1.0)


def get_amg_action(scores):
    # Flow's rule: the best setting if it is 0.05 above the default's score, else the default (setting 0).
    best = np.argmax(scores, axis=1)
    gain = np.max(scores, axis=1) - scores[:, 0]
    return np.where(gain > 0.05, best, 0)


def probe_states(deck):
    states = []
    for path in sorted((HERE / 'states' / deck).glob('*.csv')):
        rows = read_csv(path)
        indices = np.linspace(0, len(rows) - 1, min(len(rows), 64), dtype=int)
        states.extend(normalise(rows[i], extended=True)[LAYOUT] for i in indices)
    result = np.asarray(states, dtype=np.float64)
    if not len(result) or not np.isfinite(result).all():
        raise RuntimeError(f'Missing or invalid solver states for {deck}')
    return result


def fit_support(samples):
    centers = np.array([np.median(rows, axis=0) for rows in samples])
    scale = np.std(centers, axis=0)
    scale[scale < 1e-6] = 1.0
    positives = [np.abs(rows - center) / scale for rows, center in zip(samples, centers)]
    negatives = np.array([np.abs(a - b) / scale for a, b in combinations(centers, 2)])

    # Contrast each deck's own states with states from other training decks.
    # Coefficients are constrained to make a larger difference less familiar.
    def loss(theta):
        metric, intercept = theta[:-1], theta[-1]
        errors = [np.logaddexp(0, rows @ metric - intercept).mean() for rows in positives]
        different = np.logaddexp(0, intercept - negatives @ metric).mean()
        return (np.mean(errors) + different) / 2 + 0.01 * (metric @ metric)

    opt = minimize(loss, np.ones(centers.shape[1] + 1), method='L-BFGS-B',
                   bounds=[(0.0, None)] * centers.shape[1] + [(None, None)])
    if not opt.success or not np.isfinite(opt.fun) or opt.x[-1] <= 0:
        raise RuntimeError(f'Cannot calibrate Seed 0 support: {opt.message}')
    return centers, opt.x[:-1] / scale, float(opt.x[-1])


def fit_fallback(timings, centers, decks):
    # Learn tuned's advantage against stock even when both lost to Seed 0.
    # A ReLU spline shares the nearest measured matrix sparsity at either end
    # of the training range instead of extrapolating a cost trend indefinitely.
    values = [np.mean([np.log(float(r['stock_window_s']) / float(r['tuned_window_s']))
                       for r in timings if r['deck'] == deck]) for deck in decks]
    knots, grouping = np.unique(centers[:, 0], return_inverse=True)
    gains = np.bincount(grouping, weights=values) / np.bincount(grouping)
    slopes = np.diff(gains) / np.diff(knots)
    return knots, np.diff(np.r_[0., slopes, 0.]), float(gains[0])


def pack(expert, support, fallback):
    (w0, b0), (w1, b1), (w2, b2) = expert
    centers, metric, intercept = support
    knots, slopes, bias = fallback
    a, b, actions = w0.shape[0], w1.shape[0], w2.shape[0]
    decks, features = centers.shape
    width = 2 * features
    distances = decks * width
    signed = 2 * actions
    first = np.zeros((a + distances + len(knots), len(LAYOUT)))
    first[:a, :len(SEED_LAYOUT)] = w0
    absolute = np.r_[np.diag(metric), -np.diag(metric)]
    first[a:a + distances, len(SEED_LAYOUT):] = np.tile(absolute, (decks, 1))
    first[a + distances:, LAYOUT.index(5)] = 1.0
    first_bias = np.r_[b0, (-centers @ absolute.T).ravel(), -knots]

    second = np.zeros((b + decks + len(knots), first.shape[0]))
    second[:b, :a] = w1
    for i in range(decks):
        second[b + i, a + i * width:a + (i + 1) * width] = -1.0
    second[b + decks:, a + distances:] = np.eye(len(knots))
    second_bias = np.r_[b1, np.full(decks, intercept), np.zeros(len(knots))]

    scores = np.zeros((signed + 3, second.shape[0]))
    scores[:actions, :b] = w2
    scores[actions:signed, :b] = -w2
    scores[-3, b:b + decks] = -1.0
    scores[-2, b + decks:] = slopes
    scores[-1, b + decks:] = -slopes
    scores_bias = np.r_[b2, -b2, intercept / 2, bias - SWITCH_GAIN, SWITCH_GAIN - bias]

    # Preserve the signed expert output and carry min(novelty, benefit) for
    # both fallback arms as novelty - ReLU(novelty - benefit).
    gate = np.eye(signed + 3)
    gate[-2:, -3] = 1.0
    gate[-2, -2] = -1.0
    gate[-1, -1] = -1.0
    final = np.zeros((actions, signed + 3))
    final[:, :actions] = np.eye(actions)
    final[:, actions:signed] = -np.eye(actions)
    boost = output_bound(expert) / 0.0025
    final[TUNED, -3:-1] = [boost, -boost]
    final[0, [-3, -1]] = [boost, -boost]
    return SimpleNamespace(activation='relu', weights=[first, second, scores, gate, final],
                           biases=[first_bias, second_bias, scores_bias, np.zeros(signed + 3), np.zeros(actions)])


def pack_default_fallback(expert, support, fallback):
    # Columns -3, -2, -1 of the last layer carry ReLU(novelty), ReLU(novelty - tuned benefit) and
    # ReLU(novelty - default benefit).  pack(): tuned += boost * (n - ReLU(n - b_tuned)) and
    # default += boost * (n - ReLU(n - b_default)).  Here tuned gets nothing and default += boost * ReLU(n).
    model = pack(expert, support, fallback)
    final = model.weights[-1]
    final[TUNED, -3:] = 0.0
    final[0, -2:] = 0.0
    return model


def check_export(path, fold, states, support, fallback):
    centers, metric, intercept = support
    knots, slopes, bias = fallback
    geometry = states[:, len(SEED_LAYOUT):]
    distances = np.abs(geometry[:, None] - centers) @ metric
    novelty = intercept / 2 - np.maximum(intercept - distances, 0).sum(axis=1)
    gain = np.maximum(geometry[:, :1] - knots, 0) @ slopes + bias - SWITCH_GAIN
    result = predict(read_model(path), states)
    original = predict(read_model(teacher(path.parent, fold)), states[:, :len(SEED_LAYOUT)])
    known = novelty < -1e-5
    np.testing.assert_allclose(result[known], original[known], atol=3e-5, rtol=1e-5)
    action = get_amg_action(result)
    np.testing.assert_array_equal(action[(novelty > 0.00251) & (gain > 0.00251)], TUNED)
    np.testing.assert_array_equal(action[(novelty > 0.00251) & (gain < -0.00251)], 0)
    return dict(states=len(states), confident_seed0=int(known.sum()),
                tuned_fallback=int(((novelty > 0.00251) & (gain > 0.00251)).sum()),
                stock_fallback=int(((novelty > 0.00251) & (gain < -0.00251)).sum()))


def check_default_fallback(path, original, states, support):
    """The default-fallback file picks as the original file on familiar states and Flow's default on
    unfamiliar ones."""
    centers, metric, intercept = support
    geometry = states[:, len(SEED_LAYOUT):]
    novelty = intercept / 2 - np.maximum(intercept - np.abs(geometry[:, None] - centers) @ metric, 0).sum(axis=1)
    known, unknown = novelty < -1e-5, novelty > 0.00251
    action = get_amg_action(predict(read_model(path), states))
    np.testing.assert_array_equal(action[known], get_amg_action(predict(read_model(original), states))[known])
    np.testing.assert_array_equal(action[unknown], 0)
    return dict(states=len(states), confident_seed0=int(known.sum()), stock_fallback=int(unknown.sum()))


def train(models, report):
    records = read_csv(HERE / 'training_windows.csv')
    provenance = {}
    for fold, excluded in EXCLUDED.items():
        timings = [row for row in records if row['fold'] == fold]
        windows = 'own'
        if not timings:   # no windows timed for this set: the all5 windows without the left-out deck
            timings = [row for row in records if row['fold'] == 'all5' and row['deck'] != excluded]
            windows = f'all5 without {excluded}'
        decks = sorted({row['deck'] for row in timings})
        if excluded in decks:
            raise RuntimeError(f'Holdout leaked into timing targets for {fold}')
        if 'layout ' + ' '.join(map(str, SEED_LAYOUT)) not in \
                teacher(models, fold).with_suffix('.model.meta').read_text().splitlines():
            raise RuntimeError(f'Unexpected Seed 0 layout in {teacher(models, fold)}')
        states = [probe_states(deck) for deck in decks]
        support = fit_support([rows[:, len(SEED_LAYOUT):] for rows in states])
        fallback = fit_fallback(timings, support[0], decks)
        path = models / f'learned_reliability_{fold}.model'
        export_binary_fallback(pack(load_layers(teacher(models, fold)), support, fallback), str(path))
        path.with_suffix('.model.meta').write_text('layout ' + ' '.join(map(str, LAYOUT)) + '\n')
        audit = {deck: check_export(path, fold, rows, support, fallback) for deck, rows in zip(decks, states)}
        if excluded:
            audit[excluded] = check_export(path, fold, probe_states(excluded), support, fallback)
        stock = models / f'learned_reliability_default_fallback_{fold}.model'
        export_binary_fallback(pack_default_fallback(load_layers(teacher(models, fold)), support, fallback), str(stock))
        stock.with_suffix('.model.meta').write_text('layout ' + ' '.join(map(str, LAYOUT)) + '\n')
        checked = list(zip(decks, states)) + ([(excluded, probe_states(excluded))] if excluded else [])
        stock_audit = {deck: check_default_fallback(stock, path, rows, support) for deck, rows in checked}
        print(f'{fold} default-fallback file on archived solver states: {stock_audit}', flush=True)
        centers, metric, intercept = support
        knots, slopes, bias = fallback
        provenance[fold] = dict(training_decks=decks, windows=windows, matched_windows=len(timings),
                                centers=centers.tolist(),
                                learned_metric=metric.tolist(), intercept=intercept, cost_knots=knots.tolist(),
                                cost_coefficients=slopes.tolist(), cost_bias=bias, audit=audit)
        print(f'{fold} routes on archived solver states: {audit}', flush=True)
    write_json(report, dict(layout=LAYOUT, switch_gain=float(SWITCH_GAIN), folds=provenance))


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    train(Path(sys.argv[1]).resolve(), Path(sys.argv[2]))
