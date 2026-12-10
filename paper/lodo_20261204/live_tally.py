#!/usr/bin/env python3
"""Writes TALLY.md in this folder: the wall-time tally of the leave-one-deck-out runs in runs/.

run_lodo.sh calls it when a run starts and when it ends; run it by hand at any time.

  live_tally.py            rewrite TALLY.md (and print it with --print)

Wall = setup + simulation time from flow.log, as in the paper campaign (paper_decks_20261203).
Changes are against Flow's default of the same deck in this campaign (the mean of its default runs).
Sleipner had no default run in the campaign of 4 Dec: there the paper campaign's default runs made after
its memory fix of 2026-12-03 20:40 (same binary, command line and deck) are used, if they exist.

Environment (set by run_lodo.sh / run_lodo_five.sh): RUNS_DIR (run folders, default runs/ here),
NPROCS (MPI ranks of a run, default 32), JOBS_FILE / JOBS_DONE (job list and done list, default
jobs.txt / jobs_done.txt here), TALLY (output file, default TALLY.md here), QUEUE_LOG (default queue.log).
"""
import datetime
import glob
import os
import re
import sys
from statistics import mean

W = os.path.dirname(os.path.abspath(__file__))
R = os.environ.get("RUNS_DIR") or os.path.join(W, "runs")
NP = int(os.environ.get("NPROCS") or 32)
JOBS_FILE = os.environ.get("JOBS_FILE") or os.path.join(W, "jobs.txt")
JOBS_DONE = os.environ.get("JOBS_DONE") or os.path.join(W, "jobs_done.txt")
TALLY = os.environ.get("TALLY") or os.path.join(W, "TALLY.md")
QUEUE_LOG = os.environ.get("QUEUE_LOG") or os.path.join(W, "queue.log")
try:   # mpirun flags of the runs (run_lodo_five.sh writes OUT/launch.txt; none = runs before 8 Dec)
    LAUNCH = open(os.path.join(os.path.dirname(os.path.abspath(R)), "launch.txt")).read().strip()
except OSError:
    LAUNCH = "--bind-to none"
PW = os.path.join(os.path.dirname(W), "paper_decks_20261203")

# key, name, held-out set name (rotation deck) or None (test-only deck); queue order
DECKS = [("spe9", "SPE9", "noSPE9"), ("spe10mod01", "SPE10 MOD01-01", None),
         ("norne_msw", "Norne MSW", None), ("norne", "Norne", "noNORNE"),
         ("smeaheia", "Smeaheia", "noSMEAHEIA"), ("spe11a", "SPE11A", "noSPE11A"),
         ("spe10mod02", "SPE10 MOD02-01", None), ("spe11b", "SPE11B", "noSPE11B"),
         ("sleipner", "Sleipner", None)]
# the nine arms of bench_neural_cpr.sh (run_lodo.sh names), in the bench's order
ARMS = [("amg", "AMG alone"), ("amg_norule", "AMG without the rule"),
        ("abort", "abort, from the first step"), ("abort_sw", "abort, waits for the 1st linear failure"),
        ("pair", "AMG + abort, abort from the first step"),
        ("pair_sw", "AMG + abort, abort waits for the 1st linear failure"),
        ("pair_norule", "AMG without the rule + abort from the first step"),
        ("la", "linear-solve abort"), ("pair_la", "AMG + abort (from the first step) + linear-solve abort")]
HEAD = {"amg": "AMG alone", "amg_norule": "AMG no rule", "abort": "abort alone, from start",
        "abort_sw": "abort alone, waits", "pair": "AMG + abort, from start", "pair_sw": "AMG + abort, waits",
        "pair_norule": "AMG no rule + abort", "la": "linear-solve abort alone",
        "pair_la": "AMG + abort + linear-solve abort"}
# single-model arms (9 Dec; selector/README.md): one AMG model file per set, no seeds, one run (as seed 0),
# each with the three-of-three neural abort model of the set.  Shown only when such a run exists.
SINGLE = [("tuned_3of3", "tuned AMG setting (damping 1.3, coarsen target 1200) + three-of-three abort"),
          ("guard_3of3", "grid-size guard + three-of-three abort"),
          ("sel_3of3", "AMG model with a learned fallback (revised selector) + three-of-three abort"),
          ("seed0_3of3", "Seed 0 AMG model at every rebuild (pure neural) + three-of-three abort")]
HEAD.update({"tuned_3of3": "tuned + 3/3", "guard_3of3": "grid-size guard + 3/3",
             "sel_3of3": "revised selector + 3/3", "seed0_3of3": "pure neural + 3/3"})
SINGLE_KEYS = {a for a, _ in SINGLE}
ARM_KEYS = "|".join(sorted((a for a, _ in ARMS + SINGLE), key=len, reverse=True))
DECK_KEYS = "|".join(d for d, _, _ in DECKS)
# Decks whose Flow default has linear-solver failures.  On the others, arms that only act after the
# run's first linear-solver failure repeat Flow's default, and abort repeats pair (the AMG model never
# acted in any pair run there): those arms are not run.
FAIL_DECKS = ("spe11a", "spe11b", "spe10mod02", "norne_msw")
COPY = {"amg": "= default by construction", "abort_sw": "= default by construction",
        "pair_sw": "= default by construction", "abort": "= AMG + abort, from start (AMG never acts)"}


def num(pattern, text, kind=float):
    m = re.search(pattern, text)
    return kind(m.group(1)) if m else None


def read_run(d):
    """Result of a run folder, or None if it does not exist."""
    log = os.path.join(d, "flow.log")
    if not os.path.isdir(d) or not os.path.exists(log):
        return None
    t = open(log, errors="replace").read()
    code = os.path.join(d, "exit_code")
    r = {"exit": open(code).read().strip() if os.path.exists(code) else "running",
         "newton": num(r"Overall Newton Iterations:\s+(\d+)", t, int),
         "linear": num(r"Overall Linear Iterations:\s+(\d+)", t, int),
         "setup": num(r"Setup time:\s+([0-9.]+)", t), "sim": num(r"Simulation time:\s+([0-9.]+)", t)}
    r["wall"] = r["setup"] + r["sim"] if r["setup"] is not None and r["sim"] is not None else None
    g = lf = nf = amg = amgc = ended = 0
    for f in glob.glob(os.path.join(d, "*.DBG"))[:1]:
        for line in open(f, errors="replace"):
            if "NeuralAbortPolicy: giving up" in line:
                g += 1
            elif "NeuralLinearAbortPolicy: linear solve ended" in line:
                ended += 1
            elif "NeuralCprPolicy AMG decision" in line:
                amg += 1
                amgc += not re.search(r"damping=1\.0+ coarsenTarget=1200 ", line)
            elif "Caught Exception" in line:
                if "Convergence failure for linear solver" in line and "neural abort policy" not in line:
                    lf += 1
                elif "Solver convergence failure" in line:
                    nf += 1
    r["giveups"], r["linfail"], r["newtonfail"], r["amg"], r["amgchanged"] = g, lf, nf, amg, amgc
    r["ended"] = ended
    p = os.path.join(d, "max_flow_procs")
    r["procs"] = int(open(p).read().strip()) if os.path.exists(p) else None
    return r


def ok(r):
    return r is not None and r["exit"] == "0" and r["wall"] is not None


def same(r, base):
    """The models never acted and the run took the default's iterations: wall differences are noise."""
    return (base is not None and r["giveups"] == 0 and r["amgchanged"] == 0 and r["ended"] == 0
            and r["newton"] == base["newton"] and r["linear"] == base["linear"])


def chg(a, b):
    return f"{100.0 * (a - b) / b:+.1f} %".replace("-", "−")


def own_defaults(deck):
    """This campaign's default runs of a deck (repeats included) that ran alone."""
    out = []
    for n in sorted(glob.glob(os.path.join(R, f"{deck}_flow_default")) + glob.glob(os.path.join(R, f"{deck}_flow_default_r*"))):
        r = read_run(n)
        if ok(r) and (r["procs"] or 0) <= NP:
            out.append(r)
    return out


def default_of(deck):
    """Flow's default of a deck: the mean of this campaign's default runs; for Sleipner without one (the
    campaign of 4 Dec) the paper campaign's clean runs."""
    own = own_defaults(deck)
    if own:
        runs, src = own, f"this campaign, {len(own)} run{'s' if len(own) != 1 else ''}"
    elif deck == "sleipner":
        names = sorted(glob.glob(os.path.join(PW, "runs", "sleipner_flow_default*")))
        runs = []
        for n in names:
            info = os.path.join(n, "run_info.txt")
            if os.path.exists(info) and "GB free per NUMA node" in open(info).read():
                r = read_run(n)
                if ok(r) and (r["procs"] or 0) <= NP:
                    runs.append(r)
        src = f"paper campaign, {len(runs)} run{'s' if len(runs) != 1 else ''}"
    else:
        r = read_run(os.path.join(R, f"{deck}_flow_default"))
        runs, src = ([r] if ok(r) else []), "this campaign"
    if not runs:
        return None
    return {"wall": mean(r["wall"] for r in runs), "walls": [r["wall"] for r in runs],
            "newton": round(mean(r["newton"] for r in runs)), "linear": round(mean(r["linear"] for r in runs)),
            "linfail": runs[0]["linfail"], "newtonfail": runs[0]["newtonfail"], "src": src}


def paper_defaults(deck):
    """The paper campaign's Flow's-default runs of a deck made after its memory fix (same binary,
    command line and deck file), as a reference for this campaign's single default run."""
    out = []
    for n in sorted(glob.glob(os.path.join(PW, "runs", f"{deck}_flow_default*"))):
        info = os.path.join(n, "run_info.txt")
        if os.path.exists(info) and "GB free per NUMA node" in open(info).read():
            r = read_run(n)
            if ok(r) and (r["procs"] or 0) <= NP:
                out.append(r)
    return out


def own_default_overlap(deck):
    """Flow processes seen during this campaign's default run of a deck, if more than its own NP."""
    r = read_run(os.path.join(R, f"{deck}_flow_default"))
    return r["procs"] if r and (r["procs"] or 0) > NP else None


def model_rows(name, held):
    """(set, label) per model row of a deck."""
    if held:
        return [(held, f"trained without {name}: **UNSEEN**"), ("all5", f"trained with {name}: SEEN")]
    return [("all5", "deck in no training set: **UNSEEN**")]


def has_failures(deck):
    """Flow's default of the deck has linear-solver failures: from its default run, else FAIL_DECKS."""
    base = default_of(deck)
    return base["linfail"] > 0 if base else deck in FAIL_DECKS


def single_arms():
    """The single-model arms that have a run folder."""
    return [a for a in SINGLE if glob.glob(os.path.join(R, f"*_{a[0]}_s0_*"))]


def arms_of(deck):
    """abort is shown on a deck without failures too when it has runs there (bench_neural_cpr_table.sh)."""
    if has_failures(deck):
        return ARMS + single_arms()
    return [a for a in ARMS if a[0] not in COPY or (a[0] == "abort" and glob.glob(os.path.join(R, f"{deck}_abort_s*")))] + single_arms()


def seeds(deck, arm, s):
    """The runs of an arm: one per seed; a single-model arm has one run."""
    return [read_run(os.path.join(R, f"{deck}_{arm}_s{k}_{s}")) for k in range(1 if arm in SINGLE_KEYS else 3)]


def reached(d):
    prt = glob.glob(os.path.join(d, "*.PRT"))
    last = None
    if prt:
        for line in open(prt[0], errors="replace"):
            m = re.match(r"Report step\s+\d+/\d+ at day ([0-9.]+)/([0-9.]+)", line)
            if m:
                last = m
    return f"day {float(last.group(1)):,.0f} of {float(last.group(2)):,.0f}" if last else "no report step yet"


def job_of(name):
    """The jobs.txt line of a run folder."""
    m = re.fullmatch(r"(.+)_flow_default", name)
    if m:
        return f"{m.group(1)} default 0"
    m = re.fullmatch(rf"({DECK_KEYS})_lalog", name)
    if m:
        return f"{m.group(1)} lalog 0"
    m = re.fullmatch(rf"({DECK_KEYS})_({ARM_KEYS})_s(\d)_(\w+)", name)
    return f"{m.group(1)} {m.group(2)} {m.group(3)} {m.group(4)}" if m else name


def all_jobs():
    if not os.path.exists(JOBS_FILE):
        return []
    return [j for j in (line.split("#")[0].strip() for line in open(JOBS_FILE)) if j]


def next_jobs():
    done = set(x.strip() for x in open(JOBS_DONE) if x.strip()) if os.path.exists(JOBS_DONE) else set()
    return [j for j in all_jobs() if j not in done]


def main():
    now = datetime.datetime.now()
    out = [f"# Leave-one-deck-out campaign: wall-time tally, updated {now:%Y-%m-%d %H:%M:%S}", ""]
    jobs = next_jobs()
    live = sorted(n for n in os.listdir(R) if os.path.exists(os.path.join(R, n, ".running")))
    running = {job_of(n) for n in live}
    upcoming = [j for j in jobs if j not in running]
    for n in live:
        info = open(os.path.join(R, n, "run_info.txt")).read()
        m = re.search(r"start \S+ (\d\d:\d\d)", info)
        out.append(f"**Running:** `{n}`, started {m.group(1) if m else '?'}; {reached(os.path.join(R, n))} at {now:%H:%M}.")
    if not live:
        last = open(QUEUE_LOG).read().strip().splitlines()[-1:] if os.path.exists(QUEUE_LOG) else []
        out.append("**Running:** no Flow run at the moment of this update"
                   + (f"; last queue line: `{last[0]}`" if last else "") + ".")
    total = len(all_jobs())
    done = total - len(jobs)
    out.append(f"**Runs finished:** {done} of {total}." + (" **Next:** " + ", ".join(f"`{j}`" for j in upcoming[:5])
                                                     + (f", and {len(upcoming) - 5} more." if len(upcoming) > 5 else ".")
                                                     if upcoming else ""))
    out += ["",
            "Neural models: AMG model (five inputs; with its rule it acts only after the run's first "
            "linear-solver failure), abort model, linear-solve abort model (threshold 0.9; added 7 Dec, "
            "`train_linabort.sh`). Model sets: `all5` = trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia; "
            "`noX` = the same without deck X. Norne MSW, both SPE10 decks and Sleipner are in no training set "
            "of any of the three models. Seed i = AMG pack p(i+1) + abort seed s(i) + linear-solve abort seed s(i).",
            "",
            "Arms (the nine of `bench_neural_cpr.sh`): " + "; ".join(f"`{a}` = {t}" for a, t in ARMS) + ". "
            "On decks whose Flow default has no linear-solver failure (SPE9, SPE10 MOD01-01, Norne, Smeaheia, "
            "Sleipner) `amg`, `abort_sw` and `pair_sw` repeat Flow's default by construction and `abort` repeats "
            "`pair`, so they are not run there."
            + (" Single-model arms (one AMG model file per set, no seeds, one run, acting from the first step; "
               "`selector/README.md`): " + "; ".join(f"`{a}` = {t}" for a, t in single_arms())
               + ". The grid-size guard and the AMG model with a learned fallback have hold-out models for "
               "SPE11A and SPE11B only." if single_arms() else ""), "",
            f"Launch: mpirun {LAUNCH} ({'pinned: every rank on cores of its own, NUMA-locally' if 'bind-to core' in LAUNCH else 'not pinned'}). "
            f"Wall = setup + simulation, {NP} ranks. Wall swings by a few per cent between identical "
            "runs (SPE11B: 4.8 s RMS); Newton and linear counts are exact. Changes are against Flow's default "
            "of the same deck (the mean of its default runs; Sleipner in the campaign of 4 Dec: the paper "
            "campaign's default runs).", ""]

    # ---- overview
    out += ["## Overview: change of the mean wall over the finished seeds (of the Newton iterations)", "",
            "\"=\" = same iterations as the default, the models never acted (wall difference = noise). "
            "\"n/3\" = seeds finished. Bold = the quickest of the row.", "",
            "| Deck | Models | Flow's default | " + " | ".join(HEAD[a] for a, _ in ARMS + single_arms()) + " |",
            "|---|---|---" + "|---" * len(ARMS + single_arms()) + "|"]
    for deck, name, held in DECKS:
        base = default_of(deck)
        for s, label in model_rows(name, held):
            cells, walls = [], []
            for arm, _ in ARMS + single_arms():
                if not has_failures(deck) and arm in COPY:
                    cells.append(COPY[arm].split(" (")[0])
                    walls.append(None)
                    continue
                runs = [r for r in seeds(deck, arm, s) if ok(r) and (r["procs"] or 0) <= NP + 1]
                part = "" if len(runs) == (1 if arm in SINGLE_KEYS else 3) else f", {len(runs)}/3"
                if runs and base and all(same(r, base) for r in runs):
                    cells.append(f"={part}")
                    walls.append(None)
                elif runs and base:
                    w, n = mean(r["wall"] for r in runs), mean(r["newton"] for r in runs)
                    cells.append(f"{chg(w, base['wall'])} ({chg(n, base['newton'])}){part}")
                    walls.append(w)
                elif runs:
                    cells.append(f"{mean(r['wall'] for r in runs):.1f} s{part}, no default yet")
                    walls.append(None)
                else:
                    cells.append("–")
                    walls.append(None)
            if base:
                best = min([base["wall"]] + [w for w in walls if w is not None])
                cells = [f"**{c}**" if w is not None and w == best and w != base["wall"] else c
                         for c, w in zip(cells, walls)]
                d = f"{base['wall']:.1f} s, Newton {base['newton']:,}"
                if own_default_overlap(deck):
                    d += f" (other Flow processes alongside: {own_default_overlap(deck)} seen)"
                d = f"**{d}**" if best == base["wall"] and any(w is not None for w in walls) else d
            else:
                d = "–"
            out.append(f"| {name} | {s}: {label} | {d} | " + " | ".join(cells) + " |")
    out.append("")

    # ---- per deck, per seed
    out += ["## Per deck: every run", "",
            "Cell = wall (Newton); \"+1\" = one extra short-lived flow process was seen during the run (not a "
            "second MPI run; the machine has 144 cores; kept in the mean); \"overlap\" = another Flow run ran "
            "alongside (not in the mean); \"=\" = the models never acted and the run took the default's Newton and "
            "linear iterations, so its wall differs from the default's by noise only. Failed attempts: linear / "
            "Newton, mean over seeds; give-ups = attempts the abort model ended early, mean over seeds; AMG picks "
            "changed = AMG decisions (all seeds) where the AMG model picked other than Flow's default; solves ended = "
            "linear solves the linear-solve abort model ended, mean over seeds (they count as linear failures)."
            + (" A single-model arm has one run, shown under Seed 0." if single_arms() else ""), ""]
    for deck, name, held in DECKS:
        base = default_of(deck)
        rows = []
        for s, label in model_rows(name, held):
            for arm, text in arms_of(deck):
                rs = seeds(deck, arm, s)
                if all(r is None for r in rs):
                    continue
                cells = []
                for r in rs + [None] * (3 - len(rs)):   # a single-model arm: its one run under Seed 0
                    if r is None:
                        cells.append("–")
                    elif ok(r):
                        cells.append(f"{r['wall']:.1f} ({r['newton']:,})"
                                     + (" overlap" if (r["procs"] or 0) > NP + 1 else " +1" if r["procs"] == NP + 1 else "")
                                     + (" =" if same(r, base) else ""))
                    else:
                        cells.append("running" if r["exit"] == "running" else f"exit {r['exit']}")
                fin = [r for r in rs if ok(r) and (r["procs"] or 0) <= NP + 1]
                if fin:
                    w, n = mean(r["wall"] for r in fin), mean(r["newton"] for r in fin)
                    rel = f"{chg(w, base['wall'])} ({chg(n, base['newton'])})" if base else "–"
                    fails = f"{mean(r['linfail'] for r in fin):.1f} / {mean(r['newtonfail'] for r in fin):.1f}"
                    amg = f"{sum(r['amgchanged'] for r in fin)} of {sum(r['amg'] for r in fin)}"
                    rows.append(f"| {text} | {s}: {label} | {' | '.join(cells)} | {w:.1f} s | {rel} | {fails} | "
                                f"{mean(r['giveups'] for r in fin):.1f} | {amg} | {mean(r['ended'] for r in fin):.1f} |")
                else:
                    rows.append(f"| {text} | {s}: {label} | {' | '.join(cells)} | – | – | – | – | – | – |")
        if not rows and not base:
            continue
        out += [f"### {name}" + ("" if held else " (in no training set)"), ""]
        if base:
            out.append(f"Flow's default ({base['src']}): {base['wall']:.1f} s"
                       + (f" (runs {', '.join(f'{x:.1f}' for x in base['walls'])})" if len(base["walls"]) > 1 else "")
                       + f", Newton {base['newton']:,}, linear {base['linear']:,}, failed attempts "
                       f"{base['linfail']} linear / {base['newtonfail']} Newton.")
        else:
            out.append("Flow's default: no run yet.")
        if own_default_overlap(deck):
            out.append(f"**This default run had other Flow processes alongside ({own_default_overlap(deck)} flow processes "
                       f"seen, ours are {NP}): its wall may be too high, and the changes below too favourable.**")
        ref = paper_defaults(deck) if deck != "sleipner" else []
        if ref:
            w = mean(r["wall"] for r in ref)
            out.append(f"Reference: the paper campaign's default runs after its memory fix (same binary, command line "
                       f"and deck): {', '.join(format(r['wall'], '.1f') for r in ref)} s, mean {w:.1f} s, Newton "
                       f"{ref[0]['newton']:,}.")
        if rows:
            out += ["", "| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |",
                    "|---|---|---|---|---|---|---|---|---|---|---|"] + rows
        out.append("")

    text = "\n".join(out)
    tmp = TALLY + ".new"
    open(tmp, "w").write(text)
    os.replace(tmp, TALLY)
    if "--print" in sys.argv:
        print(text)


if __name__ == "__main__":
    main()
