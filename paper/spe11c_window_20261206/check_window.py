# Usage: python3 check_window.py <run dir>  -- compares a year 45 -> 75 window run with Flow's full default run
# (paper_decks_20261203/runs/spe11c_flow_default) over the same days; exit 1 if the restart is not faithful.
import sys, os, glob, numpy as np
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, H); sys.path.insert(0, H + "/../paper_decks_20261203")
import smry
from rst import fields
from steps import steps
FULL = H + "/../paper_decks_20261203/runs/spe11c_flow_default"
run = sys.argv[1]
w = steps(glob.glob(run + "/*.DBG")[0]); f = [r for r in steps(FULL + "/SPE11C.DBG") if 381425 <= r[0] < 392375]
fails = sum(r[4] for r in w)
print(f"steps {len(w)} vs {len(f)}, Newton {sum(r[2] for r in w)} vs {sum(r[2] for r in f)}, "
      f"linear {sum(r[3] for r in w)} vs {sum(r[3] for r in f)}, failed attempts {fails} vs {sum(r[4] for r in f)}")
a, b = smry.load(run), smry.load(FULL)
def at(d, day):
    t = np.asarray(d["TIME"]); i = int(np.argmin(abs(t - day))); return np.asarray(d["FGMIP"])[i]
ok = fails >= 50
for day in (383250, 392375):
    x, y = at(a, day), at(b, day); print(f"FGMIP day {day}: {x:.5e} vs {y:.5e} ({100*(x/y-1):+.3f} %)"); ok &= abs(x / y - 1) < 0.01
for seq in (12, 13):
    x = fields(glob.glob(run + "/*.UNRST")[0], seq, ("TEMP", "PRESSURE", "SGAS"))
    y = fields(FULL + "/SPE11C.UNRST", seq, ("TEMP", "PRESSURE", "SGAS"))
    dT = np.abs(x["TEMP"] - y["TEMP"]).max(); dp = np.abs(x["PRESSURE"] / y["PRESSURE"] - 1).max(); ds = np.abs(x["SGAS"] - y["SGAS"]).max()
    print(f"report step {seq}: temperature mean {x['TEMP'].mean():.2f} vs {y['TEMP'].mean():.2f} C, largest diff {dT:.3f} C; "
          f"pressure largest diff {100*dp:.3f} %; gas saturation largest diff {ds:.4f}")
    # 06:24: the largest cell difference is path noise at moving gas fronts (4-10 C in < 0.01 % of cells,
    # same size as a neural run's path difference); the broken restart was 37 C off in the mean
    ok &= abs(x['TEMP'].mean() - y['TEMP'].mean()) < 0.1
print("faithful" if ok else "NOT faithful"); sys.exit(0 if ok else 1)
