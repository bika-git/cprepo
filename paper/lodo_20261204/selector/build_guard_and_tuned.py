#!/usr/bin/env python3
"""The two other AMG model files of the selector table (run_table.sh).  Nothing is trained here.

tuned_damping13_target1200.model   the tuned setting as a model file: one layer whose output does not depend
    on its input and always scores AMG setting 3 of the nine (prolongation damping 1.3, coarsen target 1200)
    highest.  Column "Tuned + 3/3".
guarded_seed0_<set>.model          the Seed 0 neural AMG model of the set (amg/5in_lodo_<set>_p1, inputs
    25 1 21 24 4), weights copied unchanged, with one more input, slot 27 (log10 of the number of owned
    cells).  Within 1 % of the grid size of a training deck the file returns the Seed 0 model's scores; more
    than 2 % away from all of them it picks the tuned setting; in between it goes from one to the other.
    Sets all5, noSPE11A, noSPE11B.  Column "Grid-size guard + 3/3".

Usage: build_guard_and_tuned.py OUT_DIR
Environment: NC = folder of the training programs (default opm-simulators/doc/neural_cpr of this checkout).
The grid sizes of the decks are read from the solver states beside this script (states/, column
num_cells_owned).  Every guard file is checked on those states: Seed 0 scores on the set's decks, the tuned
setting on the deck left out.
"""
import csv
import os
from pathlib import Path
import struct
import sys
from types import SimpleNamespace

import numpy as np

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, os.environ.get('NC') or str(REPO / 'opm-simulators/doc/neural_cpr'))
from eval_model import predict, read_model
from train_cpr_policy import export_binary_fallback, normalise

sys.path.insert(0, str(HERE))
from train_reliability_selector import EXCLUDED, SEED_LAYOUT, TUNED, load_layers, output_bound, teacher

LAYOUT = SEED_LAYOUT + [27]
RADIUS = np.log10(1.01)


def grid_examples():
    samples = {}
    for folder in sorted((HERE / 'states').iterdir()):
        rows = []
        for path in sorted(folder.glob('*.csv')):
            with path.open(newline='') as handle:
                window = list(csv.DictReader(handle))
            selected = np.linspace(0, len(window) - 1, min(len(window), 64), dtype=int)
            rows.extend(window[i] for i in selected)
        cells = {int(float(row['num_cells_owned'])) for row in rows}
        if len(cells) != 1:
            raise RuntimeError(f'Expected a stable owned grid size in {folder}')
        samples[folder.name] = (cells.pop(), np.asarray([normalise(row, extended=True)[LAYOUT] for row in rows]))
    return samples


def gated_model(expert, centers):
    (first, b0), (second, b1), (last, b2) = expert
    if first.shape[1] != len(SEED_LAYOUT) or last.shape[0] != 9:
        raise RuntimeError('Expected the existing five-input, nine-action AMG teacher')
    first_width, second_width, actions = first.shape[0], second.shape[0], last.shape[0]

    # Each centre contributes a trapezoid that equals one on a 1% interval
    # around an observed grid size and drops to zero over the adjacent 1%.
    knots = np.ravel([center + RADIUS * np.array([-2, -1, 1, 2]) for center in centers])
    width = len(knots)
    coefficients = np.tile(np.array([1.0, -1.0, -1.0, 1.0]) / RADIUS, len(centers))
    w0 = np.zeros((first_width + width, len(LAYOUT)), np.float32)
    w0[:first_width, :len(SEED_LAYOUT)] = first
    w0[first_width:, -1] = 1.0
    w1 = np.zeros((second_width + width, first_width + width), np.float32)
    w1[:second_width, :first_width] = second
    w1[second_width:, first_width:] = np.eye(width)

    # Reconstruct the signed expert scores and form a clipped unfamiliarity
    # value from the two ReLU terms. The gap in thresholds absorbs FP noise.
    split = np.zeros((2 * actions + 2, second_width + width), np.float32)
    split[:actions, :second_width] = last
    split[actions:2 * actions, :second_width] = -last
    split[-2:, second_width:] = -2.0 * coefficients
    threshold = np.array([1.5, 0.5], np.float32)

    # The gate is zero in support, which passes the exact original scores.
    # At gate one all expert scores are removed and the tuned action wins.
    mask = np.zeros((2 * actions + 1, 2 * actions + 2), np.float32)
    mask[:-1, :-2] = np.eye(2 * actions)
    bound = output_bound(expert)
    mask[:-1, -2] = -bound
    mask[:-1, -1] = bound
    mask[-1, -2:] = [1.0, -1.0]
    final = np.zeros((actions, 2 * actions + 1), np.float32)
    final[:, :actions] = np.eye(actions)
    final[:, actions:2 * actions] = -np.eye(actions)
    final[TUNED, -1] = 1.0
    return SimpleNamespace(
        activation='relu',
        weights=[w0, w1, split, mask, final],
        biases=[np.concatenate((b0, -knots)), np.concatenate((b1, np.zeros(width))),
                np.concatenate((b2, -b2, threshold)), np.zeros(2 * actions + 1), np.zeros(actions)],
    )


def write_tuned(path):
    scores = np.zeros(9, '<f4')
    scores[TUNED] = 1.0
    with open(path, 'wb') as f:      # one dense layer, 1 input, 9 outputs, zero weights, linear output
        f.write(struct.pack('<5I', 1, 3, 1, 9, 9) + np.zeros(9, '<f4').tobytes() + scores.tobytes()
                + struct.pack('<I', 1))
    Path(f'{path}.meta').write_text('# Constant AMG recommendation; input 9 has zero weight.\nlayout 9\n')


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    write_tuned(out / 'tuned_damping13_target1200.model')
    examples = grid_examples()
    for fold, excluded in EXCLUDED.items():
        sizes = sorted({n for key, (n, _) in examples.items() if key != excluded})
        path = out / f'guarded_seed0_{fold}.model'
        export_binary_fallback(gated_model(load_layers(teacher(fold)), np.log10(sizes)), str(path))
        path.with_suffix('.model.meta').write_text('layout ' + ' '.join(map(str, LAYOUT)) + '\n')
        student, original = read_model(path), read_model(teacher(fold))
        for deck, (size, states) in examples.items():
            actual = predict(student, states)
            if deck != excluded:
                expected = predict(original, states[:, :len(SEED_LAYOUT)])
            else:
                expected = np.zeros_like(actual)
                expected[:, TUNED] = 1.0
            np.testing.assert_allclose(actual, expected, atol=3e-5, rtol=1e-5, err_msg=f'{fold} on {deck}')
        print(f'{fold}: grid sizes {sizes}; checked on {sum(len(x) for _, x in examples.values())} states',
              flush=True)


if __name__ == '__main__':
    main()
