#!/usr/bin/env python3
"""The selector table (9 Dec).

  table.py OUT                   every column from the runs in OUT (output folder of run_lodo_selector.sh)
  table.py --keep-recorded OUT   "Revised selector + 3/3" from the runs in OUT (output folder of
                                 run_revised_selector.sh), the other columns as recorded on cno-0008
                                 (also chosen by KEEP_RECORDED=1 in the environment)
  table.py --recorded            the recorded table of cno-0008, no runs needed

Per deck, seen (all5) and unseen (the deck's hold-out set), against Flow's default:
  Tuned + 3/3              arm tuned_3of3: the tuned AMG setting + three-of-three neural abort model
  Grid-size guard + 3/3    arm guard_3of3
  Revised selector + 3/3   arm sel_3of3: neural AMG model with a learned fallback + three-of-three abort model
  Fastest pinned seed      the quickest of the pair, pair_sw and pair_norule runs of each seed (AMG pack +
                           abort seed of the same number), then the quickest seed
Wall = setup + simulation time of flow.log; Flow's default = the mean of the folder's default runs (as
live_tally.py).  "—" = no such run: the grid-size guard and the AMG model with a learned fallback have
hold-out models for SPE11A and SPE11B only.  Recorded values: recorded_cno-0008_20261209.csv (pinned
launch, 32 ranks x 2 threads).  Below the table: the iteration counts against the recorded runs.
"""
import csv
import datetime
import os
import sys
from decimal import ROUND_HALF_UP, Decimal

HERE = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[1:]
MODE = "runs"
if args and args[0] in ("--keep-recorded", "--recorded"):
    MODE = args.pop(0)[2:]
elif os.environ.get("KEEP_RECORDED") == "1":
    MODE = "keep-recorded"
if len(args) != (0 if MODE == "recorded" else 1) or (args and args[0].startswith("-")):
    sys.exit(__doc__)
OUT = os.path.abspath(args[0]) if args else None
T = None
if OUT:
    os.environ["RUNS_DIR"] = os.path.join(OUT, "runs")
    sys.dont_write_bytecode = True
    sys.path.insert(0, os.path.dirname(HERE))
    import live_tally as T   # noqa: E402

ROWS = ["spe10mod01", "spe9", "norne", "norne_msw", "spe11a", "spe11b", "smeaheia", "spe10mod02", "sleipner"]
NAME = {"spe10mod01": "SPE10MOD01", "spe9": "SPE9", "norne": "Norne", "norne_msw": "Norne MSW", "spe11a": "SPE11A",
        "spe11b": "SPE11B", "smeaheia": "Smeaheia", "spe10mod02": "SPE10MOD02", "sleipner": "Sleipner"}
HELD = {"spe9": "noSPE9", "norne": "noNORNE", "spe11a": "noSPE11A", "spe11b": "noSPE11B", "smeaheia": "noSMEAHEIA"}
# (arm of run_lodo.sh, arm name in the recorded file, table heading)
COLUMNS = [("tuned_3of3", "tuned", "Tuned + 3/3"), ("guard_3of3", "guard", "Grid-size guard + 3/3"),
           ("sel_3of3", "selector", "Revised selector + 3/3")]
PAIRS = ("pair", "pair_sw", "pair_norule")
RECORDED_FILE = os.path.join(HERE, "recorded_cno-0008_20261209.csv")
with open(RECORDED_FILE, newline="") as handle:
    RECORDED = {(r["deck"], r["arm"], r["set"]): r for r in csv.DictReader(handle)}


def run(deck, arm, seed, s):
    r = T.read_run(os.path.join(T.R, f"{deck}_{arm}_s{seed}_{s}"))
    return r if T.ok(r) and (r["procs"] or 0) <= T.NP + 1 else None


def from_runs(column):
    """This column comes from the runs in OUT (not from the recorded file)."""
    return MODE == "runs" or (MODE == "keep-recorded" and column == "selector")


def default_wall(deck):
    if from_runs("default"):
        base = T.default_of(deck)
        return base["wall"] if base else None
    return float(RECORDED[(deck, "default", "-")]["wall_s"])


def arm_wall(deck, arm, name, s):
    """Wall of a single-model arm; None = no run, "open" = a run of the recorded table that OUT lacks."""
    if not from_runs(name):
        rec = RECORDED.get((deck, name, s))
        return float(rec["wall_s"]) if rec else None
    r = run(deck, arm, 0, s)
    if r:
        return r["wall"]
    return "open" if MODE == "keep-recorded" and (deck, name, s) in RECORDED else None


def fastest_seed(deck, s):
    if not from_runs("fastest_seed"):
        rec = RECORDED.get((deck, "fastest_seed", s))
        return (float(rec["wall_s"]), int(rec["seed"])) if rec else None
    best = None
    for seed in range(3):
        walls = [r["wall"] for r in (run(deck, arm, seed, s) for arm in PAIRS) if r]
        if walls and (best is None or min(walls) < best[0]):
            best = (min(walls), seed)
    return best


def two(x):
    """Two decimals, halves up (the mean of two runs can end in a 5)."""
    return str(Decimal(repr(float(x))).quantize(Decimal("0.01"), ROUND_HALF_UP))


def cell(wall, base, bold=False, extra=""):
    text = f"{two(wall)} s"
    if base:
        text += f" ({100.0 * (wall - base) / base:+.2f}%)".replace("-", "−")
    return (f"**{text}**" if bold else text) + extra


def sets_of(deck):
    return [("Seen", "all5"), ("Unseen", HELD[deck])] if deck in HELD else [("Test-only", "all5")]


def main():
    recorded_note = ("recorded on cno-0008 on 9 Dec (pinned launch, `--map-by ppr:8:numa:PE=2 --bind-to core`, 32 ranks "
                     "x 2 threads; `recorded_cno-0008_20261209.csv`)")
    if MODE == "recorded":
        out = ["# Selector table as recorded (cno-0008, 9 Dec)", "",
               f"Every value {recorded_note}. Wall = setup + simulation; change against Flow's default of the deck."]
    else:
        launch = f"Launch: mpirun {T.LAUNCH}, {T.NP} ranks. "
        if MODE == "runs":
            out = [f"# Selector table: {os.path.basename(OUT)}, written {datetime.datetime.now():%Y-%m-%d %H:%M}", "",
                   launch + "Wall = setup + simulation; change against Flow's default of the deck (mean of its "
                   "default runs)."]
        else:
            out = [f"# Selector table: Revised selector + 3/3 from {os.path.basename(OUT)}, the other columns as "
                   f"recorded; written {datetime.datetime.now():%Y-%m-%d %H:%M}", "",
                   launch + "**Revised selector + 3/3** = the runs of this folder; Flow default, Tuned + 3/3, "
                   f"Grid-size guard + 3/3 and Fastest pinned seed = {recorded_note}. Wall = setup + simulation; "
                   "change against the recorded Flow default of the deck, so the change of the new column is "
                   "comparable only with the same launch on the same machine in the same state (no other load); "
                   "the second table shows how far the new runs are from the recorded ones."]
    out[-1] += (" Fastest pinned seed = the quickest of the `pair`, `pair_sw` and `pair_norule` runs of each seed, "
                "then the quickest seed. \"—\" = no such run.")
    out += ["", "| Deck | Training | Flow default | " + " | ".join(h for _, _, h in COLUMNS) + " | Fastest pinned seed |",
            "|---|---|---:|" + "---:|" * (len(COLUMNS) + 1)]
    for deck in ROWS:
        b = default_wall(deck)
        for training, s in sets_of(deck):
            cells = []
            for arm, name, _ in COLUMNS:
                w = arm_wall(deck, arm, name, s)
                cells.append("not run yet" if w == "open" else cell(w, b, bold=name == "selector") if w else "—")
            best = fastest_seed(deck, s)
            cells.append(cell(best[0], b, extra=f", seed {best[1]}") if best else "—")
            out.append(f"| {NAME[deck]} | {training} | {f'{two(b)} s' if b else '—'} | " + " | ".join(cells) + " |")
    if MODE == "recorded":
        print("\n".join(out))
        return

    if MODE == "keep-recorded":   # the new runs beside the recorded ones
        out += ["", "## Revised selector + 3/3: these runs against the recorded runs", "",
                "| Deck | Training | Wall here | Recorded | Difference | Newton / linear / give-ups here | Recorded |",
                "|---|---|---:|---:|---:|---:|---:|"]
        for deck in ROWS:
            for training, s in sets_of(deck):
                rec = RECORDED.get((deck, "selector", s))
                r = run(deck, "sel_3of3", 0, s)
                if not rec or not r:
                    continue
                want = f"{int(rec['newton']):,} / {int(rec['linear']):,} / {int(rec['give_ups'])}"
                got = f"{r['newton']:,} / {r['linear']:,} / {r['giveups']}"
                w = float(rec["wall_s"])
                out.append(f"| {NAME[deck]} | {training} | {two(r['wall'])} s | {two(w)} s | "
                           + f"{100.0 * (r['wall'] - w) / w:+.2f}%".replace("-", "−")
                           + f" | {got} | {want if want != got else 'same'} |")

    # iteration counts against the recorded runs
    same, differ, missing = 0, [], 0
    for (deck, name, s), rec in RECORDED.items():
        if name == "fastest_seed" or not from_runs(name):
            continue
        if name == "default":
            d = T.default_of(deck)
            got = (d["newton"], d["linear"], 0) if d else None
            label = f"{deck} default"
        else:
            arm = next(a for a, n, _ in COLUMNS if n == name)
            r = run(deck, arm, 0, s)
            got = (r["newton"], r["linear"], r["giveups"]) if r else None
            label = f"{deck} {arm} {s}"
        want = (int(rec["newton"]), int(rec["linear"]), int(rec["give_ups"]))
        if got is None:
            missing += 1
        elif got == want:
            same += 1
        else:
            differ.append(f"| {label} | {got[0]:,} / {got[1]:,} / {got[2]} | {want[0]:,} / {want[1]:,} / {want[2]} |")
    out += ["", "## Iteration counts against the recorded runs (cno-0008, 9 Dec)", "",
            f"Newton iterations, linear iterations and give-ups identical to the recorded run: {same} of "
            f"{same + len(differ)} runs done" + (f"; {missing} not run yet." if missing else ".")]
    if differ:
        out += ["", "| Run | Here: Newton / linear / give-ups | Recorded |", "|---|---|---|"] + differ
    print("\n".join(out))


if __name__ == "__main__":
    main()
