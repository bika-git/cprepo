#!/usr/bin/env python3
"""Dirty retries after a failed time-step attempt, from Flow's DBG/PRT convergence tables (existing runs only).

A retry starts from the last converged state, so its iteration-0 residuals (MB and CNV, every equation)
must equal the first attempt's iteration-0 values times the step-size ratio.
A retry is called dirty when a CNV column at iteration 0 is more than FACT times that expectation.

usage: retry_state.py [-v] label=path/to/CASE.DBG ...
"""
import re, sys, glob, os
FACT = 2.0
num = r"[-+]?\d\.\d+e[-+]\d+"
row_re = re.compile(r"^\s*(\d+)\s+((?:" + num + r"\s+)+)(?:Strict|Relaxed)?")
start_re = re.compile(r"Starting time step (\d+), stepsize ([0-9.e+-]+) days, at day ([0-9.e+-]+)/")
def parse(path):
    att = []; cur = None; header = None
    for line in open(path, errors="replace"):
        m = start_re.search(line)
        if m:
            if cur is not None: att.append(cur)
            cur = {"step": int(m.group(1)), "dt": float(m.group(2)), "day": float(m.group(3)), "rows": [], "end": None, "names": None}
            continue
        if cur is None: continue
        if line.startswith("Iter "):
            header = line.split(); continue
        m = row_re.match(line)
        if m and header:
            vals = [float(x) for x in m.group(2).split()]
            names = [n for n in header[1:] if n.startswith(("MB", "CNV"))][:len(vals)]
            cur["names"] = names
            cur["rows"].append((int(m.group(1)), dict(zip(names, vals))))
            continue
        if "Caught Exception" in line and cur["end"] is None:
            if "neural abort policy" in line: cur["end"] = "abort"
            elif "Convergence failure for linear solver" in line: cur["end"] = "linfail"
            else: cur["end"] = "newtonfail"
        elif line.lstrip().startswith("Newton its=") and cur["end"] is None:
            cur["end"] = "ok"
    if cur is not None: att.append(cur)
    return [a for a in att if a["rows"]]
def chains(att):
    out = []; cur = []
    for a in att:
        if cur and a["step"] == cur[-1]["step"] and abs(a["day"] - cur[-1]["day"]) < 1e-9 and cur[-1]["end"] != "ok":
            cur.append(a)
        else:
            if cur: out.append(cur)
            cur = [a]
    if cur: out.append(cur)
    return out
def analyse(label, path, verbose=False):
    f = sorted(glob.glob(path))
    if not f: print(f"{label}: no file"); return
    att = parse(f[0]); ch = chains(att)
    nfail = sum(1 for a in att if a["end"] != "ok")
    retries = []
    for c in ch:
        if len(c) < 2: continue
        first = c[0]; r0 = first["rows"][0][1]
        for k in range(1, len(c)):
            a = c[k]; prev = c[k - 1]
            scale = a["dt"] / first["dt"]
            row = a["rows"][0][1]
            ratios = {n: (row[n] / (r0[n] * scale) if r0.get(n, 0) > 0 else float("nan")) for n in row}
            cnv = {n: v for n, v in ratios.items() if n.startswith("CNV")}
            worst = max(cnv, key=lambda n: cnv[n] if cnv[n] == cnv[n] else -1)
            dirty = cnv[worst] > FACT
            prev_rows = len(prev["rows"])                # 1 = failed at its first linear solve (no Newton update applied)
            prev_last = prev["rows"][-1][1]
            prev_maxcnv = max(v for n, v in prev_last.items() if n.startswith("CNV"))
            mbdirty = [n for n, v in ratios.items() if n.startswith("MB") and v == v and v > FACT and row[n] > 1e-9]
            retries.append({"k": k, "dirty": dirty, "worst": worst, "ratio": cnv[worst], "end": a["end"], "nrows": len(a["rows"]),
                            "prev_rows": prev_rows, "prev_maxcnv": prev_maxcnv, "prev_end": prev["end"], "mbdirty": mbdirty,
                            "ratios": ratios, "a": a, "first": first})
    d = [r for r in retries if r["dirty"]]; c_ = [r for r in retries if not r["dirty"]]
    def outc(rs):
        n = len(rs)
        ok = sum(1 for r in rs if r["end"] == "ok")
        f0 = sum(1 for r in rs if r["end"] != "ok" and r["nrows"] == 1)
        fl = sum(1 for r in rs if r["end"] != "ok" and r["nrows"] > 1)
        return n, ok, f0, fl
    nd, dok, df0, dfl = outc(d); nc, cok, cf0, cfl = outc(c_)
    upd = [r for r in retries if r["prev_rows"] > 1]; noupd = [r for r in retries if r["prev_rows"] == 1]
    print(f"{label}: attempts {len(att)}, failed {nfail}, chains with a retry {sum(1 for c in ch if len(c) > 1)}, retries {len(retries)}")
    print(f"   dirty retries {nd} ({100*nd/max(len(retries),1):.0f} % of retries): converged {dok}, failed at first solve {df0}, failed later {dfl}"
          f" -> failed {df0+dfl} = {100*(df0+dfl)/max(nfail,1):.0f} % of all failed attempts")
    print(f"   clean retries {nc}: converged {cok}, failed at first solve {cf0}, failed later {cfl}")
    print(f"   previous attempt had applied Newton updates: {len(upd)} retries, dirty {sum(1 for r in upd if r['dirty'])};"
          f" previous attempt failed at its first solve: {len(noupd)} retries, dirty {sum(1 for r in noupd if r['dirty'])}")
    big = [r for r in upd if r["prev_maxcnv"] >= 1e3]; small = [r for r in upd if r["prev_maxcnv"] < 1e3]
    print(f"   with updates, previous attempt's last CNV >= 1e3: {len(big)}, dirty {sum(1 for r in big if r['dirty'])}; < 1e3: {len(small)}, dirty {sum(1 for r in small if r['dirty'])}")
    from collections import Counter
    print(f"   dirty by worst equation: {dict(Counter(r['worst'] for r in d))}; with a dirty MB column: {dict(Counter(n for r in d for n in r['mbdirty']))}"
          f"; by previous attempt's end: {dict(Counter(r['prev_end'] for r in d))}; by retry number: {dict(Counter(r['k'] for r in d))}")
    if d:
        rs = sorted(r["ratio"] for r in d)
        print(f"   dirty ratio (actual / clean expectation, worst CNV): min {rs[0]:.1f}, median {rs[len(rs)//2]:.1f}, max {rs[-1]:.3g}")
    if verbose:
        for r in d[:12]:
            a = r["a"]; print(f"      step {a['step']} day {a['day']:.0f} dt {a['dt']:.4g} retry {r['k']} prev rows {r['prev_rows']} prev CNV {r['prev_maxcnv']:.3g} end {r['end']} rows {r['nrows']}  "
                  + " ".join(f"{n}:{v:.3g}" for n, v in r["ratios"].items()))
    return retries, att
if __name__ == "__main__":
    args = sys.argv[1:]; v = False
    if args and args[0] == "-v": v = True; args = args[1:]
    for a in args:
        label, path = a.split("=", 1); analyse(label, path, v)
