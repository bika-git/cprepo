# Usage: python3 compare_window.py  -- window runs side by side: counts, time split, and results against w_default
import sys, os, glob, re, numpy as np
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H); sys.path.insert(0, H + "/../paper_decks_20261203")
import smry
from rst import fields
from steps import steps
RUNS = ["w_default", "w_pair"]
def dbg(r): return glob.glob(f"{H}/runs/{r}/*.DBG")[0]
def split(r):
    txt = open(dbg(r), errors="replace").read()
    def g(k):
        m = re.findall(rf"^\s*{k}\s*\(seconds\):\s*([\d.]+)", txt, re.M); return float(m[-1]) if m else float("nan")
    return txt
for r in RUNS:
    s = steps(dbg(r)); txt = open(dbg(r), errors="replace").read()
    sim = float(re.findall(r"Simulation time:\s*([\d.]+)", txt)[-1]); setup = float(re.findall(r"Setup time:\s*([\d.]+)", txt)[-1])
    lin = re.findall(r"Linear solve time \(seconds\):\s*([\d.]+)", txt); ass = re.findall(r"Assembly time \(seconds\):\s*([\d.]+)", txt)
    wasted = re.findall(r"Overall Well Iterations.*|Failed Time Steps:\s*(\d+)", txt)
    print(f"{r:10s} sim {sim:7.1f} s  setup {setup:5.1f}  steps {len(s):4d}  Newton {sum(x[2] for x in s):4d}  linear {sum(x[3] for x in s):5d}  "
          f"failed attempts {sum(x[4] for x in s):4d}  lin/Newton {sum(x[3] for x in s)/max(1,sum(x[2] for x in s)):.2f}")
base = "w_default"
B = smry.load(f"{H}/runs/{base}")
def at(d, day):
    t = np.asarray(d["TIME"]); i = int(np.argmin(abs(t - day))); return np.asarray(d["FGMIP"])[i]
for r, ref in (("w_pair", "w_default"),):
    A = smry.load(f"{H}/runs/{r}"); R = smry.load(f"{H}/runs/{ref}")
    out = [f"{r} vs {ref}: FGMIP " + ", ".join(f"{100*(at(A,d)/at(R,d)-1):+.3f} %" for d in (383250, 392375))]
    for seq in (12, 13):
        x = fields(glob.glob(f"{H}/runs/{r}/*.UNRST")[0], seq, ("TEMP", "PRESSURE", "SGAS"))
        y = fields(glob.glob(f"{H}/runs/{ref}/*.UNRST")[0], seq, ("TEMP", "PRESSURE", "SGAS"))
        ds = np.abs(x["SGAS"] - y["SGAS"]); plume = (y["SGAS"] > 1e-3) | (x["SGAS"] > 1e-3)
        out.append(f"y{50 if seq==12 else 75}: Sg max {ds.max():.3f} mean-in-plume {ds[plume].mean():.5f}, p max {100*np.abs(x['PRESSURE']/y['PRESSURE']-1).max():.3f} %, "
                   f"T max {np.abs(x['TEMP']-y['TEMP']).max():.2f} C (cells >1 C: {(np.abs(x['TEMP']-y['TEMP'])>1).sum()})")
    print(" | ".join(out))
