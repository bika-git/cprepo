#!/usr/bin/env python3
"""Train and export the neural abort inside the linear solve (NeuralLinearAbortPolicy).

  train_linabort.py --out models/<tag> [--seeds 3] [--layout i,i,...] [--exclude deck,deck]
                    name=<run dir> ...

Each run folder holds per-iteration residuals of every linear solve (arm linlog: flow.log with
--linear-solver-verbosity=2; arms lalog / pair_lalog: linabort.log of the new binary) and the DBG file.
Writes <out>_s<seed>.model (+ .meta), checks the exported network against the trained one, and replays the
policy on every run given (also the excluded ones, marked unseen).

Use in Flow (binary flow_linabort_20261204):
  OPM_CPR_LINABORT_MODEL=<out>_s0.model OPM_CPR_LINABORT_THRESHOLD=0.99 flow ...
"""
import argparse, os
import numpy as np
import linabort_lib as L

ap = argparse.ArgumentParser()
ap.add_argument("runs", nargs="+")
ap.add_argument("--out", required=True)
ap.add_argument("--seeds", type=int, default=3)
ap.add_argument("--min-check", type=int, default=2)
ap.add_argument("--early-ok", action="store_true")
ap.add_argument("--layout", default="")
ap.add_argument("--exclude", default="")
ap.add_argument("--neg-weight", type=float, default=3.0)
ap.add_argument("--epochs", type=int, default=80)
ap.add_argument("--hidden", type=int, default=16)
ap.add_argument("--thresholds", default="0.9,0.99,0.999")
args = ap.parse_args()
L.EARLY_OK = args.early_ok
layout = [int(x) for x in args.layout.split(",")] if args.layout else list(range(L.NFEAT))
excl = set(x for x in args.exclude.split(",") if x)
thrs = [float(x) for x in args.thresholds.split(",")]

data = {}
for a in args.runs:
    name, d = a.split("=", 1)
    data.setdefault(name, []).extend(L.load_run(d))
S = {k: L.samples(v, args.min_check) for k, v in data.items()}
train = [k for k in data if k not in excl]
X = np.concatenate([S[k][0] for k in train]); y = np.concatenate([S[k][1] for k in train]); w = np.concatenate([S[k][2] for k in train])
print(f"training decks: {' '.join(train)}" + (f"; left out: {' '.join(sorted(excl))}" if excl else ""))
print(f"decision samples {int((w > 0).sum())} (failing solves: {int(y[w > 0].sum())}), inputs {layout}")
os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
models = []
for s in range(args.seeds):
    m = L.fit(X, y, w, layout=layout, hidden=args.hidden, seed=s, neg_weight=args.neg_weight, epochs=args.epochs)
    path = f"{args.out}_s{s}.model"
    L.export(m, path)
    k = min(2000, len(X))
    diff = float(np.abs(L.folded_logit(m, X[:k]) - m.logit(X[:k])).max())
    print(f"  {path}: export check, largest logit difference on {k} samples {diff:.2e}")
    models.append(m)

print(f"\nreplay ({args.seeds} seeds, sums): caught / failing solves, checks saved in failing solves, harmful = ends an accepted solve of an attempt that converged")
for k, v in data.items():
    tag = "unseen" if k in excl else "seen"
    for t in thrs:
        agg = dict(caught=0, failed=0, saved=0, total=0, harmful=0, early=0, all_checks=0)
        for m in models:
            res = L.replay(v, lambda Xq, m=m, t=t: m.prob(Xq) > t, args.min_check)
            for kk in agg: agg[kk] += res[kk]
        sv = 100 * agg["saved"] / agg["total"] if agg["total"] else 0.0
        print(f"  {k:14s} {tag:6s} threshold {t:<6}: caught {agg['caught']:4d}/{agg['failed']:<4d} saved {sv:5.1f} % "
              f"({100*agg['saved']/max(agg['all_checks'],1):4.1f} % of all Krylov work)  harmful {agg['harmful']:3d}  early {agg['early']:3d}")
