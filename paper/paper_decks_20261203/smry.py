"""Minimal reader of Eclipse/Flow SMSPEC + UNSMRY (unformatted, big-endian) and run comparison."""
import glob
import struct
import sys

import numpy as np


def records(path):
    with open(path, "rb") as f:
        data = f.read()
    pos, n = 0, len(data)
    while pos < n:
        (hl,) = struct.unpack(">i", data[pos:pos + 4])
        kw, cnt, typ = struct.unpack(">8si4s", data[pos + 4:pos + 4 + hl])
        pos += 4 + hl + 4
        kw, typ = kw.decode().strip(), typ.decode()
        size = {"INTE": 4, "REAL": 4, "DOUB": 8, "LOGI": 4, "CHAR": 8, "MESS": 0}.get(typ)
        if typ.startswith("C0"):
            size = int(typ[1:])
        buf = bytearray()
        need = cnt * size
        while len(buf) < need:
            (bl,) = struct.unpack(">i", data[pos:pos + 4])
            buf += data[pos + 4:pos + 4 + bl]
            pos += 4 + bl + 4
        if typ in ("INTE", "LOGI"):
            val = np.frombuffer(bytes(buf), dtype=">i4")
        elif typ == "REAL":
            val = np.frombuffer(bytes(buf), dtype=">f4").astype(float)
        elif typ == "DOUB":
            val = np.frombuffer(bytes(buf), dtype=">f8")
        elif size:
            val = [bytes(buf[i:i + size]).decode(errors="replace").strip() for i in range(0, need, size)]
        else:
            val = None
        yield kw, val


def load(rundir):
    smspec = glob.glob(rundir + "/*.SMSPEC")[0]
    spec = dict(records(smspec))
    kws = spec["KEYWORDS"]
    names = spec.get("WGNAMES", spec.get("NAMES"))
    nums = spec["NUMS"]
    keys = []
    for k, w, nm in zip(kws, names, nums):
        if k.startswith("W") and w not in ("", ":+:+:+:+"):
            keys.append(f"{k}:{w}")
        elif k.startswith(("F", "T")) or k == "TIME" or k == "DAYS":
            keys.append(k)
        else:
            keys.append(None)
    rows = [v for kw, v in records(smspec[:-6] + "UNSMRY") if kw == "PARAMS"]
    arr = np.array(rows)
    out = {}
    for i, key in enumerate(keys):
        if key and key not in out:
            out[key] = arr[:, i]
    return out


def compare(a_dir, b_dir, wanted=None):
    a, b = load(a_dir), load(b_dir)
    t_a, t_b = a.get("TIME", a.get("DAYS")), b.get("TIME", b.get("DAYS"))
    res = []
    for key in a:
        if key in ("TIME", "DAYS") or key not in b:
            continue
        if wanted and not any(key.startswith(w) for w in wanted):
            continue
        va = a[key]
        scale = np.max(np.abs(va))
        if scale == 0:
            continue
        vb = np.interp(t_a, t_b, b[key])
        d = np.abs(vb - va) / scale
        res.append((float(np.max(d)), float(abs(vb[-1] - va[-1]) / scale), key))
    res.sort(reverse=True)
    return res


if __name__ == "__main__":
    a, b = sys.argv[1], sys.argv[2]
    wanted = sys.argv[3].split(",") if len(sys.argv) > 3 else None
    res = compare(a, b, wanted)
    for m, e, k in res[:int(sys.argv[4]) if len(sys.argv) > 4 else 8]:
        print(f"  {k:24s} largest difference over time {100*m:7.3f} %   at the end {100*e:7.3f} %  (of the curve's largest value)")


def restart_fields(rundir, fields=("SGAS", "PRESSURE")):
    """{report step: {field: float32 array}} from the UNRST file."""
    path = glob.glob(rundir + "/*.UNRST")[0]
    out, step = {}, None
    for kw, val in records(path):
        if kw == "SEQNUM":
            step = int(val[0])
            out[step] = {}
        elif kw in fields and step is not None:
            out[step][kw] = np.asarray(val, dtype=np.float32)
    return out


def compare_restart(a_dir, b_dir):
    a, b = restart_fields(a_dir), restart_fields(b_dir)
    steps = sorted(set(a) & set(b))
    dsg_max = dsg_mean = dp_max = plume = 0.0
    for s in steps:
        if "SGAS" in a[s] and "SGAS" in b[s]:
            ga, gb = a[s]["SGAS"], b[s]["SGAS"]
            d = np.abs(ga - gb)
            dsg_max = max(dsg_max, float(d.max()))
            m = (ga > 0.01) | (gb > 0.01)
            if m.any():
                dsg_mean = max(dsg_mean, float(d[m].mean()))
                na, nb = int((ga > 0.01).sum()), int((gb > 0.01).sum())
                plume = max(plume, abs(na - nb) / max(na, 1))
        if "PRESSURE" in a[s] and "PRESSURE" in b[s]:
            pa, pb = a[s]["PRESSURE"], b[s]["PRESSURE"]
            m = np.abs(pa) > 1.0          # cells with a real pressure (bar)
            if m.any():
                dp_max = max(dp_max, float((np.abs(pa - pb)[m] / np.abs(pa)[m]).max()))
    return len(steps), dsg_max, dsg_mean, plume, dp_max
