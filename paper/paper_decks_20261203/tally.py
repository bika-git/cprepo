#!/usr/bin/env python3
"""Tables of the runs in runs/: per deck, Flow's default and every arm, per seed and
the mean over the seeds, as change against the deck's default run.

Wall = setup time + simulation time from flow.log (as in models/README.md).
Seen = main models (trained with the deck or its family); unseen = hold-out
models (run folder ending in _unseen) or a deck in no training set.

Usage: tally.py [deck ...]
"""
import os
import re
import sys
from collections import defaultdict
from statistics import mean

W = os.path.dirname(os.path.abspath(__file__))
RUNS = os.path.join(W, "runs")
TRAINING = {"spe9", "norne", "drogon_hist", "smeaheia", "spe11a", "spe11b"}
ARMS = ["abort", "abort_sw", "amg", "pair", "pair_sw"]
ARM_TEXT = {
    "abort": "neural abort model",
    "abort_sw": "neural abort model, waits for 1st failure",
    "amg": "neural AMG model (rule)",
    "pair": "neural AMG (rule) + abort",
    "pair_sw": "neural AMG (rule) + abort, waits",
}


def num(pattern, text, kind=float):
    m = re.search(pattern, text)
    return kind(m.group(1)) if m else None


def read_run(d):
    log = os.path.join(d, "flow.log")
    if not os.path.exists(log):
        return None
    t = open(log, errors="replace").read()
    if "Overall Newton Iterations" not in t:
        # The Statoil sector deck prints the end-of-run statistics only to the PRT file.
        for f in os.listdir(d):
            if f.endswith(".PRT"):
                p = open(os.path.join(d, f), errors="replace").read()
                if "End of simulation" in p:
                    t = p[p.rfind("End of simulation"):]
                break
    code = open(os.path.join(d, "exit_code")).read().strip() if os.path.exists(os.path.join(d, "exit_code")) else "running"
    r = {
        "exit": code,
        "newton": num(r"Overall Newton Iterations:\s+(\d+)", t, int),
        "linear": num(r"Overall Linear Iterations:\s+(\d+)", t, int),
        "setup": num(r"Setup time:\s+([0-9.]+)", t),
        "sim": num(r"Simulation time:\s+([0-9.]+)", t),
    }
    r["wall"] = r["setup"] + r["sim"] if r["setup"] is not None and r["sim"] is not None else None
    dbg = [f for f in os.listdir(d) if f.endswith(".DBG")]
    g = lf = 0
    if dbg:
        for line in open(os.path.join(d, dbg[0]), errors="replace"):
            if "NeuralAbortPolicy: giving up" in line:
                g += 1
            elif "Caught Exception" in line and "Convergence failure for linear solver" in line \
                    and "neural abort policy" not in line:
                lf += 1
    r["giveups"], r["linfail"] = g, lf
    procs = os.path.join(d, "max_flow_procs")
    r["procs"] = int(open(procs).read().strip()) if os.path.exists(procs) else None
    return r


def pct(a, b):
    return None if a is None or b in (None, 0) else 100.0 * (a - b) / b


def fmt(v, spec="{:+.1f}%"):
    return "-" if v is None else spec.format(v)


def main():
    want = set(sys.argv[1:])
    runs = defaultdict(dict)   # deck -> key -> run
    for name in sorted(os.listdir(RUNS)):
        d = os.path.join(RUNS, name)
        if not os.path.isdir(d) or "_FAILED" in name or "_STOPPED" in name:
            continue
        m = re.fullmatch(r"(.+)_flow_default", name)
        if m:
            deck, key = m.group(1), ("default", None, False)
        else:
            m = re.fullmatch(r"(.+)_(abort_sw|abort|pair_sw|pair|amg)_s(\d)(_unseen)?", name)
            if not m:
                continue
            deck, key = m.group(1), (m.group(2), int(m.group(3)), bool(m.group(4)))
        if want and deck not in want:
            continue
        r = read_run(d)
        if r:
            runs[deck][key] = r

    for deck in runs:
        base = runs[deck].get(("default", None, False))
        print(f"\n=== {deck}  ({'training deck' if deck in TRAINING else 'in no training set'})")
        if base:
            over = " OVERLAP" if (base["procs"] or 0) > 32 else ""
            print(f"  Flow's default: exit {base['exit']}, Newton {base['newton']}, linear {base['linear']}, "
                  f"wall {fmt(base['wall'], '{:.1f}')} s (setup {fmt(base['setup'], '{:.1f}')}), "
                  f"linear-solver failures {base['linfail']}{over}")
        else:
            print("  Flow's default: not run")
        for unseen in (False, True):
            for arm in ARMS:
                seeds = {k[1]: v for k, v in runs[deck].items() if k[0] == arm and k[2] == unseen}
                if not seeds:
                    continue
                family = {"spe11a": "SPE11A", "spe11b": "SPE11B"}.get(deck.split("_")[0])
                if unseen:
                    label = f"UNSEEN (hold-out models, trained without {family})"
                elif deck in TRAINING:
                    label = "SEEN (main models, trained with this deck)"
                elif family:
                    label = f"NEW GRID of a training case (main models, trained with {family})"
                else:
                    label = "UNSEEN (deck in no training set)"
                print(f"  {ARM_TEXT[arm]:<44s} {label}")
                dn, dl, dw = [], [], []
                for s in sorted(seeds):
                    r = seeds[s]
                    over = " OVERLAP" if (r["procs"] or 0) > 32 else ""
                    bad = "" if r["exit"] == "0" else f" exit {r['exit']}"
                    n, l, w = (pct(r["newton"], base and base["newton"]), pct(r["linear"], base and base["linear"]),
                               pct(r["wall"], base and base["wall"]))
                    print(f"    seed {s}: Newton {r['newton']} ({fmt(n)}), linear {r['linear']} ({fmt(l)}), "
                          f"wall {fmt(r['wall'], '{:.1f}')} s ({fmt(w)}), give-ups {r['giveups']}{bad}{over}")
                    if r["exit"] == "0":
                        dn.append(n); dl.append(l); dw.append(w)
                if len(dn) > 1 and None not in dn + dl + dw:
                    print(f"    mean of {len(dn)}: Newton {fmt(mean(dn))} [{min(dn):+.1f}, {max(dn):+.1f}], "
                          f"linear {fmt(mean(dl))}, wall {fmt(mean(dw))} [{min(dw):+.1f}, {max(dw):+.1f}]")


if __name__ == "__main__":
    main()
