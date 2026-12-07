"""Wall-time tables per deck from paper_decks_20261203/runs: per seed, mean, change
against the same session's Flow's default; Newton change beside it."""
import os, sys
from statistics import mean
P = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, P)
import tally
R = os.path.join(P, "runs")
ARMS = [("pair_sw", "AMG + abort, waits"), ("pair", "AMG + abort, from start"),
        ("abort_sw", "abort alone, waits"), ("abort", "abort alone, from start")]
DECKS = [
    ("spe11a", "SPE11A: training deck", "main, SEEN", "hold-out (no SPE11A), **UNSEEN**"),
    ("spe11b", "SPE11B: training deck", "main, SEEN", "hold-out (no SPE11B), **UNSEEN**"),
    ("norne_msw", "Norne MSW: deck in no training set (same field as the training deck Norne)", "main, **UNSEEN** deck", None),
    ("spe11b_r2", "SPE11B r2: new grid of a training case", "main (SPE11B in training)", "hold-out (no SPE11B), **UNSEEN**"),
    ("spe11b_r3", "SPE11B r3 (convective): new grid of a training case", "main (SPE11B in training)", "hold-out (no SPE11B), **UNSEEN**"),
    ("statoil_sector", "Statoil sector model: deck in no training set", "main, **UNSEEN** deck", None),
    ("sleipner", "Sleipner: deck in no training set", "main, **UNSEEN** deck", None),
    ("spe11b_fullcp3", "SPE11B full_cp3: new grid of a training case", "main (SPE11B in training)", "hold-out (no SPE11B), **UNSEEN**"),
    ("spe11c", "SPE11C: deck in no training set", "main, **UNSEEN** deck", None),
]
def pct(a, b): return 100.0 * (a - b) / b
def f1(x): return f"{x:.1f}".replace("-", "−")
def sp(x): return (f"{x:+.1f}").replace("-", "−") + " %"
for deck, title, seen, unseen in DECKS:
    base = tally.read_run(os.path.join(R, f"{deck}_flow_default"))
    if not base or base["exit"] != "0" or base["wall"] is None:
        continue
    rows = []
    for unseen_flag, models in ((False, seen), (True, unseen)):
        if models is None: continue
        for arm, text in ARMS:
            cells, done = [], []
            for s in range(3):
                d = os.path.join(R, f"{deck}_{arm}_s{s}" + ("_unseen" if unseen_flag else ""))
                if not os.path.isdir(d):
                    cells.append("–"); continue
                r = tally.read_run(d)
                if r and r["exit"] == "0" and r["wall"] is not None:
                    cells.append(f1(r["wall"])); done.append(r)
                else:
                    cells.append("running")
            if done:
                w = mean(r["wall"] for r in done); n = mean(r["newton"] for r in done)
                rows.append((w, text, models, cells, len(done), n))
    rows.append((base["wall"], "Flow's default", "–", ["", "", ""], 1, base["newton"]))
    rows.sort(key=lambda r: r[0])
    best = rows[0][0]
    print(f"\n**{title}**. Flow's default {f1(base['wall'])} s, Newton {base['newton']}, "
          f"{base['linfail']} linear-solver failures.\n")
    print("| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |")
    print("|---|---|---|---|---|---|---|")
    for w, text, models, cells, k, n in rows:
        if text == "Flow's default":
            m = f"{f1(w)} s"
            print(f"| {text} | – | | | | {'**'+m+'**' if w == best else m} | {base['newton']} |")
            continue
        m = f"{f1(w)} s, {sp(pct(w, base['wall']))}" + ("" if k == 3 else f" ({k} seeds)")
        print(f"| {text} | {models} | {' | '.join(cells)} | {'**'+m+'**' if w == best else m} | {sp(pct(n, base['newton']))} |")
