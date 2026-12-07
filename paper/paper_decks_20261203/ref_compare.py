#!/usr/bin/env python3
"""2026-12-04: Sleipner, each run's gas-saturation field against a reference run, restart step by restart step.
Reference = run_models.sh arm ref<N> (time steps of at most N days, no relaxed acceptance), e.g. sleipner_ref3_s0
(stopped by hand after restart step 40; results only, its wall means nothing).
Streaming, tolerant reader: the reference's UNRST may still be growing.
Usage: python3 ref_compare.py <reference run folder name> <last restart step>      (output of the 2026-12-04 run:
reference_sleipner_20261204.txt)"""
import struct, sys, os, glob
import numpy as np
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "runs")
SIZES = {"INTE": 4, "REAL": 4, "DOUB": 8, "LOGI": 4, "CHAR": 8, "MESS": 0}

def stream_sgas(path, max_step):
    """{restart step: (cell indices, saturations)} for cells with Sg > 1e-6, steps <= max_step, complete arrays only."""
    out = {}; step = None
    with open(path, "rb") as f:
        while True:
            h = f.read(4)
            if len(h) < 4: break
            (hl,) = struct.unpack(">i", h)
            hdr = f.read(hl)
            if len(hdr) < hl or len(f.read(4)) < 4: break
            kw, cnt, typ = struct.unpack(">8si4s", hdr[:16])
            kw = kw.decode().strip(); typ = typ.decode()
            size = int(typ[1:]) if typ.startswith("C0") else SIZES.get(typ, 0)
            need = cnt * size
            want = kw == "SEQNUM" or (kw == "SGAS" and step is not None)
            buf = bytearray(); got = 0; ok = True
            while got < need:
                b = f.read(4)
                if len(b) < 4: ok = False; break
                (bl,) = struct.unpack(">i", b)
                if want:
                    d = f.read(bl)
                    if len(d) < bl: ok = False; break
                    buf += d
                else:
                    f.seek(bl, 1)
                got += bl
                if len(f.read(4)) < 4: ok = False; break
            if not ok: break
            if kw == "SEQNUM":
                step = int(np.frombuffer(bytes(buf), dtype=">i4")[0])
                if step > max_step: break
            elif want:
                v = np.frombuffer(bytes(buf), dtype=">f4" if typ == "REAL" else ">f8").astype(np.float32)
                idx = np.nonzero(v > 1e-6)[0]
                out[step] = (idx, v[idx], len(v))
    return out

def cached(run, max_step):
    return stream_sgas(glob.glob(os.path.join(R, run, "*.UNRST"))[0], max_step)

def dense(entry):
    idx, val, n = entry
    v = np.zeros(n, dtype=np.float32); v[idx] = val
    return v

if __name__ == "__main__":
    ref_run, max_step = sys.argv[1], int(sys.argv[2])
    runs = [("Flow's default", "sleipner_flow_default_r1"), ("neural pair", "sleipner_pair_s0"),
            ("local solves", "sleipner_nldd3_s0"), ("saturation limit 0.1", "sleipner_nd_ds01_s1")]
    data = {r: cached(r, max_step) for _, r in runs}
    ref = stream_sgas(glob.glob(os.path.join(R, ref_run, "*.UNRST"))[0], max_step)
    steps = sorted(s for s in ref if s >= 1 and all(s in data[r] for _, r in runs))
    print(f"reference {ref_run}: restart steps available {min(ref) if ref else '-'}..{max(ref) if ref else '-'}")
    print("plume = cells with gas saturation above 0.01; L1 = sum of |Sg - Sg_ref| over all cells / sum of Sg_ref")
    print(f"{'step':>4s} {'ref plume':>9s} | " + " | ".join(f"{n:>26s}" for n, _ in runs) + " | default vs local, vs limit (L1)")
    tot = {r: [] for _, r in runs}
    for s in steps:
        g = dense(ref[s]); nref = int((g > 0.01).sum()); sref = float(g.sum())
        cells = []; d = {}
        for n, r in runs:
            v = dense(data[r][s]); d[r] = v
            nr = int((v > 0.01).sum()); l1 = float(np.abs(v - g).sum()) / max(sref, 1e-30)
            tot[r].append((abs(nr - nref) / max(nref, 1), l1))
            cells.append(f"size {100*(nr-nref)/max(nref,1):+6.2f} %  L1 {100*l1:5.2f} %")
        a = d["sleipner_flow_default_r1"]
        m1 = float(np.abs(d["sleipner_nldd3_s0"] - a).sum()) / max(sref, 1e-30); m2 = float(np.abs(d["sleipner_nd_ds01_s1"] - a).sum()) / max(sref, 1e-30)
        print(f"{s:4d} {nref:9d} | " + " | ".join(f"{c:>26s}" for c in cells) + f" | {100*m1:5.2f} %, {100*m2:5.2f} %")
    if steps:
        print("\nmean over these restart steps:")
        for n, r in runs:
            t = tot[r]
            print(f"  {n:22s} plume size off the reference by {100*sum(x[0] for x in t)/len(t):5.2f} % on average (largest {100*max(x[0] for x in t):5.2f} %), L1 {100*sum(x[1] for x in t)/len(t):5.2f} % (largest {100*max(x[1] for x in t):5.2f} %)")
