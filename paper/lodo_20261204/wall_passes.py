#!/usr/bin/env python3
"""Writes WALL.md: the wall times of the five-arm benchmark over all its passes (run_lodo_five.sh).

  wall_passes.py OUT [FILE]    OUT = output folder of run_lodo_five.sh; FILE defaults to OUT/WALL.md

Pass 1 is OUT, pass k > 1 is OUT/pass<k>.  Each pass's summary.txt is rewritten first (run_lodo.sh
summary), so this can be run while the benchmark is going.

A run's iteration counts repeat exactly from pass to pass; its wall time does not.  So:
  - the default of a deck in a pass is the median of that pass's default runs;
  - a run's change is taken against the default of its own pass, then averaged over the passes;
  - "passes differ by" is the largest difference between two passes of the same run's change, in
    percentage points: the timing error of the row;
  - a run whose counts (Newton, linear iterations, give-ups, failed attempts) differ between passes,
    or that did not exit 0, is listed under "Checks" and left out of every mean.
The range over the seeds is not timing error: each seed is a separately trained pair of models.
"""
import os
import re
import statistics
import subprocess
import sys

W = os.path.dirname(os.path.abspath(__file__))
DECKS = [("spe9", "SPE9"), ("spe10mod01", "SPE10 MOD01-01"), ("norne_msw", "Norne MSW"), ("norne", "Norne"),
         ("smeaheia", "Smeaheia"), ("spe11a", "SPE11A"), ("spe10mod02", "SPE10 MOD02-01"), ("spe11b", "SPE11B"),
         ("sleipner", "Sleipner")]
ARMS = [("amg", "AMG model alone (acts after the run's first linear-solver failure)"),
        ("amg_norule", "AMG model alone, from the first step"),
        ("abort", "abort model alone, from the first step"),
        ("abort_sw", "abort model alone, waits for the run's first linear-solver failure"),
        ("pair", "AMG + abort from the first step"),
        ("pair_sw", "AMG + abort that waits"),
        ("pair_norule", "AMG from the first step + abort from the first step"),
        ("la", "linear-solve abort model alone"),
        ("pair_la", "pair + linear-solve abort model")]
LINE = re.compile(r"^(\S+)\s+exit (\S+)\s+Newton\s+(\S+)\s+linear\s+(\S+)\s+setup\s+(\S+)\s+sim\s+(\S+)\s+"
                  r"give-ups\s+(\S+)\s+AMG changed\s+(\S+)/(\S+)\s+failed: linear\s+(\S+) Newton\s+(\S+)")
NAME = re.compile(r"^(%s)_(?:flow_default(?:_r(\d+))?|(%s)_s(\d+)_(\w+))$"
                  % ("|".join(sorted((d for d, _ in DECKS), key=len, reverse=True)),
                     "|".join(sorted((a for a, _ in ARMS), key=len, reverse=True))))


def num(text):
    try:
        return float(text)
    except ValueError:
        return None


def canon_launch(text):
    """One launch, written two ways (see canon_launch in run_lodo_five.sh): the pinned run on cno-0008 of
    8 Dec recorded ":PE=2 ... --report-bindings, OMP_PLACES=cores OMP_PROC_BIND=close" for ":pe=2"."""
    text = re.sub(r":PE=", ":pe=", text).replace(" --report-bindings", "")
    return re.sub(r", OMP_PLACES=.*$", "", text)


def read_pass(folder):
    """Finished runs of one pass: name -> dict."""
    runs_dir = os.path.join(folder, "runs")
    if not os.path.isdir(runs_dir):
        return None
    env = dict(os.environ, RUNS_DIR=runs_dir)
    env.pop("PIN", None)   # the summary needs no launch
    text = subprocess.run([os.path.join(W, "run_lodo.sh"), "summary"], env=env, capture_output=True, text=True).stdout
    with open(os.path.join(folder, "summary.txt"), "w") as handle:
        handle.write(text)
    runs = {}
    for line in text.splitlines():
        m = LINE.match(line)
        n = NAME.match(m.group(1)) if m else None
        if not n:
            continue
        run = dict(name=m.group(1), deck=n.group(1), arm=n.group(3) or "default",
                   seed=int(n.group(4) if n.group(3) else n.group(2) or 0), set=n.group(5) or "",
                   exit=m.group(2), newton=num(m.group(3)), linear=num(m.group(4)), setup=num(m.group(5)),
                   sim=num(m.group(6)), giveups=num(m.group(7)), amg_changed=num(m.group(8)),
                   failed_linear=num(m.group(10)), failed_newton=num(m.group(11)), linsolve=None, launch="")
        try:
            with open(os.path.join(runs_dir, run["name"], "flow.log"), errors="replace") as handle:
                for row in handle:
                    found = re.match(r"\s*Linear solve time:\s+([\d.]+)", row)
                    if found:
                        run["linsolve"] = float(found.group(1))
        except OSError:
            pass
        try:
            with open(os.path.join(runs_dir, run["name"], "run_info.txt")) as handle:
                for row in handle:
                    if row.startswith("host: "):
                        run["launch"] = canon_launch(row[6:].strip())
        except OSError:
            pass
        run["ok"] = run["exit"] == "0" and None not in (run["newton"], run["linear"], run["setup"], run["sim"])
        if run["ok"]:
            run["wall"] = run["setup"] + run["sim"]
            run["counts"] = (run["newton"], run["linear"], run["giveups"], run["failed_linear"], run["failed_newton"])
        runs[run["name"]] = run
    return runs


def mean(values):
    values = [v for v in values if v is not None]
    return sum(values) / len(values) if values else None


def pct(value, digits=1):
    return "–" if value is None else f"{100 * value:+.{digits}f} %"


def secs(value):
    if value is None:
        return "–"
    return f"{value:.2f}" if value < 20 else f"{value:.1f}"


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1])
    target = sys.argv[2] if len(sys.argv) > 2 else os.path.join(out, "WALL.md")
    passes = []   # (number, runs)
    k = 1
    while True:
        runs = read_pass(out if k == 1 else os.path.join(out, f"pass{k}"))
        if runs is None:
            break
        if runs:
            passes.append((k, runs))
        k += 1
    if not passes:
        sys.exit(f"no finished runs under {out}")
    npass = len(passes)
    problems = []

    # runs that failed, and runs whose counts differ between passes
    bad = set()
    names = sorted({name for _, runs in passes for name in runs})
    for name in names:
        seen = [(p, runs[name]) for p, runs in passes if name in runs]
        for p, run in seen:
            if not run["ok"]:
                problems.append(f"`{name}`, pass {p}: exit {run['exit']}, left out")
                bad.add((p, name))
        good = [(p, run) for p, run in seen if run["ok"]]
        if len({run["counts"] for _, run in good}) > 1:
            detail = "; ".join(f"pass {p}: Newton {run['counts'][0]:.0f}, linear {run['counts'][1]:.0f}, give-ups "
                               f"{run['counts'][2]:.0f}, failed {run['counts'][3]:.0f}/{run['counts'][4]:.0f}"
                               for p, run in good)
            problems.append(f"`{name}`: COUNTS DIFFER between passes ({detail}): left out of every mean")
            bad.update((p, name) for p, _ in good)

    def good_runs(p_runs, select):
        p, runs = p_runs
        return [run for name, run in runs.items() if run["ok"] and (p, name) not in bad and select(run)]

    # the default of each deck in each pass
    default = {}   # (pass, deck) -> dict
    for p_runs in passes:
        for deck, _ in DECKS:
            reps = good_runs(p_runs, lambda run: run["deck"] == deck and run["arm"] == "default")
            if not reps:
                continue
            if len({run["counts"] for run in reps}) > 1:
                problems.append(f"{deck}, pass {p_runs[0]}: the default runs do not have the same counts")
            walls = [run["wall"] for run in reps]
            lins = [run["linsolve"] for run in reps if run["linsolve"] is not None]
            default[p_runs[0], deck] = dict(n=len(reps), wall=statistics.median(walls), walls=sorted(walls),
                                            lin=statistics.median(lins) if lins else None, counts=reps[0]["counts"],
                                            spread=max(walls) / min(walls) - 1 if len(walls) > 1 else None)

    launches = sorted({run["launch"] for _, runs in passes for run in runs.values() if run["launch"]})
    lines = ["# Five-arm leave-one-deck-out benchmark: wall times over the passes", ""]
    lines.append(f"Folder `{out}`. Passes with runs: {npass} ("
                 + ", ".join(f"pass {p}: {sum(1 for r in runs.values() if r['ok'])} finished runs" for p, runs in passes)
                 + "). Launch: " + ("; ".join(launches) if launches else "not recorded") + ".")
    if len(launches) > 1:
        problems.insert(0, "RUNS OF DIFFERENT LAUNCHES in one folder: their wall times must not be compared")
    lines += ["",
              "Wall = setup + simulation, in seconds, mean of the passes. A change is taken against the deck's Flow "
              "default of the same pass (the median of that pass's default runs) and then averaged over the passes. "
              "**Passes differ by** = the largest difference between two passes of the same run's change, in "
              "percentage points: the timing error of the row" + (" (one pass so far: not known)." if npass == 1 else ".")
              + " The range over the seeds is not timing error: each seed is a separately trained pair of models, "
              "and its iteration counts repeat exactly. \"=\" = the runs took exactly the default's iterations, so "
              "the models never acted and any difference in time is timing error.", "",
              "Arms: " + "; ".join(f"`{a}` = {text}" for a, text in ARMS
                                   if any(r["arm"] == a for _, runs in passes for r in runs.values())) + ". "
              "Models: `all5` = trained on Norne, SPE9, SPE11A, SPE11B and Smeaheia; `no<DECK>` = the same without "
              "that deck (the deck is then UNSEEN). Norne MSW, both SPE10 decks and Sleipner are in no training set "
              "(UNSEEN with `all5`).", ""]

    stability, tables = [], []
    for deck, title in DECKS:
        have = [p for p, _ in passes if (p, deck) in default]
        if not have:
            continue
        d_first = default[have[0], deck]
        d_wall = mean([default[p, deck]["wall"] for p in have])
        d_lin = mean([default[p, deck]["lin"] for p in have])
        d_passdiff = (max(default[p, deck]["wall"] for p in have) / min(default[p, deck]["wall"] for p in have) - 1
                      if len(have) > 1 else None)
        table = [f"## {title}", "",
                 f"Flow's default: wall {secs(d_wall)} s, linear solve {secs(d_lin)} s, Newton {d_first['counts'][0]:.0f}, "
                 f"linear iterations {d_first['counts'][1]:.0f}, failed attempts {d_first['counts'][3]:.0f} linear / "
                 f"{d_first['counts'][4]:.0f} Newton. "
                 + " ".join(f"Pass {p}: " + ", ".join(secs(w) for w in default[p, deck]["walls"]) + " s"
                            + ("." if default[p, deck]["spread"] is None
                               else f" (spread {100 * default[p, deck]['spread']:.1f} %).") for p in have), "",
                 "| Models | Arm | Wall of seed 0 / 1 / 2, s | Mean wall, s | Change in wall [seeds: min, max] | "
                 "Passes differ by | Linear solve, s | Change | Newton | Give-ups |",
                 "|---|---|---|---|---|---|---|---|---|---|"]
        worst = None
        keys = sorted({(run["set"], run["arm"]) for _, runs in passes for run in runs.values()
                       if run["deck"] == deck and run["arm"] != "default"},
                      key=lambda key: (key[0] == "all5", [a for a, _ in ARMS].index(key[1])))
        for model_set, arm in keys:
            seeds = sorted({run["seed"] for _, runs in passes for run in runs.values()
                            if (run["deck"], run["set"], run["arm"]) == (deck, model_set, arm)})
            per_seed = []
            for seed in seeds:
                name = f"{deck}_{arm}_s{seed}_{model_set}"
                rows = [(p, runs[name]) for p, runs in passes
                        if name in runs and runs[name]["ok"] and (p, name) not in bad and (p, deck) in default]
                if not rows:
                    continue
                changes = [run["wall"] / default[p, deck]["wall"] - 1 for p, run in rows]
                lin_changes = [run["linsolve"] / default[p, deck]["lin"] - 1 for p, run in rows
                               if run["linsolve"] is not None and default[p, deck]["lin"]]
                per_seed.append(dict(seed=seed, wall=mean([run["wall"] for _, run in rows]), change=mean(changes),
                                     diff=max(changes) - min(changes) if len(changes) > 1 else None,
                                     lin=mean([run["linsolve"] for _, run in rows]), lin_change=mean(lin_changes),
                                     newton=rows[0][1]["counts"][0] / d_first["counts"][0] - 1,
                                     giveups=rows[0][1]["counts"][2],
                                     same=rows[0][1]["counts"][:2] == d_first["counts"][:2] and not rows[0][1]["counts"][2]))
            if not per_seed:
                continue
            diffs = [s["diff"] for s in per_seed if s["diff"] is not None]
            diff = max(diffs) if diffs else None
            if diff is not None:
                worst = diff if worst is None else max(worst, diff)
            seen = "SEEN" if model_set == "all5" and any(model_set != "all5" for model_set, _ in keys) else "UNSEEN"
            same = all(s["same"] for s in per_seed)
            changes = [s["change"] for s in per_seed]
            table.append(
                f"| `{model_set}` ({seen}) | `{arm}` | " + " / ".join(secs(s["wall"]) for s in per_seed)
                + f" | {secs(mean([s['wall'] for s in per_seed]))} | {'= ' if same else ''}**{pct(mean(changes))}** "
                + f"[{pct(min(changes))}, {pct(max(changes))}] | "
                + ("–" if diff is None else f"{100 * diff:.1f} points") + f" | {secs(mean([s['lin'] for s in per_seed]))} | "
                + f"{pct(mean([s['lin_change'] for s in per_seed]))} | {pct(mean([s['newton'] for s in per_seed]))} | "
                + f"{mean([s['giveups'] for s in per_seed]):.1f} |")
        tables += table + [""]
        stability.append(f"| {title} | " + " / ".join(secs(default[p, deck]["wall"]) for p in have) + " | "
                         + " / ".join("–" if default[p, deck]["spread"] is None
                                      else f"{100 * default[p, deck]['spread']:.1f} %" for p in have) + " | "
                         + ("–" if d_passdiff is None else f"{100 * d_passdiff:.1f} %") + " | "
                         + ("–" if worst is None else f"{100 * worst:.1f} points") + " |")

    lines += ["## Checks", ""]
    lines += [f"- {text}" for text in problems] if problems else [
        "- Every run exited 0" + ("." if npass == 1 else " and repeated its iteration counts exactly in every pass.")]
    lines += ["", "## How well the wall times repeat", "",
              "| Deck | Default wall per pass (median), s | Spread of the default runs within a pass | "
              "Default: passes differ by | A change: passes differ by at most |", "|---|---|---|---|---|"]
    lines += stability + [""] + tables
    with open(target + ".new", "w") as handle:
        handle.write("\n".join(lines))
    os.replace(target + ".new", target)
    print(f"wrote {target}: {npass} pass(es), {len(problems)} problem(s)")


if __name__ == "__main__":
    main()
