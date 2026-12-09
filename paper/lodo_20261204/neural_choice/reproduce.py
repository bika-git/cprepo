"""Fit and score conservative startup AMG overrides on full-deck timings."""
from argparse import ArgumentParser
import csv
import json
from math import exp, log
from statistics import mean

from pathlib import Path

from fit import fit


ROOT = Path(__file__).resolve().parent
ARCHIVE = ROOT / 'timings'
DEST = ROOT / 'training'
SMALL = ('spe9', 'norne', 'smeaheia')
EXCLUDED = {'all5': None, 'noSPE11A': 'spe11a', 'noSPE11B': 'spe11b'}
MODELS = ('linear', 'neural')
STATE_SLOTS = (25, 21, 22)


def name_of(action):
    damping, target = divmod(action, 3)
    return f'{(1.0, 1.3, 1.6)[damping]:.1f}/{(1200, 600, 300)[target]}'


def startup_examples():
    return {(row['deck'], row['fold']): row
            for row in json.loads((ROOT / 'startup_states.json').read_text())}


def write_json(path, payload):
    path.write_text(json.dumps(payload, indent=2, allow_nan=False) + '\n')


SPE11_CASES = (('spe11a', 'all5'), ('spe11a', 'noSPE11A'), ('spe11b', 'all5'), ('spe11b', 'noSPE11B'))


def prediction(predict, state, action, revised):
    candidate, control = predict([state, state], [action, revised])
    return float(candidate - control)


def calibration(rows, model):
    trials = []
    for regularization in (0.01, 0.1, 1.0):
        errors, losses = [], []
        for target in rows:
            learn = [row for row in rows if row['deck'] != target['deck']]
            predict = fit(learn, model, regularization, STATE_SLOTS)
            ref = target['revised']
            residuals = [log(seconds / target['measured'][ref]) - prediction(predict, target['state'], a, ref)
                         for a, seconds in target['measured'].items() if a != ref]
            errors.append(max(residuals))
            losses.append(mean(map(abs, residuals)))
        trials.append((mean(losses), -regularization, errors))
    loss, negative, errors = min(trials)
    return -negative, loss, max(0, *errors)


def repeat_noise(rows):
    spread = []
    for row in rows:
        for trials in row['runs'].values():
            times = [r['setup_plus_sim_s'] for r in trials]
            if len(times) > 1:
                spread.append(log(max(times) / min(times)))
    return max(spread, default=0.0)


def training(fold):
    decks = set(SMALL)
    if EXCLUDED[fold]:
        decks.update({'spe11a', 'spe11b'} - {EXCLUDED[fold]})
    result = []
    for deck in sorted(decks):
        path = DEST / deck / fold / 'comparison.json'
        raw = json.loads(path.read_text())
        if (raw['deck'], raw['fold']) != (deck, fold):
            raise RuntimeError(f'Unexpected source in {path}')
        raw['measured'] = {int(a): value for a, value in raw['measured'].items()}
        if set(raw['measured']) != set(raw['candidates'].values()) | {raw['revised']}:
            raise RuntimeError(f'Missing full-deck training arm in {path}')
        result.append(raw)
    return result


def make_choices(model):
    states = startup_examples()
    models = {}
    exports = {}
    for _, fold in SPE11_CASES:
        if fold in models:
            continue
        rows = training(fold)
        penalty, loss, missed_slowdown = calibration(rows, model)
        noise = repeat_noise(rows)
        weights = {}
        predict = fit(rows, model, penalty, STATE_SLOTS, export=weights)
        if model == 'neural':
            exports[fold] = dict(weights, margin=missed_slowdown + noise)
        models[fold] = (predict, dict(training_decks=[r['deck'] for r in rows], penalty=penalty,
                                     validation_abs_log_error=loss, validation_underestimation=missed_slowdown,
                                     benchmark_repeat_spread=noise, margin=missed_slowdown + noise))
    results = []
    for deck, fold in SPE11_CASES:
        row = states[deck, fold]
        ref = row['revised']
        seed = next(iter(row['proposals'].values()))
        predict, information = models[fold]
        choices = sorted({ref, seed, 3, 0})
        costs = {a: prediction(predict, row['state'], a, ref) for a in choices}
        best = min(choices, key=lambda a: (costs[a], a != ref))
        upper = costs[best] + information['margin'] if best != ref else 0.0
        selected = best if upper < 0 else ref
        results.append(dict(deck=deck, fold=fold, revised=ref, action=selected, unguarded=best,
                            predicted_change_pct=100 * (exp(costs[best]) - 1),
                            upper_change_pct=100 * (exp(upper) - 1), costs=costs))
    return results, {fold: info for fold, (_, info) in models.items()}, exports


def paired_times(path, action):
    with path.open(newline='') as handle:
        rows = list(csv.DictReader(handle))
    ref = [float(r['setup_plus_sim_s']) for r in rows if r['arm'] == 'revised']
    candidate = [float(r['setup_plus_sim_s']) for r in rows
                 if r['arm'] != 'revised' and r.get('first_rebuild', name_of(action)) == name_of(action)]
    return mean(ref), (mean(candidate) if candidate else None), len(ref), len(candidate)


def measured(choice):
    deck, fold, action, revised = (choice[k] for k in ('deck', 'fold', 'action', 'revised'))
    case = (deck, fold)
    archived = ARCHIVE / deck / fold / 'results.csv'
    tuned_check = ROOT / 'action_3' / deck / fold / 'results.csv'
    if action == 3 and tuned_check.is_file():
        revised_s, action_s, ref_n, action_n = paired_times(tuned_check, action)
    else:
        revised_s, action_s, ref_n, action_n = paired_times(archived, action)
        if case == ('spe11a', 'noSPE11A') and action != 0:
            action_s, action_n = None, 0
    if action == revised:
        action_s, action_n = revised_s, ref_n
    return revised_s, action_s, ref_n, action_n


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--score', action='store_true', help='score the already frozen model choices')
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    path = args.output / 'frozen_choices.json'
    if args.score:
        choices = json.loads((ROOT / 'frozen_choices.json').read_text())
    else:
        choices, diagnostics = {}, {}
        for model in MODELS:
            choices[model], diagnostics[model], weights = make_choices(model)
            if model == 'neural':
                write_json(args.output / 'neural_weights.json', weights)
        write_json(path, choices)
        write_json(args.output / 'validation.json', diagnostics)
    rows = []
    for model, picks in choices.items():
        for choice in picks:
            ref, seconds, ref_n, n = measured(choice)
            raw_ref, raw_seconds, _, _ = measured({**choice, 'action': choice['unguarded']})
            row = {k: v for k, v in choice.items() if k != 'costs'}
            change = None if seconds is None else 100 * (seconds / ref - 1)
            rows.append(dict(model=model, **row, revised_s=ref, override_s=seconds,
                             revised_runs=ref_n, override_runs=n, change_vs_revised_pct=change,
                             unguarded_s=raw_seconds, unguarded_change_vs_revised_pct=(
                                 None if raw_seconds is None else 100 * (raw_seconds / raw_ref - 1))))
    with (args.output / 'full_deck_choices.csv').open('w', newline='') as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


if __name__ == '__main__':
    main()
