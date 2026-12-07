import re, sys
def steps(path, t0=364964.0):
    out=[]; day=dt=None; fails=0
    for line in open(path, errors="replace"):
        m=re.search(r"Starting time step\s+\d+, stepsize\s+([\d.e+-]+) days, at day\s+([\d.e+-]+)/",line)
        if m: dt=float(m.group(1)); day=float(m.group(2)); continue
        if "Timestep chopped" in line: fails+=1
        m=re.search(r"Newton its=\s*(\d+), linearizations=\s*(\d+) \(([\d.]+)\s*sec\), linear its=\s*(\d+) \(([\d.]+)\s*sec\)",line)
        if m and day is not None:
            out.append((day, dt, int(m.group(1)), int(m.group(4)), fails)); fails=0
    return out
