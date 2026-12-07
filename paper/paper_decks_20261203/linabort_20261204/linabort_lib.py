#!/usr/bin/env python3
"""Neural abort inside the linear solve: data, inputs, training, export, and a replay of the policy on
logged solves.  Used by train_linabort.py and study_linabort.py.

Data: one record per linear solve with the residual norm at every convergence check of BiCGSTAB (index 0 =
start, 2k = after k iterations), read either from a run made with --linear-solver-verbosity=2 (arm linlog,
flow.log) or from the log of the new binary (OPM_CPR_LINABORT_LOG, file linabort.log in the run folder).
The attempt each solve belongs to and how that attempt ended come from the run's DBG file.

The inputs must stay the same as NeuralLinearAbortPolicy::features() in opm-simulators.
"""
import glob, math, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "failure_anatomy_20261204"))
from retry_state import parse, chains, FACT          # noqa: E402

MAXIT = 20
MAX_CHECKS = 2 * MAXIT
RELAXED = 0.01
LOG_RELAXED = math.log10(RELAXED)
NFEAT = 13
FEATURE_NAMES = ["check/40", "rho", "rho-1", "rho-2", "rho-3", "rho-4", "rho min", "rho max",
                 "needed slope", "slope 4", "mean slope", "newton/20", "newton trend"]


# ----------------------------------------------------------------------------- data
def _blocks_verbose(path):
    out = []; cur = None
    for line in open(path, errors="replace"):
        if line.startswith("=== Dune::BiCGSTABSolver"):
            cur = []; continue
        if cur is None:
            continue
        if line.startswith("=== rate="):
            out.append(cur); cur = None; continue
        p = line.split()
        if len(p) >= 2:
            try:
                cur.append(float(p[1]))
            except ValueError:
                pass
    if cur:
        out.append(cur)
    return [{"norms": b, "stopped": False} for b in out if b]


def _blocks_binary(path):
    out = []
    for line in open(path, errors="replace"):
        if line.startswith("#") or "|" not in line:
            continue
        head, tail = line.split("|", 1)
        h = head.split()
        norms = [float(x) for x in tail.split()]
        if not norms:
            continue
        out.append({"norms": norms, "stopped": h[6] == "1", "log_newton_iter": int(h[2]), "prob": float(h[8])})
    return out


def load_run(run_dir, verbose=True):
    """Records of all linear solves of a run, in order.  Keys: norms, failed (ended at the cap with a
    reduction of RELAXED or more, or was ended by the policy), stopped, newton_iter, attempt (index),
    attempt_end (ok / linfail / newtonfail / abort), retry (0 = first attempt of the step),
    contaminated (retry that started with stale dispersion velocities), attempt_r0, last_of_attempt."""
    own = os.path.join(run_dir, "linabort.log")
    bl = _blocks_binary(own) if os.path.exists(own) else _blocks_verbose(os.path.join(run_dir, "flow.log"))
    dbg = sorted(glob.glob(os.path.join(run_dir, "*.DBG")))[0]
    ctx = []
    for ia, (c, k, a) in enumerate((c, k, a) for c in chains(parse(dbg)) for k, a in enumerate(c)):
        first = c[0]; r0 = first["rows"][0][1]
        cont = False
        if k > 0:
            s = a["dt"] / first["dt"]; row = a["rows"][0][1]
            cont = any(n.startswith("CNV") and r0.get(n, 0) > 0 and row[n] / (r0[n] * s) > FACT for n in row)
        # every row of the convergence table is followed by a solve, except the last row of an
        # attempt that converged there and of one the Newton-level abort policy gave up on (it gives up
        # before the solve); at the Newton limit the failure comes after the last row's solve
        nsolve = len(a["rows"]) - (1 if a["end"] in ("ok", "abort") else 0)
        for i in range(nsolve):
            ctx.append({"newton_iter": i, "attempt": ia, "retry": k, "contaminated": cont, "dt": a["dt"],
                        "day": a["day"], "attempt_end": a["end"], "last_of_attempt": i == nsolve - 1})
    if len(ctx) != len(bl):
        # realign on the solves' own Newton index when the log has it
        if bl and "log_newton_iter" in bl[0]:
            ok = _align(bl, ctx)
        else:
            ok = False
        if verbose:
            print(f"  {os.path.basename(run_dir.rstrip('/'))}: {len(bl)} logged solves, DBG gives {len(ctx)}"
                  + ("; aligned on the Newton index" if ok else "; NOT aligned, context cut to the shorter"))
    out = []; r0 = None
    for b, c in zip(bl, ctx):
        rec = dict(b); rec.update(c)
        n = rec["norms"]
        red = n[-1] / n[0] if n[0] > 0 else 0.0
        at_cap = len(n) - 1 >= MAX_CHECKS
        rec["failed"] = bool(rec["stopped"] or (at_cap and red >= RELAXED))
        if rec["newton_iter"] == 0 or r0 is None:
            r0 = n[0]
        rec["attempt_r0"] = r0
        out.append(rec)
    return out


def _align(bl, ctx):
    """Drop DBG solves that the log does not have (or the reverse) by walking both with the Newton index."""
    i = j = 0; keep_b = []; keep_c = []
    while i < len(bl) and j < len(ctx):
        if bl[i]["log_newton_iter"] == ctx[j]["newton_iter"]:
            keep_b.append(bl[i]); keep_c.append(ctx[j]); i += 1; j += 1
        elif bl[i]["log_newton_iter"] == 0:        # the DBG attempt had more solves than the log
            j += 1
        else:
            i += 1
    bl[:] = keep_b; ctx[:] = keep_c
    return True


# ----------------------------------------------------------------------------- inputs
def rho_of(norms):
    r0 = norms[0]
    out = np.zeros(len(norms))
    for i in range(1, len(norms)):
        r = norms[i] / r0 if r0 > 0 else 0.0
        out[i] = -8.0 if not (r > 1e-8) else min(8.0, math.log10(r))
    return out


def features(norms, j, newton_iter, attempt_r0, rho=None):
    """Inputs after check j; the same numbers as NeuralLinearAbortPolicy::features()."""
    if rho is None:
        rho = rho_of(norms[:j + 1])
    g = lambda i: rho[i] if i > 0 else 0.0
    now = g(j); back = min(4, j)
    f = np.zeros(NFEAT, dtype=np.float32)
    f[0] = j / MAX_CHECKS
    f[1] = now; f[2] = g(j - 1); f[3] = g(j - 2); f[4] = g(j - 3); f[5] = g(j - 4)
    f[6] = min(0.0, rho[1:j + 1].min()); f[7] = max(0.0, rho[1:j + 1].max())
    f[8] = (LOG_RELAXED - now) / max(1, MAX_CHECKS - j)
    f[9] = (now - g(j - back)) / back
    f[10] = now / j
    f[11] = min(newton_iter, 20) / 20.0
    f[12] = float(np.clip(math.log10(norms[0] / attempt_r0), -8.0, 8.0)) if attempt_r0 > 0 and norms[0] > 0 else 0.0
    return f


def decision_checks(rec, min_check):
    """Checks at which the policy may act in this solve: from min_check, before the cap, residual at or
    above the relaxed tolerance (below it, a solve that ended now would be accepted)."""
    n = rec["norms"]; rho = rho_of(n)
    last = min(len(n) - 1, MAX_CHECKS - 1)
    # a solve that converged ends at its last check; no decision there (the residual is below the target)
    return [j for j in range(min_check, last + 1) if n[0] > 0 and n[j] >= RELAXED * n[0]], rho


EARLY_OK = False     # set by the scripts' --early-ok


def samples(solves, min_check=2):
    """One sample per decision check.  Label 1 = the solve fails.  Every accepted solve is a negative
    (strict: the policy may end only solves that fail themselves, which leaves the run's path unchanged).
    With EARLY_OK, accepted solves of attempts that fail later, or that the Newton-level abort gave up on,
    get weight 0 instead: ending those early brings the cut forward and is left to the model."""
    X = []; y = []; w = []; idx = []; chk = []
    for i, r in enumerate(solves):
        checks, rho = decision_checks(r, min_check)
        if r["stopped"]:
            continue                                  # no residuals after the stop: not usable
        for j in checks:
            X.append(features(r["norms"], j, r["newton_iter"], r["attempt_r0"], rho))
            y.append(1.0 if r["failed"] else 0.0)
            w.append(1.0 if (r["failed"] or r["attempt_end"] == "ok" or not EARLY_OK) else 0.0)
            idx.append(i); chk.append(j)
    return (np.array(X, dtype=np.float32).reshape(-1, NFEAT), np.array(y), np.array(w),
            np.array(idx, dtype=int), np.array(chk, dtype=int))


# ----------------------------------------------------------------------------- model
class Model:
    """One hidden layer with ReLU and a logit output, as the neural abort model (TinyMLP)."""
    def __init__(self, mu, sd, P, layout):
        self.mu, self.sd, self.P, self.layout = mu, sd, P, list(layout)

    def logit(self, X):
        Z = (X[:, self.layout] - self.mu) / self.sd
        h = np.maximum(Z @ self.P[0] + self.P[1], 0)
        return h @ self.P[2] + self.P[3][0]

    def prob(self, X):
        return 1.0 / (1.0 + np.exp(-self.logit(X)))


def fit(X, y, w, layout=None, hidden=16, epochs=80, lr=3e-3, batch=256, seed=0, neg_weight=1.0):
    layout = list(range(X.shape[1])) if layout is None else list(layout)
    keep = w > 0
    X, y, w = X[keep][:, layout], y[keep], w[keep].copy()
    w[y == 0] *= neg_weight
    rng = np.random.default_rng(seed)
    mu, sd = X.mean(0), X.std(0) + 1e-9
    Z = (X - mu) / sd
    d = Z.shape[1]
    P = [rng.standard_normal((d, hidden)) * math.sqrt(2 / d), np.zeros(hidden),
         rng.standard_normal(hidden) * math.sqrt(1 / hidden), np.zeros(1)]
    m = [np.zeros_like(p) for p in P]; v = [np.zeros_like(p) for p in P]; t = 0
    for _ in range(epochs):
        perm = rng.permutation(len(y))
        for s in range(0, len(y), batch):
            b = perm[s:s + batch]
            h = np.maximum(Z[b] @ P[0] + P[1], 0)
            p = 1 / (1 + np.exp(-(h @ P[2] + P[3][0])))
            g = w[b] * (p - y[b]) / w[b].sum()
            dh = np.outer(g, P[2]) * (h > 0)
            grads = [Z[b].T @ dh, dh.sum(0), h.T @ g, np.array([g.sum()])]
            t += 1
            for k in range(4):
                m[k] = 0.9 * m[k] + 0.1 * grads[k]
                v[k] = 0.999 * v[k] + 0.001 * grads[k] ** 2
                P[k] -= lr * (m[k] / (1 - 0.9 ** t)) / (np.sqrt(v[k] / (1 - 0.999 ** t)) + 1e-8)
    return Model(mu, sd, P, layout)


def export(model, path):
    """Fold the input scaling into the first layer and write the binary model read by Opm::ML::NNModel
    (same layout as export_binary_fallback in train_cpr_policy.py), and the .meta file with the layout."""
    W0 = (model.P[0] / model.sd[:, None]).T.astype(np.float32)            # (hidden, inputs)
    b0 = (model.P[1] - (model.mu / model.sd) @ model.P[0]).astype(np.float32)
    W1 = model.P[2][None, :].astype(np.float32); b1 = model.P[3].astype(np.float32)
    DENSE, RELU, LINEAR = 3, 2, 1
    with open(path, "wb") as f:
        f.write(struct.pack("<I", 2))
        for W, b, act in ((W0, b0, RELU), (W1, b1, LINEAR)):
            out_dim, in_dim = W.shape
            f.write(struct.pack("<IIII", DENSE, in_dim, out_dim, out_dim))
            f.write(W.T.astype(np.float32).tobytes())
            f.write(b.astype(np.float32).tobytes())
            f.write(struct.pack("<I", act))
    with open(path + ".meta", "w") as f:
        f.write("# neural abort inside the linear solve (linabort_lib.py)\n")
        f.write("# inputs: " + ", ".join(FEATURE_NAMES[i] for i in model.layout) + "\n")
        f.write("layout " + " ".join(str(i) for i in model.layout) + "\n")


def folded_logit(model, X):
    """The exported network evaluated in float32, for the export check."""
    W0 = (model.P[0] / model.sd[:, None]).astype(np.float32)
    b0 = (model.P[1] - (model.mu / model.sd) @ model.P[0]).astype(np.float32)
    h = np.maximum(X[:, model.layout].astype(np.float32) @ W0 + b0, 0)
    return h @ model.P[2].astype(np.float32) + np.float32(model.P[3][0])


# ----------------------------------------------------------------------------- replay
def replay(solves, decide, min_check=2):
    """Run a stopping rule over logged solves.  decide(X) -> boolean array, one per decision check.
    Returns counts: failing solves, caught, checks saved in them and their total, harmful stops (accepted
    solve of an attempt that converged), early stops (accepted solve of an attempt that failed later or was
    given up), and the indices of the harmful ones."""
    X, y, w, idx, chk = samples(solves, min_check)
    fire = decide(X) if len(X) else np.zeros(0, dtype=bool)
    first = {}
    for i, j, f in zip(idx, chk, fire):
        if f and i not in first:
            first[i] = j
    res = dict(failed=0, caught=0, saved=0, total=0, harmful=0, early=0, harmful_idx=[], all_checks=0)
    for i, r in enumerate(solves):
        n = len(r["norms"]) - 1
        res["all_checks"] += n
        if r["stopped"]:
            continue
        if r["failed"]:
            res["failed"] += 1; res["total"] += n
            if i in first:
                res["caught"] += 1; res["saved"] += n - first[i]
        elif i in first:
            if r["attempt_end"] == "ok":
                res["harmful"] += 1; res["harmful_idx"].append(i)
            else:
                res["early"] += 1
    return res
