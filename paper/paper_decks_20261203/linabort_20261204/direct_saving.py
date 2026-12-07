#!/usr/bin/env python3
"""Direct saving of the linear-solve abort in each run: Krylov iterations not done in the solves it ended
((40 - stopping check) / 2 each), priced with the run's own cost per Krylov iteration (PRT: linear solve time minus
setup, over linear iterations).  The rest of the wall difference to Flow's default comes from the different path.
  direct_saving.py [runs folder]"""
import glob, os, re, sys
import linabort_lib as L
RUNS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "runs")
def prt(d):
    t = open(sorted(glob.glob(os.path.join(d, "*.PRT")))[0], errors="replace").read()
    g = lambda pat: float(re.findall(pat, t)[-1])
    return dict(wall=g(r"Setup time:\s+([0-9.]+)") + g(r"Simulation time:\s+([0-9.]+)"),
                per_it=(g(r"Linear solve time:\s+([0-9.]+)") - g(r"Linear setup:\s+([0-9.]+)")) / g(r"Overall Linear Iterations:\s+([0-9]+)"),
                fails=None)
ref = {"spe11a": 187.0, "spe11b": 184.4, "spe11b_r2": 448.1, "spe11b_r3": 391.0}
print(f"{'run':28s} {'ended':>6s} {'its saved':>9s} {'direct s':>8s} {'direct %':>8s} {'wall change':>11s} {'path part':>9s}")
for d in sorted(glob.glob(os.path.join(RUNS, "*_la_s*"))):
    name = os.path.basename(d)
    if not os.path.exists(os.path.join(d, "linabort.log")) or not os.path.exists(os.path.join(d, "exit_code")):
        continue
    deck = name.split("_la_s")[0].replace("_pair", "")
    if name.startswith(deck + "_pair"):
        continue
    p = prt(d)
    n = 0; saved = 0.0
    for line in open(os.path.join(d, "linabort.log")):
        if line.startswith("#") or "|" not in line: continue
        h, t = line.split("|", 1)
        if h.split()[6] == "1":
            n += 1; saved += (L.MAX_CHECKS - (len(t.split()) - 1)) / 2
    sec = saved * p["per_it"]; base = ref.get(deck)
    if base is None: continue
    ch = p["wall"] - base
    print(f"{name:28s} {n:6d} {saved:9.0f} {sec:8.1f} {100*sec/base:7.1f}% {100*ch/base:+10.1f}% {100*(ch+sec)/base:+8.1f}%")
