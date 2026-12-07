#!/usr/bin/env python3
"""Per deck and arm, mean over the finished seeds of the linear-solve abort runs, against Flow's default and,
for the pair + linear abort, against the pair of the same seeds.  Wall = setup + simulation (campaign
convention).  Existing outputs only.

  summarize_la.py [runs folder]
"""
import os, sys
from compare_la import prt, path, stops, fails, RUNS

def mean(xs):
    return sum(xs) / len(xs) if xs else float("nan")

def runs_of(names):
    out = []
    for n in names:
        r = prt(os.path.join(RUNS, n))
        if r is not None:
            r["name"] = n; r["stops"] = stops(os.path.join(RUNS, n)); out.append(r)
    return out

print("| Deck | Models | Arm | Seeds | Wall (mean) | vs Flow's default | vs pair, same seeds | Newton | Linear its | Krylov time | Solves ended |")
print("|---|---|---|---|---|---|---|---|---|---|---|")
for deck in ("spe11a", "spe11b", "spe11b_r2", "spe11b_r3", "spe11c"):
    d = runs_of([f"{deck}_flow_default_r1", f"{deck}_flow_default_r2", f"{deck}_lalog_s0"])
    if not d:
        continue
    dw = mean([r["setup"] + r["sim"] for r in d]); dk = mean([r["lin"] - r["lsetup"] for r in d])
    print(f"| {deck} | – | Flow's default | {len(d)} runs | {dw:.1f} s ({min(r['setup']+r['sim'] for r in d):.1f}-{max(r['setup']+r['sim'] for r in d):.1f}) | – | – | {d[0]['newton']:.0f} | {d[0]['krylov']:.0f} | {dk:.1f} s | – |")
    for un, tag in (("", "seen"), ("_unseen", "UNSEEN")):
        for arm, label in (("pair", "neural AMG + abort (pair)"), ("la", "neural linear-solve abort"), ("pair_la", "pair + linear-solve abort")):
            rs = runs_of([f"{deck}_{arm}_s{s}{un}" for s in (0, 1, 2)])
            if arm == "pair":
                # the pair's own runs: only the seeds that also have a pair_la run, plus every pair seed
                rs = runs_of([f"{deck}_pair_s{s}{un}" for s in (0, 1, 2)])
            if not rs:
                continue
            w = mean([r["setup"] + r["sim"] for r in rs]); k = mean([r["lin"] - r["lsetup"] for r in rs])
            vs_pair = "–"
            if arm == "pair_la":
                seeds = [r["name"].split("_s")[-1].replace("_unseen", "") for r in rs]
                # every run of the pair with the same seed (all repeat its path exactly): pair, its clean
                # rerun, and the pair with the linear-abort log (new binary, no model)
                per_seed = []
                for sd in seeds:
                    ps = runs_of([f"{deck}_pair_s{sd}{un}", f"{deck}_pair_s{sd}{un}_rerun_clean", f"{deck}_pair_lalog_s{sd}{un}"])
                    if ps:
                        per_seed.append(mean([r["setup"] + r["sim"] for r in ps]))
                if len(per_seed) == len(rs):
                    pw = mean(per_seed)
                    vs_pair = f"{100*(w/pw-1):+.1f} % ({pw:.1f} s)"
            print(f"| {deck} | {tag} | {label} | {len(rs)} | {w:.1f} s ({min(r['setup']+r['sim'] for r in rs):.1f}-{max(r['setup']+r['sim'] for r in rs):.1f}) "
                  f"| {100*(w/dw-1):+.1f} % | {vs_pair} | {mean([r['newton'] for r in rs]):.0f} | {mean([r['krylov'] for r in rs]):.0f} | {k:.1f} s ({100*(k/dk-1):+.1f} %) "
                  f"| {mean([r['stops'] for r in rs]):.0f} |")
