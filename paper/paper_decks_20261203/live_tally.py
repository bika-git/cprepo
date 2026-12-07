#!/usr/bin/env python3
"""Writes TALLY.md in this folder: the wall-time tally of every run in runs/.

run_models.sh calls it before a run starts ("running <job words>") and after a run
ends (no arguments), so the file is current whenever Flow is not running.

  live_tally.py                      rewrite TALLY.md
  live_tally.py running <job ...>    same, and name the run that is about to start

Wall = setup + simulation time.  Changes are against Flow's default of the same deck
in this campaign.  Finished runs are cached in .tally_cache.json.
"""
import datetime
import glob
import json
import os
import re
import subprocess
import sys
from statistics import mean

W = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, W)
import tally  # noqa: E402

R = os.path.join(W, "runs")
CACHE = os.path.join(W, ".tally_cache.json")
ARMS = [("pair_sw", "AMG + abort, waits"), ("pair", "AMG + abort, from start"),
        ("abort_sw", "abort alone, waits"), ("abort", "abort alone, from start")]
# key, title, label of the main models, label of the hold-out models (None = no hold-out)
DECKS = [
    ("spe11a", "SPE11A: training deck", "main, SEEN", "hold-out (no SPE11A), **UNSEEN**"),
    ("spe11b", "SPE11B: training deck", "main, SEEN", "hold-out (no SPE11B), **UNSEEN**"),
    ("smeaheia", "Smeaheia: training deck", "main, SEEN", None),
    ("spe11a_coarse", "SPE11A coarse grid (55x1x74 example deck, 5 h): new grid of a training case",
     "main (SPE11A in training), new grid", "hold-out (no SPE11A), **UNSEEN**"),
    ("spe11a_r1_5h", "SPE11A r1, 5 h (Cartesian 1 cm, uncapped capillary pressure): new grid of a training case",
     "main (SPE11A in training), new grid", "hold-out (no SPE11A), **UNSEEN**"),
    ("spe11a_cart5h", "SPE11A Cartesian 1 cm, 5 h (training deck's tables): new grid of a training case",
     "main (SPE11A in training), new grid", "hold-out (no SPE11A), **UNSEEN**"),
    ("spe11b_r2", "SPE11B r2: new grid of a training case", "main (SPE11B in training), new grid",
     "hold-out (no SPE11B), **UNSEEN**"),
    ("spe11b_r3", "SPE11B r3 (convective): new grid of a training case",
     "main (SPE11B in training), new grid", "hold-out (no SPE11B), **UNSEEN**"),
    ("spe11b_fullcp3_50y", "SPE11B full_cp3 (5 m grid, 376,768 cells), cut at year 50 = end of injection: "
     "new grid of a training case", "main (SPE11B in training), new grid", "hold-out (no SPE11B), **UNSEEN**"),
    ("norne_msw", "Norne MSW: deck in no training set", "main, **UNSEEN** deck", None),
    ("statoil_sector", "Statoil sector model: deck in no training set", "main, **UNSEEN** deck", None),
    ("sleipner", "Sleipner: deck in no training set", "main, **UNSEEN** deck", None),
    ("spe11c", "SPE11C: deck in no training set", "main, **UNSEEN** deck", None),
]
NAMES = {k: t.split(":")[0] for k, t, _, _ in DECKS}
# Runs stopped by hand on purpose, whose stale .running marker is not a dead queue
SET_ASIDE = {"sleipner_ref3_s0": "accuracy reference (Flow's default with time steps of at most 3 days and no relaxed "
             "acceptance), stopped by hand at report step 43 of 171 as planned; only its restart steps 1-40 are used "
             "(reference_sleipner_20261204.txt)"}
# 2026-12-04/05: neural linear-solve abort (uncommitted binary flow_linabort_20261204, threshold 0.9)
LA_ARMS = [("la", "**linear-solve abort** alone"), ("pair_la", "AMG + abort, from start, + **linear-solve abort**")]
# 2026-12-05: neural AMG model alone (acts after the run's first linear-solver failure), shown where it was run
AMG_ARMS = [("amg", "AMG alone")]
# 2026-12-03 23:55: neural abort models retrained with the four paper-deck logging runs added
# (run names without the _unseen suffix): abort10 = ten decks, this deck in training; abort9 = this deck left out
EXTRA = [("abort10", "abort alone, from start, 10-deck model", "10-deck abort model, this deck SEEN"),
         ("abort9", "abort alone, from start, 9-deck model", "9-deck abort model, this deck left out, **UNSEEN**")]
# the 9-deck model without Smeaheia's log run still has Smeaheia's older sweep from the six-deck list
EXTRA_LABEL = {("smeaheia", "abort9"): "9-deck abort model without Smeaheia's log run (its older sweep is in), SEEN"}
PRE = "†"   # seed run before the memory fix of 2026-12-03 20:40


def load_cache():
    try:
        return json.load(open(CACHE))
    except (OSError, ValueError):
        return {}


def read(cache, name):
    """Result of runs/<name>, or None; finished runs come from the cache."""
    d = os.path.join(R, name)
    code = os.path.join(d, "exit_code")
    if not os.path.isdir(d):
        return None
    stamp = os.path.getmtime(code) if os.path.exists(code) else None
    hit = cache.get(name)
    if stamp is not None and hit and hit.get("stamp") == stamp:
        return hit["run"]
    run = tally.read_run(d)
    if run is not None and stamp is not None:
        cache[name] = {"stamp": stamp, "run": run}
    return run


def ok(r):
    return r is not None and r["exit"] == "0" and r["wall"] is not None


def pct(a, b):
    return 100.0 * (a - b) / b


def sec(x):
    return f"{x:.1f} s"


def chg(a, b):
    return f"{pct(a, b):+.1f} %".replace("-", "−")


def clean(name):
    """Run started after the memory fix of 2026-12-03 20:40 (free memory on every NUMA node)."""
    info = os.path.join(R, name, "run_info.txt")
    return os.path.exists(info) and "GB free per NUMA node" in open(info).read()


def default_of(cache, deck):
    """Flow's default of a deck: the mean over its finished runs (first run + repeats);
    only the runs after the memory fix when there are any."""
    names = [f"{deck}_flow_default"] + [f"{deck}_flow_default_r{i}" for i in range(1, 6)]
    names = [n for n in names if ok(read(cache, n)) and (read(cache, n).get("procs") or 0) <= 32]
    if any(clean(n) for n in names):
        names = [n for n in names if clean(n)]
    runs = [read(cache, n) for n in names]
    if not runs:
        return None
    return {"exit": "0", "wall": mean(r["wall"] for r in runs), "walls": [r["wall"] for r in runs],
            "newton": round(mean(r["newton"] for r in runs)), "linear": round(mean(r["linear"] for r in runs)),
            "linfail": runs[0]["linfail"], "same": len({r["newton"] for r in runs}) == 1,
            "clean": clean(names[0])}


def seeds_of(cache, deck, arm, unseen):
    out = []
    for s in range(3):
        name = f"{deck}_{arm}_s{s}" + ("_unseen" if unseen else "")
        if not clean(name) and ok(read(cache, name + "_rerun_clean")) and clean(name + "_rerun_clean"):
            name += "_rerun_clean"   # the same seed repeated after the memory fix: use the repeat
        r = read(cache, name)
        if r is None:
            out.append(None)
        elif ok(r) and (r.get("procs") or 0) > 32:
            out.append(f"{r['wall']:.1f} (overlap)")   # another Flow process ran alongside: not in the mean
        elif ok(r):
            out.append(dict(r, pre=not clean(name), name=name))
        else:
            out.append("running" if r["exit"] == "running" else f"exit {r['exit']}")
    return out


def reached(name):
    """How far an unfinished run came, from its PRT file."""
    prt = glob.glob(os.path.join(R, name, "*.PRT"))
    if not prt:
        return ""
    last = None
    for line in open(prt[0], errors="replace"):
        m = re.match(r"Report step\s+\d+/\d+ at day ([0-9.]+)/([0-9.]+)", line)
        if m:
            last = m
    return f"reached day {float(last.group(1)):,.0f} of {float(last.group(2)):,.0f}" if last else ""


def lin_setup(name):
    """Flow's "Linear setup" time of a finished run."""
    d = os.path.join(R, name)
    for f in [os.path.join(d, "flow.log")] + glob.glob(os.path.join(d, "*.PRT")):
        if os.path.exists(f):
            m = re.findall(r"Linear setup:\s+([0-9.]+) s", open(f, errors="replace").read())
            if m:
                return f"{float(m[-1]):.1f} s"
    return "–"


ND = [("nd_ds005", "saturation change per Newton update at most 0.05 (default 0.2)"),
      ("nd_ds01", "saturation change per Newton update at most 0.1 (default 0.2)"),
      ("nd_ds04", "saturation change per Newton update at most 0.4 (default 0.2)"),
      ("nd_dp015", "relative pressure change per Newton update at most 0.15 (default 0.3)"),
      ("nd_dp06", "relative pressure change per Newton update at most 0.6 (default 0.3)"),
      ("nd_relax01", "damping on oscillation down to 0.1 (default 0.5)"),
      ("nd_relax03", "damping on oscillation down to 0.3 (default 0.5)"),
      ("nd_sor", "SOR relaxation on oscillation instead of damping"),
      ("nd_proj", "saturations projected after each Newton update"),
      ("rdoff", "new binary, retry switch off (must equal the default)"),
      ("rd_same", "**damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1"),
      ("rd_cut", "**damped retry**: step cut as usual, the retry runs with ds-max 0.1")]
# 2026-12-04 04:00: start-guess extrapolation probe (binaries flow_extrap_20261204, flow_extrap2_20261204)
EX = [("extrapoff", "extrapolation binary, switch off (must equal the default)"),
      ("extrap", "each step starts from the state extrapolated from the last two accepted steps"),
      ("extrap_p", "the same for pressure only, never more than the last step's change"),
      ("extrap_r1", "the same for all variables, never more than the last step's change")]
# 2026-12-04 evening: local repair check (run_models.sh arms nlddoff, nldd<N>)
NL = [("nlddoff", "local-solve mode on, local solves never start (must equal the default)"),
      ("nldd3", "local solves after the first 3 Newton iterations of a step")]


def newton_fails(cache, name):
    """Failed attempts that ended at the Newton iteration limit (DBG), cached for finished runs."""
    d = os.path.join(R, name)
    dbg = glob.glob(os.path.join(d, "*.DBG"))
    if not dbg:
        return "–"
    code = os.path.join(d, "exit_code")
    stamp = os.path.getmtime(code) if os.path.exists(code) else None
    hit = cache.get("nf:" + name)
    if stamp is not None and hit and hit.get("stamp") == stamp:
        return hit["n"]
    n = sum(1 for line in open(dbg[0], errors="replace")
            if "Caught Exception" in line and "Solver convergence failure" in line)
    if stamp is not None:
        cache["nf:" + name] = {"stamp": stamp, "n": n}
    return n


def job_of(name):
    """The jobs.txt line of a run folder."""
    m = re.fullmatch(r"(.+)_flow_default", name)
    if m:
        return f"{m.group(1)} default 0"
    m = re.fullmatch(r"(.+)_flow_default_r(\d)", name)
    if m:
        return f"{m.group(1)} default {m.group(2)}"
    m = re.fullmatch(r"(.+?)_(abort_sw|abort10|abort9|abort|pair_sw_la|pair_sw|pair_lalog|pair_la|pair|amg|ilu0|dilu|reuse3|keepoff|keep_step_r3|keep_step5|keep_its5|keep_step|keep_its|nd_[a-z0-9]+|rdoff|rd_same|rd_cut|laoff|lalog|la|linlog|log|extrap[a-z0-9_]*|cpr[a-z]+|nldd[a-z0-9]*|ref[0-9]+)_s(\d)(_unseen)?", name)
    return f"{m.group(1)} {m.group(2)} {m.group(3)}" + (" unseen" if m.group(4) else "") if m else name


def next_jobs():
    done = set(x.strip() for x in open(os.path.join(W, "jobs_done.txt")) if x.strip())
    jobs = []
    for line in open(os.path.join(W, "jobs.txt")):
        job = line.split("#")[0].strip()
        if job and job not in done:
            jobs.append(job)
    return jobs


def main():
    cache = load_cache()
    now = datetime.datetime.now()
    out = [f"# Wall-time tally, updated {now:%Y-%m-%d %H:%M:%S}", ""]

    starting = len(sys.argv) > 1 and sys.argv[1] == "starting"
    live = sorted(n for n in os.listdir(R) if "_STOPPED" not in n and "_FAILED" not in n and "_SLOWMEM" not in n
                  and n not in SET_ASIDE and os.path.exists(os.path.join(R, n, ".running")))
    alive = starting or int(subprocess.run("ps -eo comm= | grep -c '^flow'", shell=True,
                                           capture_output=True, text=True).stdout.strip() or 0) > 0
    jobs = next_jobs()
    for n in live:
        job = job_of(n)
        jobs = [j for j in jobs if j != job]
        info = open(os.path.join(R, n, "run_info.txt")).read()
        m = re.search(r"start \S+ (\d\d:\d\d)", info)
        base = default_of(cache, job.split()[0])
        guess = (f"; Flow's default on this deck took {base['wall'] / 60:.0f} min"
                 if ok(base) and job.split()[1] != "default" else "")
        if alive:
            out.append(f"**Running:** `{job}`, started {m.group(1) if m else '?'}; "
                       f"{reached(n) or 'no report step yet'} at {now:%H:%M}{guess}.")
        else:
            out.append(f"**Problem:** `{job}` is marked as running but no Flow process is alive: "
                       "the queue has probably died.")
    if not live:
        out.append("**Running:** nothing at the moment of this update"
                   + ("." if os.path.exists(os.path.join(W, "STOP")) else
                      " (the next run starts now)." if jobs else "; the queue is empty."))
    if jobs:
        held = os.path.exists(os.path.join(W, "STOP"))
        out.append(("**On hold** (file `STOP`; the user said \"stop SPE11C\" on 2026-12-04 05:45): " if held else "**Next:** ")
                   + ", ".join(f"`{j}`" for j in jobs[:6])
                   + (f", and {len(jobs) - 6} more." if len(jobs) > 6 else "."))
    out += ["",
            "**Memory fix, 2026-12-03 20:40:** before it, the machine's memory was full of file cache and half "
            "of each Flow rank's memory sat next to another CPU; big decks ran slower and slower through the day "
            "(Sleipner's default: 735.0 s at 12:46, 612.5 s after the fix, same iterations). Every run now starts "
            "with free memory on all four memory banks. Where a deck has a default run from after the fix, the "
            "changes below are against it. Iteration counts are not affected. "
            f"{PRE} = model run from before the fix (3 Dec 04:58-12:36; all SPE11A rows, SPE11B's abort-alone rows, the "
            "SPE11B r2 / r3 and Statoil pair rows). Identical work ran slower then from about 10:00: SPE11A's default "
            "189.0 s at 10:13 (185.8 s after), SPE11A pair seed 0 126.7 s at 10:22 (121.0 and 119.8 s after), "
            "SPE11B's default 197.1 s at 11:22 (185.1 s after); the default runs before 06:00 (SPE11B r2, r3, "
            "Statoil) and at 09:58 (Norne MSW) match their later repeats within 1.2 %. Where a seed was repeated "
            "after the fix, the repeat is used.", "",
            "The file is rewritten when a run starts and when it ends. Wall = setup + simulation. "
            "Changes are against Flow's default of the same deck in this campaign.",
            "\"AMG + abort\" = neural AMG model (acts after the run's first linear-solver failure) "
            "+ neural abort model. \"Waits\" = the abort model also waits for that failure; "
            "\"from start\" = it may give up from the first step.", ""]

    # ---- overview
    out += ["## Overview: mean wall over the finished seeds", "",
            "| Deck | Models | Flow's default | AMG + abort, waits | AMG + abort, from start |",
            "|---|---|---|---|---|"]
    for deck, _, seen, unseen in DECKS:
        base = default_of(cache, deck)
        if not ok(base):
            continue
        for flag, models in ((False, seen), (True, unseen)):
            if models is None:
                continue
            cells, walls = [], []
            for arm in ("pair_sw", "pair"):
                runs = [r for r in seeds_of(cache, deck, arm, flag) if isinstance(r, dict)]
                if runs:
                    w = mean(r["wall"] for r in runs)
                    walls.append(w)
                    cells.append(f"{sec(w)}, {chg(w, base['wall'])}" + ("" if len(runs) == 3 else f" ({len(runs)} seed{'s' if len(runs) > 1 else ''})")
                                 + (f" {PRE}" if any(r.get("pre") for r in runs) else ""))
                else:
                    walls.append(None)
                    cells.append("no run yet")
            best = min([base["wall"]] + [w for w in walls if w is not None])
            show = [f"**{c}**" if w == best else c for c, w in zip(cells, walls)]
            d = sec(base["wall"]) + (f" ({len(base['walls'])} runs)" if len(base["walls"]) > 1 else "")
            out.append(f"| {NAMES[deck]} | {models} | {'**' + d + '**' if base['wall'] == best else d} | {show[0]} | {show[1]} |")
    out.append("")

    # ---- neural linear-solve abort (2026-12-04/05)
    rows = []
    for deck, _, seen, unseen in DECKS:
        base = default_of(cache, deck)
        if not ok(base):
            continue
        for flag, models in ((False, seen), (True, unseen)):
            if models is None:
                continue
            la = [r for r in seeds_of(cache, deck, "la", flag) if isinstance(r, dict)]
            if not la:
                continue
            w = mean(r["wall"] for r in la)
            lo, hi = min(r["wall"] for r in la), max(r["wall"] for r in la)
            lin = mean(r["linear"] for r in la)
            pair = [r for r in seeds_of(cache, deck, "pair", flag) if isinstance(r, dict)]
            cell_pair = "–"
            if pair:
                pw = mean(r["wall"] for r in pair)
                cell_pair = f"{sec(pw)}, {chg(pw, base['wall'])}" + (f" {PRE}" if any(r.get("pre") for r in pair) else "")
            pla = seeds_of(cache, deck, "pair_la", flag)[0]
            cell_pla = cell_vs = "–"
            if isinstance(pla, dict):
                # the clean runs of the pair's seed 0, which all repeat the same path: its own run or its clean
                # repeat, and the pair with the residual log of the new binary
                u = "_unseen" if flag else ""
                same = [n for n in (f"{deck}_pair_s0{u}", f"{deck}_pair_s0{u}_rerun_clean", f"{deck}_pair_lalog_s0{u}")
                        if ok(read(cache, n)) and clean(n)]
                cell_pla = f"{sec(pla['wall'])}, {chg(pla['wall'], base['wall'])}"
                if same:
                    sw = mean(read(cache, n)["wall"] for n in same)
                    cell_vs = f"{chg(pla['wall'], sw)} (pair {sec(sw)}, {len(same)} run{'s' if len(same) > 1 else ''})"
                elif ok(read(cache, f"{deck}_pair_s0{u}")):   # only the pair's own run, from before the memory fix
                    sw = read(cache, f"{deck}_pair_s0{u}")["wall"]
                    cell_vs = f"{chg(pla['wall'], sw)} (pair {sec(sw)} {PRE})"
            n = len(la)
            rows.append(f"| {NAMES[deck]} | {models} | {sec(base['wall'])} | **{sec(w)}, {chg(w, base['wall'])}** "
                        + (f"({lo:.1f}-{hi:.1f}{'' if n == 3 else f'; {n} seeds'}) " if n > 1 else "(1 seed) ")
                        + f"| {chg(lin, base['linear'])} | {cell_pair} | {cell_pla} | {cell_vs} |")
    if rows:
        out += ["## Neural linear-solve abort (2026-12-04/05; uncommitted binary)", "",
                "A small neural network (13 inputs from the residual history of the solve in progress, one hidden layer "
                "of 16) ends a linear solve it expects to fail before the 20-iteration cap; Flow then cuts the time step "
                "as it does at the cap. Cap, tolerances and step control unchanged; threshold 0.9. Binary "
                "`flow_linabort_20261204` (switches `OPM_CPR_LINABORT_*`); with them unset or log only it repeats Flow's "
                "default and the pair exactly (checks table below). Main models = trained on the residual logs of "
                "SPE11A, SPE11B (default and pair runs), SPE10 MOD02, Norne MSW and Smeaheia; hold-out = the same "
                "without SPE11A or without SPE11B. All its runs are from after the memory fix. The ended solves "
                "themselves save 1-3 % of the wall; the rest of each change comes from a different time-step path "
                "(consistent on SPE11A, about ±5 % either way on the SPE11B decks). `linabort_20261204/SUMMARY.md` "
                "also counts the log-only run of the new binary as a default run (SPE11A 187.0 s, SPE11B 184.4 s), so "
                "its SPE11A changes read 0.6 points larger and its SPE11B changes 0.3-0.4 points smaller than here.", "",
                "| Deck | Models | Flow's default | Linear-solve abort alone (seed range) | Linear its | AMG + abort, from start "
                "| AMG + abort + linear-solve abort, seed 0 | Against the pair's seed 0 |",
                "|---|---|---|---|---|---|---|---|"] + rows + [""]

    # ---- static preconditioner test
    rows = []
    for deck, _, _, _ in DECKS:
        base = default_of(cache, deck)
        for arm, text in (("ilu0", "plain ILU0, no CPR"), ("dilu", "plain DILU, no CPR"),
                          ("reuse3", "CPR, AMG hierarchy never rebuilt"),
                          ("keepoff", "new binary, switch off (must equal the default)"),
                          ("keep_step", "preconditioner kept inside a time step"),
                          ("keep_its", "preconditioner kept until a solve needs more than 2 iterations"),
                          ("keep_step5", "kept inside a time step, limits 5 iterations / 100 solves"),
                          ("keep_its5", "kept until a solve needs more than 5 iterations (at most 100 solves)"),
                          ("keep_step_r3", "kept inside a time step + AMG hierarchy never rebuilt"),
                          ("cprjson", "Flow's default solver read from a JSON file (must equal the default)"),
                          ("cprdilu", "CPR with DILU instead of ILU0 as the fine-level smoother"),
                          ("cprquasi", "CPR with quasi-IMPES instead of true-IMPES pressure weights")):
            name = f"{deck}_{arm}_s0"
            r = read(cache, name)
            if r is None:
                continue
            if ok(r) and ok(base):
                rows.append(f"| {NAMES[deck]} | {text} | {sec(r['wall'])}, {chg(r['wall'], base['wall'])} | "
                            f"{r['newton']}, {chg(r['newton'], base['newton'])} | {r['linear']} | {lin_setup(name)} | finished |")
            else:
                state = "running" if r["exit"] == "running" else f"did not finish (exit {r['exit']}; {reached(name)})"
                rows.append(f"| {NAMES[deck]} | {text} | – | – | – | – | {state} |")
        if any(f"| {NAMES[deck]} |" in x for x in rows) and ok(base):
            rows.append(f"| {NAMES[deck]} | Flow's default (CPR) | {sec(base['wall'])} | {base['newton']} | {base['linear']} | {lin_setup(deck + '_flow_default')} | finished |")
    if rows:
        out += ["## Tests with Flow's own settings (no neural model)", "",
                "Flow's default with `--linear-solver=ilu0` or `dilu` (capped at about twice the deck's default "
                "wall; exit 124 = hit that cap, exit 1 = stopped by hand), or with `--cpr-reuse-setup=3`. "
                "The \"kept\" rows use a new, uncommitted switch (`OPM_CPR_KEEP_PRECOND`): a solve may use "
                "the preconditioner of an earlier solve instead of updating it; tolerances are unchanged. "
                "Setup = time Flow spent setting up the linear solver's preconditioner.", "",
                "| Deck | Run | Wall | Newton | Linear | Setup | State |", "|---|---|---|---|---|---|---|"] + rows + [""]

    # ---- fixed-setting sweeps: Newton damping, and Flow's local nonlinear solves (2026-12-04)
    for arms, heading, intro in (
            (ND, "## Newton damping sweep (fixed settings, no neural model)",
             "Flow's default with one Newton damping setting changed. Newton and failure counts are exact; "
             "wall differs by up to about 10 % between identical runs, so one run per setting. "
             "Capped at about twice the deck's default wall."),
            (NL, "## Local nonlinear solves (Flow's NLDD, fixed rule, no neural model)",
             "Flow's default with `--nonlinear-solver=nldd`: after the first N Newton iterations of a step, the "
             "subdomains (about 1000 cells each) that are not converged are solved locally before each further "
             "global iteration. Newton = global iterations only; the local solves cost extra time. One run per "
             "setting. Results differ from Flow's default about as much as with the saturation limit 0.1 "
             "(Sleipner: plume size up to 6.6 % in the first ten restart steps, 0.07 % median; the neural "
             "pair: 0.4 % and 0.01 %)."),
            (EX, "## Start-guess extrapolation (fixed rule, no neural model)",
             "2026-12-04 early morning, uncommitted binaries `flow_extrap_20261204` / `flow_extrap2_20261204`: the "
             "first Newton iteration of each time step starts from a state extrapolated from the last accepted steps "
             "instead of the last accepted state. One run per setting.")):
        rows = []
        for deck, _, _, _ in DECKS:
            base = default_of(cache, deck)
            found = []
            for arm, text in arms:
                name = f"{deck}_{arm}_s1" if os.path.isdir(os.path.join(R, f"{deck}_{arm}_s1")) else f"{deck}_{arm}_s0"
                found.append((arm, text, read(cache, name), name))
            found = [x for x in found if x[2] is not None]
            if not found or base is None:
                continue
            rows.append(f"| {NAMES[deck]} | Flow's default | {sec(base['wall'])} | {base['newton']} | "
                        f"{newton_fails(cache, deck + '_flow_default')} / {base['linfail']} | finished |")
            for arm, text, r, name in found:
                if ok(r):
                    over = " (overlap)" if (r.get("procs") or 0) > 32 else ""
                    if base.get("clean") and not clean(name):
                        over += " (before the memory fix: wall not comparable)"
                    rows.append(f"| {NAMES[deck]} | {text} | {sec(r['wall'])}, {chg(r['wall'], base['wall'])}{over} | "
                                f"{r['newton']}, {chg(r['newton'], base['newton'])} | {newton_fails(cache, name)} / {r['linfail']} | finished |")
                else:
                    state = "running" if r["exit"] == "running" else f"did not finish (exit {r['exit']}; {reached(name)})"
                    rows.append(f"| {NAMES[deck]} | {text} | – | – | {newton_fails(cache, name)} / {r['linfail']} so far | {state} |")
        if rows:
            out += [heading, "", intro, "",
                    "| Deck | Setting | Wall | Newton | Failed attempts: Newton / linear | State |",
                    "|---|---|---|---|---|---|"] + rows + [""]

    # ---- checks: runs that must repeat the work of Flow's default or of the pair's seed 0 exactly
    checks = [("log", "Flow's default + feature log (abort-model training data)"),
              ("linlog", "Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration)"),
              ("laoff", "linear-abort binary, switches unset"),
              ("lalog", "linear-abort binary, residual log only"),
              ("pair_s0_rerun_clean", "AMG + abort, from start, seed 0, repeated after the memory fix"),
              ("pair_lalog", "AMG + abort, from start, seed 0, linear-abort binary + residual log")]
    rows = []
    for deck in [d for d, _, _, _ in DECKS] + ["spe10mod02"]:
        base = default_of(cache, deck)
        for arm, text in checks:
            name = f"{deck}_{arm}" if arm.endswith("rerun_clean") else f"{deck}_{arm}_s0"
            r = read(cache, name)
            if r is None:
                continue
            label = NAMES.get(deck, "SPE10 MOD02")
            if not ok(r):
                rows.append(f"| {label} | {text} | – | – | – | – | did not finish (exit {r['exit']}) |")
                continue
            ref = read(cache, f"{deck}_pair_s0") if arm.startswith("pair") else base
            if ok(ref):
                same = "yes" if (r["newton"], r["linear"]) == (ref["newton"], ref["linear"]) else f"**no** ({ref['newton']} / {ref['linear']})"
                wall = f"{sec(r['wall'])}, {chg(r['wall'], ref['wall'])}"
                if arm.startswith("pair") and not clean(f"{deck}_pair_s0"):
                    wall += f" (seed 0 itself: {sec(ref['wall'])} {PRE})"
            else:
                same, wall = "no default run of this deck in the campaign", sec(r["wall"])
            rows.append(f"| {label} | {text} | {wall} | {r['newton']} | {r['linear']} | {r['linfail']} | {same} |")
    if rows:
        out += ["## Checks: runs that must repeat the work of Flow's default or of the pair exactly", "",
                "Same Newton and linear iteration counts as the reference = the same work; their walls show the noise "
                "of identical work and the cost of the logging. Wall change against Flow's default (the mean above) or "
                "against the pair's seed 0 run.", "",
                "| Deck | Run | Wall | Newton | Linear | Linear failures | Same counts as the reference |",
                "|---|---|---|---|---|---|---|"] + rows + [""]

    # ---- per deck, per seed
    out += ["## Per deck: wall of every seed", ""]
    for deck, title, seen, unseen in DECKS:
        base = default_of(cache, deck)
        if not ok(base):
            continue
        rows = []
        combos = []
        for flag, models in ((False, seen), (True, unseen)):
            if models is not None:
                combos += [(arm, text, flag, models) for arm, text in ARMS + LA_ARMS + AMG_ARMS]
        combos += [(arm, text, False, EXTRA_LABEL.get((deck, arm), label)) for arm, text, label in EXTRA]
        any_pre = False
        for arm, text, flag, models in combos:
            seeds = seeds_of(cache, deck, arm, flag)
            done = [r for r in seeds if isinstance(r, dict)]
            if all(s is None for s in seeds):
                continue
            any_pre = any_pre or any(r.get("pre") for r in done)
            cells = [sec(s["wall"])[:-2] + (PRE if s.get("pre") else "") if isinstance(s, dict) else ("–" if s is None else s)
                     for s in seeds]
            if done:
                w, n = mean(r["wall"] for r in done), mean(r["newton"] for r in done)
                rows.append((w, f"| {text} | {models} | {' | '.join(cells)} | {sec(w)}, {chg(w, base['wall'])} | {chg(n, base['newton'])} |"))
            else:
                rows.append((float("inf"), f"| {text} | {models} | {' | '.join(cells)} | – | – |"))
        if not rows:
            continue
        dw = [f"{w:.1f}" for w in base["walls"][:3]] + ["–"] * (3 - len(base["walls"][:3]))
        rows.append((base["wall"], f"| Flow's default (its runs) | – | {' | '.join(dw)} | {sec(base['wall'])} | {base['newton']} |"))
        rows.sort(key=lambda x: x[0])
        out += [f"### {title}", "",
                f"Flow's default: {sec(base['wall'])}"
                + (f" (mean of {len(base['walls'])} runs, {min(base['walls']):.1f} to {max(base['walls']):.1f} s"
                   f"{'' if base['same'] else ', iteration counts differ'})" if len(base["walls"]) > 1 else " (one run)")
                + f", Newton {base['newton']}, {base['linfail']} linear-solver failure"
                f"{'' if base['linfail'] == 1 else 's'}. Rows ranked by mean wall"
                + (f"; {PRE} = run before the memory fix." if any_pre else "."), "",
                "| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |", "|---|---|---|---|---|---|---|"]
        out += [x[1] for x in rows] + [""]

    # ---- runs set aside
    aside = sorted(n for n in os.listdir(R) if "_STOPPED" in n or "_FAILED" in n or "_SLOWMEM" in n)
    if aside or SET_ASIDE:
        out += ["## Runs set aside (not in the tables)", ""]
        for n in aside:
            info = os.path.join(R, n, "run_info.txt")
            last = open(info).read().strip().splitlines()[-1] if os.path.exists(info) else ""
            out.append(f"- `{n}`" + (f": {last}" if last and not last.startswith(("flow:", "end ", "deck:", "load")) else ""))
        out += [f"- `{n}`: {why}" for n, why in SET_ASIDE.items()]
        out.append("")

    tmp = os.path.join(W, "TALLY.md.new")
    open(tmp, "w").write("\n".join(out))
    os.replace(tmp, os.path.join(W, "TALLY.md"))
    json.dump(cache, open(CACHE + ".new", "w"))
    os.replace(CACHE + ".new", CACHE)


if __name__ == "__main__":
    main()
