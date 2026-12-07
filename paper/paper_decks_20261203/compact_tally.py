#!/usr/bin/env python3
"""Compact form of TALLY.md for the chat: one table of every neural arm (wall % / Newton % against Flow's
default, mean over the finished seeds) and one table of every fixed-setting test, decks as columns.
Same data and rules as live_tally.py (clean default runs, clean repeat of a seed preferred, † = before the
memory fix of 2026-12-03 20:40).

  compact_tally.py
"""
import os
import sys
from statistics import mean

W = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, W)
import live_tally as L  # noqa: E402

SHORT = {"spe11a": "SPE11A", "spe11b": "SPE11B", "smeaheia": "Smeaheia", "spe11a_coarse": "SPE11A coarse, 5 h",
         "spe11a_r1_5h": "SPE11A r1, 5 h", "spe11a_cart5h": "SPE11A Cartesian, 5 h", "spe11b_r2": "SPE11B r2",
         "spe11b_r3": "SPE11B r3", "spe11b_fullcp3_50y": "SPE11B 5 m, 50 y", "norne_msw": "Norne MSW",
         "statoil_sector": "Statoil sector",
         "sleipner": "Sleipner", "spe11c": "SPE11C"}
KIND = {"spe11a": "training", "spe11b": "training", "smeaheia": "training", "norne_msw": "unseen",
        "statoil_sector": "unseen", "sleipner": "unseen", "spe11c": "unseen"}   # the rest: new grids
ARMS = [("pair_sw", "AMG + abort, waits"), ("pair", "AMG + abort, from start"), ("abort_sw", "abort alone, waits"),
        ("abort", "abort alone, from start"), ("la", "linear-solve abort alone"),
        ("pair_la", "AMG + abort (from start) + linear-solve abort")]
M = "−"


def pc(a, b, digits=1):
    return f"{100 * (a - b) / b:+.{digits}f}".replace("-", M)


def cell(runs, base):
    """'wall % / Newton %' over the finished seeds, † if a seed ran before the memory fix, (n) if not 3 seeds."""
    w, n = mean(r["wall"] for r in runs), mean(r["newton"] for r in runs)
    return (w, f"{pc(w, base['wall'])} / {pc(n, base['newton'], 0)}"
            + (" †" if any(r.get("pre") for r in runs) else "")
            + ("" if len(runs) == 3 else f" ({len(runs)})"))


def neural(cache):
    out = ["| Deck | Models | Flow's default | " + " | ".join(t for _, t in ARMS) + " |",
           "|---|---|---|" + "---|" * len(ARMS)]
    for deck, _, seen, unseen in L.DECKS:
        base = L.default_of(cache, deck)
        if not L.ok(base):
            continue
        kind = KIND.get(deck, "grid")
        rows = []
        for flag in (False, True):
            if flag and unseen is None:
                continue
            label = ("**UNSEEN** deck" if kind == "unseen" else "**UNSEEN** (hold-out models)" if flag
                     else "seen" if kind == "training" else "new grid of a seen case")
            rows.append((label, [(a, flag) for a, _ in ARMS]))
        for arm, _, lab in L.EXTRA:
            if any(isinstance(r, dict) for r in L.seeds_of(cache, deck, arm, False)):
                lab = {("abort10", False): "seen: 10-deck abort model",
                       ("abort9", True): "seen: 9-deck abort model (log run out, older sweep in)",
                       ("abort9", False): "**UNSEEN**: 9-deck abort model, deck left out"}[arm, (deck, arm) in L.EXTRA_LABEL]
                rows.append((lab, [(arm if a == "abort" else None, False) for a, _ in ARMS]))
        for label, picks in rows:
            cells = []
            for arm, flag in picks:
                runs = [r for r in L.seeds_of(cache, deck, arm, flag) if isinstance(r, dict)] if arm else []
                cells.append(cell(runs, base) if runs else (None, "·"))
            if all(c[0] is None for c in cells):
                continue
            best = min([base["wall"]] + [c[0] for c in cells if c[0] is not None])
            show = [f"**{t}**" if w == best else t for w, t in cells]
            d = f"{base['wall']:.1f} s" + (f" ({len(base['walls'])})" if len(base["walls"]) > 1 else "")
            out.append(f"| {SHORT[deck]} | {label} | {'**' + d + '**' if base['wall'] == best else d} | " + " | ".join(show) + " |")
    return out


FIXED = [("ilu0", "ILU0 instead of CPR"), ("dilu", "DILU instead of CPR"), ("reuse3", "AMG hierarchy never rebuilt"),
         ("cprdilu", "CPR with DILU smoother"), ("cprquasi", "CPR with quasi-IMPES weights"),
         ("keep_step", "preconditioner kept within a step"), ("keep_its", "preconditioner kept while ≤ 2 its"),
         ("keep_step5", "kept within a step, ≤ 5 its / 100 solves"),
         ("nd_ds005", "ds-max 0.05"), ("nd_ds01", "ds-max 0.1"), ("nd_ds04", "ds-max 0.4"),
         ("nd_dp015", "dp-max-rel 0.15"), ("nd_dp06", "dp-max-rel 0.6"), ("nd_relax01", "newton-max-relax 0.1"),
         ("nd_relax03", "newton-max-relax 0.3"), ("nd_sor", "SOR relaxation"), ("nd_proj", "project saturations"),
         ("rd_same", "damped retry, same step length"), ("rd_cut", "damped retry after the cut"),
         ("nldd3", "local solves (NLDD) after 3 Newton its"), ("extrap", "extrapolated start guess"),
         ("extrap_p", "extrapolated start, pressure, capped"), ("extrap_r1", "extrapolated start, all, capped")]


def fixed(cache):
    decks = [d for d, _, _, _ in L.DECKS]
    table = {}
    for arm, _ in FIXED:
        for deck in decks:
            name = f"{deck}_{arm}_s1" if os.path.isdir(os.path.join(L.R, f"{deck}_{arm}_s1")) else f"{deck}_{arm}_s0"
            r = L.read(cache, name)
            if r is None:
                continue
            base = L.default_of(cache, deck)
            if L.ok(r):
                pre = " †" if base.get("clean") and not L.clean(name) else ""
                table[arm, deck] = f"{pc(r['wall'], base['wall'])}{pre} / {pc(r['newton'], base['newton'], 0)}"
            else:
                table[arm, deck] = "did not finish" + (" (cap)" if r["exit"] == "124" else " (stopped)" if r["exit"] == "1" else "")
    used = [d for d in decks if any((a, d) in table for a, _ in FIXED)]
    out = ["| Setting (no neural model) | " + " | ".join(SHORT[d] for d in used) + " |", "|---|" + "---|" * len(used),
           "| Flow's default, wall | " + " | ".join(f"{L.default_of(cache, d)['wall']:.1f} s" for d in used) + " |"]
    for arm, text in FIXED:
        if any((arm, d) in table for d in used):
            out.append(f"| {text} | " + " | ".join(table.get((arm, d), "·") for d in used) + " |")
    return out


if __name__ == "__main__":
    cache = L.load_cache()
    print("\n".join(neural(cache)))
    print()
    print("\n".join(fixed(cache)))
