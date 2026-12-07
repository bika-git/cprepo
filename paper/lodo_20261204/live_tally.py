#!/usr/bin/env python3
"""Writes TALLY.md in this folder: the wall-time tally of the leave-one-deck-out runs in runs/.

run_lodo.sh calls it when a run starts and when it ends; run it by hand at any time.

  live_tally.py            rewrite TALLY.md (and print it with --print)

Wall = setup + simulation time from flow.log, as in the paper campaign (tmp/paper_decks_20261203).
Changes are against Flow's default of the same deck in this campaign; Sleipner has no default run
here, its changes are against the paper campaign's default runs made after the memory fix of
2026-12-03 20:40 (same binary, command line and deck).
"""
import datetime
import glob
import os
import re
import sys
from statistics import mean

W = os.path.dirname(os.path.abspath(__file__))
R = os.path.join(W, "runs")
PW = os.path.join(os.path.dirname(W), "paper_decks_20261203")

# key, name, held-out set name (rotation deck) or None (test-only deck); queue order
DECKS = [("spe9", "SPE9", "noSPE9"), ("spe10mod01", "SPE10 MOD01-01", None),
         ("norne_msw", "Norne MSW", None), ("norne", "Norne", "noNORNE"),
         ("smeaheia", "Smeaheia", "noSMEAHEIA"), ("spe11a", "SPE11A", "noSPE11A"),
         ("spe10mod02", "SPE10 MOD02-01", None), ("spe11b", "SPE11B", "noSPE11B"),
         ("sleipner", "Sleipner", None)]
ARMS = [("pair_sw", "AMG + abort, abort waits for the 1st linear failure"),
        ("pair", "AMG + abort, abort from the first step")]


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
    g = lf = nf = amg = amgc = 0
    for f in glob.glob(os.path.join(d, "*.DBG"))[:1]:
        for line in open(f, errors="replace"):
            if "NeuralAbortPolicy: giving up" in line:
                g += 1
            elif "NeuralCprPolicy AMG decision" in line:
                amg += 1
                amgc += not re.search(r"damping=1\.0+ coarsenTarget=1200 ", line)
            elif "Caught Exception" in line:
                if "Convergence failure for linear solver" in line and "neural abort policy" not in line:
                    lf += 1
                elif "Solver convergence failure" in line:
                    nf += 1
    r["giveups"], r["linfail"], r["newtonfail"], r["amg"], r["amgchanged"] = g, lf, nf, amg, amgc
    p = os.path.join(d, "max_flow_procs")
    r["procs"] = int(open(p).read().strip()) if os.path.exists(p) else None
    return r


def ok(r):
    return r is not None and r["exit"] == "0" and r["wall"] is not None


def same(r, base):
    """The models never acted and the run took the default's iterations: wall differences are noise."""
    return (base is not None and r["giveups"] == 0 and r["amgchanged"] == 0
            and r["newton"] == base["newton"] and r["linear"] == base["linear"])


def chg(a, b):
    return f"{100.0 * (a - b) / b:+.1f} %".replace("-", "−")


def default_of(deck):
    """Flow's default of a deck: this campaign's run, or for Sleipner the paper campaign's clean runs."""
    if deck == "sleipner":
        names = sorted(glob.glob(os.path.join(PW, "runs", "sleipner_flow_default*")))
        runs = []
        for n in names:
            info = os.path.join(n, "run_info.txt")
            if os.path.exists(info) and "GB free per NUMA node" in open(info).read():
                r = read_run(n)
                if ok(r) and (r["procs"] or 0) <= 32:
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
            if ok(r) and (r["procs"] or 0) <= 32:
                out.append(r)
    return out


def own_default_overlap(deck):
    """Flow processes seen during this campaign's default run of a deck, if more than its own 32."""
    r = read_run(os.path.join(R, f"{deck}_flow_default"))
    return r["procs"] if r and (r["procs"] or 0) > 32 else None


def model_rows(name, held):
    """(set, label) per model row of a deck."""
    if held:
        return [(held, f"trained without {name}: **UNSEEN**"), ("all5", f"trained with {name}: SEEN")]
    return [("all5", "deck in no training set: **UNSEEN**")]


def arms_of(deck):
    return ARMS if deck in ("spe11a", "spe11b", "spe10mod02", "norne_msw") else ARMS[1:]


def seeds(deck, arm, s):
    return [read_run(os.path.join(R, f"{deck}_{arm}_s{k}_{s}")) for k in range(3)]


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
    m = re.fullmatch(r"(.+)_(pair_sw|pair)_s(\d)_(\w+)", name)
    return f"{m.group(1)} {m.group(2)} {m.group(3)} {m.group(4)}" if m else name


def next_jobs():
    done = set(x.strip() for x in open(os.path.join(W, "jobs_done.txt")) if x.strip())
    return [j for j in (line.split("#")[0].strip() for line in open(os.path.join(W, "jobs.txt")))
            if j and j not in done]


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
        last = open(os.path.join(W, "queue.log")).read().strip().splitlines()[-1:]
        out.append("**Running:** no Flow run at the moment of this update"
                   + (f"; last queue line: `{last[0]}`" if last else "") + ".")
    done = 68 - len(jobs)
    out.append(f"**Runs finished:** {done} of 68." + (" **Next:** " + ", ".join(f"`{j}`" for j in upcoming[:5])
                                                     + (f", and {len(upcoming) - 5} more." if len(upcoming) > 5 else ".")
                                                     if upcoming else ""))
    out += ["",
            "Neural models: AMG model (five inputs; acts only after the run's first linear-solver failure) "
            "+ abort model. Model sets: `all5` = trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia; "
            "`noX` = the same without deck X. Norne MSW, both SPE10 decks and Sleipner are in no training set. "
            "Seed i = AMG pack p(i+1) + abort seed s(i).", "",
            "Wall = setup + simulation, 32 ranks x 2 threads. Wall swings by a few per cent between identical "
            "runs (SPE11B: 4.8 s RMS); Newton and linear counts are exact. Changes are against Flow's default "
            "of the same deck (one run each; Sleipner: the paper campaign's default runs).", ""]

    # ---- overview
    out += ["## Overview: mean wall over the finished seeds (Newton change in brackets)", "",
            "| Deck | Models | Flow's default | AMG + abort, waits | AMG + abort, from start |",
            "|---|---|---|---|---|"]
    for deck, name, held in DECKS:
        base = default_of(deck)
        for s, label in model_rows(name, held):
            cells, walls = [], []
            for arm, _ in ARMS:
                if (arm, _) not in arms_of(deck):
                    cells.append("= default by construction")
                    walls.append(None)
                    continue
                runs = [r for r in seeds(deck, arm, s) if ok(r) and (r["procs"] or 0) <= 33]
                if runs and base and all(same(r, base) for r in runs):
                    w = mean(r["wall"] for r in runs)
                    cells.append(f"{w:.1f} s: same iterations as the default, models never acted (noise)"
                                 + ("" if len(runs) == 3 else f", {len(runs)} of 3 seeds"))
                    walls.append(None)
                elif runs and base:
                    w, n = mean(r["wall"] for r in runs), mean(r["newton"] for r in runs)
                    cells.append(f"{w:.1f} s, {chg(w, base['wall'])} ({chg(n, base['newton'])})"
                                 + ("" if len(runs) == 3 else f", {len(runs)} of 3 seeds"))
                    walls.append(w)
                elif runs:
                    w = mean(r["wall"] for r in runs)
                    cells.append(f"{w:.1f} s ({len(runs)} of 3 seeds; no default yet)")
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
            out.append(f"| {name} | {s}: {label} | {d} | {cells[0]} | {cells[1]} |")
    out.append("")

    # ---- per deck, per seed
    out += ["## Per deck: every run", "",
            "Cell = wall (Newton); \"+1\" = one extra short-lived flow process was seen during the run (not a "
            "second MPI run; the machine has 144 cores; kept in the mean); \"overlap\" = another Flow run ran "
            "alongside (not in the mean); \"=\" = the models never acted and the run took the default's Newton and "
            "linear iterations, so its wall differs from the default's by noise only. Failed attempts: linear / "
            "Newton, mean over seeds; give-ups = attempts the abort model ended early, mean over seeds; AMG picks "
            "changed = AMG decisions (all seeds) where the AMG model picked other than Flow's default.", ""]
    for deck, name, held in DECKS:
        base = default_of(deck)
        rows = []
        for s, label in model_rows(name, held):
            for arm, text in arms_of(deck):
                rs = seeds(deck, arm, s)
                if all(r is None for r in rs):
                    continue
                cells = []
                for r in rs:
                    if r is None:
                        cells.append("–")
                    elif ok(r):
                        cells.append(f"{r['wall']:.1f} ({r['newton']:,})"
                                     + (" overlap" if (r["procs"] or 0) > 33 else " +1" if r["procs"] == 33 else "")
                                     + (" =" if same(r, base) else ""))
                    else:
                        cells.append("running" if r["exit"] == "running" else f"exit {r['exit']}")
                fin = [r for r in rs if ok(r) and (r["procs"] or 0) <= 33]
                if fin:
                    w, n = mean(r["wall"] for r in fin), mean(r["newton"] for r in fin)
                    rel = f"{chg(w, base['wall'])} ({chg(n, base['newton'])})" if base else "–"
                    fails = f"{mean(r['linfail'] for r in fin):.1f} / {mean(r['newtonfail'] for r in fin):.1f}"
                    amg = f"{sum(r['amgchanged'] for r in fin)} of {sum(r['amg'] for r in fin)}"
                    rows.append(f"| {text} | {s}: {label} | {' | '.join(cells)} | {w:.1f} s | {rel} | {fails} | "
                                f"{mean(r['giveups'] for r in fin):.1f} | {amg} |")
                else:
                    rows.append(f"| {text} | {s}: {label} | {' | '.join(cells)} | – | – | – | – | – |")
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
                       "seen, ours are 32): its wall may be too high, and the changes below too favourable.**")
        ref = paper_defaults(deck) if deck != "sleipner" else []
        if ref:
            w = mean(r["wall"] for r in ref)
            out.append(f"Reference: the paper campaign's default runs after its memory fix (same binary, command line "
                       f"and deck): {', '.join(f'{r['wall']:.1f}' for r in ref)} s, mean {w:.1f} s, Newton "
                       f"{ref[0]['newton']:,}.")
        if rows:
            out += ["", "| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |",
                    "|---|---|---|---|---|---|---|---|---|---|"] + rows
        out.append("")

    text = "\n".join(out)
    tmp = os.path.join(W, "TALLY.md.new")
    open(tmp, "w").write(text)
    os.replace(tmp, os.path.join(W, "TALLY.md"))
    if "--print" in sys.argv:
        print(text)


if __name__ == "__main__":
    main()
