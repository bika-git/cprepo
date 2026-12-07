#!/usr/bin/env python3
"""Linear-solve abort runs against their reference runs (existing outputs only).

  compare_la.py [runs folder]

For each run with a linear-abort model (arms la, pair_la, ..._unseen) and its reference (Flow's default for la,
the same pair run for pair_la): wall (setup + simulation), Krylov time (linear solve minus setup), exact counts,
solves the model ended, and whether the time-step path is the reference's (same attempts, same sizes, same ends).
Wall noise: all reference runs with the same path are listed, so the spread of identical work is visible.
"""
import glob, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "failure_anatomy_20261204"))
from retry_state import parse        # noqa: E402

RUNS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "runs")


def prt(d):
    f = sorted(glob.glob(os.path.join(d, "*.PRT")))
    if not f:
        return None
    t = open(f[0], errors="replace").read()
    if "End of simulation" not in t:
        return None
    def g(pat):
        m = re.findall(pat, t)
        return float(m[-1]) if m else float("nan")
    return dict(setup=g(r"Setup time:\s+([0-9.]+)"), sim=g(r"Simulation time:\s+([0-9.]+)"),
                lin=g(r"Linear solve time:\s+([0-9.]+)"), lsetup=g(r"Linear setup:\s+([0-9.]+)"),
                newton=g(r"Overall Newton Iterations:\s+([0-9]+)"), krylov=g(r"Overall Linear Iterations:\s+([0-9]+)"),
                steps=g(r"Number of timesteps:\s+([0-9]+)"))


def path(d):
    f = sorted(glob.glob(os.path.join(d, "*.DBG")))
    return [(round(a["day"], 6), round(a["dt"], 6), a["end"], len(a["rows"])) for a in parse(f[0])] if f else []


def stops(d):
    f = sorted(glob.glob(os.path.join(d, "*.DBG")))
    if not f:
        return 0
    return sum(1 for line in open(f[0], errors="replace") if "NeuralLinearAbortPolicy: linear solve ended" in line)


def fails(p):
    return sum(1 for a in p if a[2] == "linfail"), sum(1 for a in p if a[2] == "newtonfail"), sum(1 for a in p if a[2] == "abort")


def first_diff(p, q):
    for i, (a, b) in enumerate(zip(p, q)):
        if a != b:
            return i, a, b
    if len(p) != len(q):
        return min(len(p), len(q)), None, None
    return None


def main():
    CASES = []   # (label, run, [reference runs])
    for deck in ("spe11b", "spe11a", "spe11b_r2", "spe11b_r3", "spe11c"):
        defaults = [f"{deck}_flow_default_r1", f"{deck}_flow_default_r2", f"{deck}_lalog_s0"]
        for seed in (0, 1, 2):
            for un in ("", "_unseen"):
                CASES.append((f"{deck} la{un}", f"{deck}_la_s{seed}{un}", defaults))
                CASES.append((f"{deck} pair_la{un}", f"{deck}_pair_la_s{seed}{un}",
                              [f"{deck}_pair_s{seed}{un}", f"{deck}_pair_s{seed}{un}_rerun_clean", f"{deck}_pair_lalog_s{seed}{un}"]))

    print(f"{'run':30s} {'wall s':>7s} {'Krylov s':>8s} {'Newton':>7s} {'linear':>7s} {'steps':>6s} {'fail lin/Nwt/abort':>18s} {'ended':>6s}  path")
    for label, run, refs in CASES:
        d = os.path.join(RUNS, run)
        r = prt(d)
        if r is None:
            continue
        p = path(d)
        refs_ok = [(x, prt(os.path.join(RUNS, x))) for x in refs]
        refs_ok = [(x, q) for x, q in refs_ok if q is not None]
        if not refs_ok:
            print(f"{run:30s} no reference run"); continue
        ref_path = path(os.path.join(RUNS, refs_ok[0][0]))
        for x, q in refs_ok:
            same = "same path as " + refs_ok[0][0] if path(os.path.join(RUNS, x)) == ref_path else "DIFFERENT path"
            lf, nf, ab = fails(path(os.path.join(RUNS, x)))
            print(f"  ref {x:26s} {q['setup']+q['sim']:7.1f} {q['lin']-q['lsetup']:8.1f} {q['newton']:7.0f} {q['krylov']:7.0f} {q['steps']:6.0f} {lf:6d}/{nf:3d}/{ab:4d}  {'':6s}  {same}")
        lf, nf, ab = fails(p)
        fd = first_diff(p, ref_path)
        if fd is None:
            ps = "same path as the reference"
        else:
            i, a, b = fd
            ps = f"path differs from attempt {i} of {len(ref_path)}" + (f" (day {a[0]:.1f}: {a[2]} after {a[3]} rows; reference {b[2]} after {b[3]})" if a and b else "")
        q = refs_ok[0][1]
        walls = [qq["setup"] + qq["sim"] for _, qq in refs_ok]
        mean = sum(walls) / len(walls)
        w = r["setup"] + r["sim"]
        k = r["lin"] - r["lsetup"]; kq = sum(qq["lin"] - qq["lsetup"] for _, qq in refs_ok) / len(refs_ok)
        print(f"{run:30s} {w:7.1f} {k:8.1f} {r['newton']:7.0f} {r['krylov']:7.0f} {r['steps']:6.0f} {lf:6d}/{nf:3d}/{ab:4d} {stops(d):6d}  {ps}")
        print(f"{'':30s} wall {100*(w/mean-1):+5.1f} % against the mean of {len(walls)} reference runs ({min(walls):.1f}-{max(walls):.1f} s); "
              f"Krylov time {100*(k/kq-1):+5.1f} %; linear iterations {100*(r['krylov']/q['krylov']-1):+5.1f} %; Newton {100*(r['newton']/q['newton']-1):+5.1f} %\n")


if __name__ == "__main__":
    main()
