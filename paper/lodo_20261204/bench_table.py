#!/usr/bin/env python3
"""The four-arm neural CPR table (10 Dec) from the output folder of bench_neural_cpr_table.sh.

  bench_table.py OUT        prints the table (the script writes it to OUT/TABLE.md)

Per deck, seen (all5 models) and unseen (the deck's hold-out set no<DECK>), against Flow's default of the
same folder (mean of its default runs).  Cell = change of the wall time (setup + simulation) / change of
the Newton iterations, in per cent.  Columns (run_lodo.sh arm names in brackets):
  AMG            neural AMG model alone, acting from the first step (amg_norule): mean of the three seeds
  abort          neural abort model alone, from the first step (abort): mean of the three seeds
  Pure neural    Seed 0 neural AMG model at every rebuild + three-of-three neural abort model (seed0_3of3)
  Neural choice  neural AMG model with a learned fallback (revised selector) + three-of-three abort
                 (sel_3of3).  The first-rebuild network of 9 Dec ("Neural choice") kept the revised
                 selector's own first setting on every deck, so its runs are revised selector runs.
Bold = the quickest arm of the row, where it beats Flow's default.  "—" = no model: the revised
selector has hold-out models for SPE11A and SPE11B only.  Below the table: every seed of AMG and abort.
"""
import datetime
import os
import statistics
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
    sys.exit(__doc__)
OUT = os.path.abspath(sys.argv[1])
os.environ["RUNS_DIR"] = os.path.join(OUT, "runs")
RANKS = "32 ranks x 2 threads"   # the launch of the paper; bench_neural_cpr_table.sh records its own
if os.path.exists(os.path.join(OUT, "nprocs.txt")):
    RANKS = open(os.path.join(OUT, "nprocs.txt")).read().strip()
    os.environ["NPROCS"] = RANKS.split()[0]
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import live_tally as T   # noqa: E402

AMG_DIR = os.path.join(os.path.dirname(os.path.dirname(HERE)), "neural_models", "lodo", "amg")
ROWS = [("spe11a", "SPE11A"), ("spe11b", "SPE11B"), ("spe9", "SPE9"), ("spe10mod01", "SPE10 MOD01"),
        ("norne", "Norne"), ("norne_msw", "Norne MSW"), ("smeaheia", "Smeaheia"), ("sleipner", "Sleipner")]
# SPE10 MOD02-01 is left out of this table (10 Dec)
HELD = {d: held for d, _, held in T.DECKS}
SEEDED = [("amg_norule", "AMG"), ("abort", "abort")]
SINGLE = [("seed0_3of3", "Pure neural (Seed 0 + 3/3)", "5in_lodo_{}_p1.model"),
          ("sel_3of3", "Neural choice + 3/3", "learned_reliability_{}.model")]


def run(deck, arm, seed, s):
    r = T.read_run(os.path.join(T.R, f"{deck}_{arm}_s{seed}_{s}"))
    return r if T.ok(r) and (r["procs"] or 0) <= T.NP + 1 else None


def seed_run(deck, arm, seed, s):
    """A seed's run; on a deck without linear-solver failures, abort = a pair run without one (older folders)."""
    r = run(deck, arm, seed, s)
    if r is None and arm == "abort" and not T.has_failures(deck):
        p = run(deck, "pair", seed, s)
        r = p if p and p["linfail"] == 0 else None
    return r


def pct(a, b):
    return 100.0 * (a - b) / b


def fmt(v):
    return f"{v:+.1f}".replace("-", "−")


def main():
    lines, seeds = [], []
    for deck, name in ROWS:
        base = T.default_of(deck)
        sets = [("seen", "all5"), ("**UNSEEN**", HELD[deck])] if HELD.get(deck) else [("test-only", "all5")]
        for label, s in sets:
            cells = []   # (text, rounded wall change or None)
            for arm, _ in SEEDED:
                rs = [seed_run(deck, arm, k, s) for k in range(3)]
                done = [r for r in rs if r]
                if base:
                    seeds.append(f"| {name} | {label} | {dict(SEEDED)[arm]} | " + " | ".join(
                        fmt(pct(r["wall"], base["wall"])) if r else "–" for r in rs) + " |")
                if not base or not done:
                    cells.append(("not run yet", None))
                    continue
                w = round(pct(statistics.mean(r["wall"] for r in done), base["wall"]), 1)
                n = pct(statistics.mean(r["newton"] for r in done), base["newton"])
                cells.append((f"{fmt(w)} / {fmt(n)}" + ("" if len(done) == 3 else f" ({len(done)}/3)"), w))
            for arm, _, model in SINGLE:
                if not os.path.exists(os.path.join(AMG_DIR, model.format(s))):
                    cells.append(("—", None))
                    continue
                r = run(deck, arm, 0, s)
                if not base or not r:
                    cells.append(("not run yet", None))
                    continue
                w = round(pct(r["wall"], base["wall"]), 1)
                cells.append((f"{fmt(w)} / {fmt(pct(r['newton'], base['newton']))}", w))
            best = min([w for _, w in cells if w is not None] + [0.0])
            text = [f"**{t}**" if w is not None and w == best and best < 0 else t for t, w in cells]
            default = f"{base['wall']:.1f} s" if base else "not run yet"
            lines.append(f"| {name} | {label} | {default} | " + " | ".join(text) + " |")
    out = [f"# Neural CPR table: {os.path.basename(OUT)}, written {datetime.datetime.now():%Y-%m-%d %H:%M}", "",
           f"Launch: {RANKS}, " + (f"mpirun {T.LAUNCH or '(no flags)'}" if T.NP > 1 else "serial, without mpirun") + ". "
           + ("" if RANKS == "32 ranks x 2 threads" else "Iteration counts differ from the 32-rank runs of the paper. ")
           + "Cell = change of the wall time (setup + simulation) / change "
           "of the Newton iterations, in per cent, against Flow's default of this folder (mean of its default runs). "
           "AMG = neural AMG model alone, acting from the first step; abort = neural abort model alone, from the "
           "first step (both: mean of three seeds). Pure neural = Seed 0 neural AMG model at every rebuild + "
           "three-of-three neural abort model. Neural choice = neural AMG model with a learned fallback (revised "
           "selector) + three-of-three abort: the first-rebuild network of 9 Dec kept the revised selector's own "
           "first setting on every deck. Bold = quickest arm of the row, where it beats Flow's default. "
           "\"—\" = no model (the revised selector has hold-out models for SPE11A and SPE11B only).", "",
           "| Deck | Models | Flow default | " + " | ".join(h for _, h in SEEDED) + " | "
           + " | ".join(h for _, h, _ in SINGLE) + " |",
           "|---|---|---:|" + "---:|" * (len(SEEDED) + len(SINGLE))] + lines
    out += ["", "## AMG and abort, every seed (change of the wall time, per cent)", "",
            "| Deck | Models | Arm | Seed 0 | Seed 1 | Seed 2 |", "|---|---|---|---:|---:|---:|"] + seeds
    print("\n".join(out))


if __name__ == "__main__":
    main()
