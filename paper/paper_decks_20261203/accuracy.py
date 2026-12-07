# Usage: python3 accuracy.py <deck>  (spe11a, spe11b, norne_msw, smeaheia, sleipner): field totals, pressures and
# restart fields (gas saturation, pressure) of each run against Flow's default; smry.py = minimal SMSPEC/UNSMRY/UNRST reader.
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import smry
R = "runs"
CASES = {
    "spe11a":    ("spe11a_flow_default", [("Flow's default, repeat", "spe11a_flow_default_r1"), ("saturation limit 0.1", "spe11a_nd_ds01_s0"),
                                         ("neural AMG + abort, waits, seed 0", "spe11a_pair_sw_s0"), ("neural AMG + abort, from start, seed 0", "spe11a_pair_s0")]),
    "spe11b":    ("spe11b_flow_default", [("Flow's default, repeat", "spe11b_flow_default_r1"), ("saturation limit 0.1", "spe11b_nd_ds01_s0"),
                                         ("neural AMG + abort, waits, seed 0", "spe11b_pair_sw_s0"), ("neural AMG + abort, from start, seed 0", "spe11b_pair_s0")]),
    "norne_msw": ("norne_msw_flow_default", [("Flow's default, repeat", "norne_msw_flow_default_r1"), ("saturation limit 0.1", "norne_msw_nd_ds01_s0"),
                                            ("neural AMG + abort, waits, seed 0", "norne_msw_pair_sw_s0"), ("neural AMG + abort, from start, seed 0", "norne_msw_pair_s0")]),
    "smeaheia":  ("smeaheia_flow_default", [("same iterations (damping 0.1 run)", "smeaheia_nd_relax01_s0"), ("saturation limit 0.1", "smeaheia_nd_ds01_s0"),
                                           ("neural AMG + abort, from start, seed 0", "smeaheia_pair_s0")]),
    "statoil_sector": ("statoil_sector_flow_default", [("saturation limit 0.1", "statoil_sector_nd_ds01_s0"),
                                                       ("neural AMG + abort, waits, seed 0", "statoil_sector_pair_sw_s0"),
                                                       ("neural AMG + abort, from start, seed 0", "statoil_sector_pair_s0")]),
    "spe11b_r2": ("spe11b_r2_flow_default_r1", [("Flow's default, repeat", "spe11b_r2_flow_default_r2"),
                                              ("neural AMG + abort, from start, seed 0", "spe11b_r2_pair_s0"),
                                              ("neural AMG + abort, from start, seed 0, hold-out models", "spe11b_r2_pair_s0_unseen")]),
    "sleipner":  ("sleipner_flow_default_r1", [("Flow's default, repeat", "sleipner_flow_default"), ("saturation limit 0.1", "sleipner_nd_ds01_s1"),
                                              ("neural AMG + abort, from start, seed 0", "sleipner_pair_s0_SLOWMEM")]),
    # 2026-12-05: SPE11B full_cp3 (5 m grid) cut at year 50; main models = SPE11B in training, hold-out = no SPE11B (unseen)
    "spe11b_fullcp3_50y": ("spe11b_fullcp3_50y_flow_default", [
        ("neural AMG + abort, main models, seed 0", "spe11b_fullcp3_50y_pair_s0"),
        ("neural AMG + abort, hold-out models (unseen), seed 0", "spe11b_fullcp3_50y_pair_s0_unseen"),
        ("neural abort alone, main models, seed 0", "spe11b_fullcp3_50y_abort_s0"),
        ("neural abort alone, hold-out models (unseen), seed 0", "spe11b_fullcp3_50y_abort_s0_unseen"),
        ("neural AMG alone, main models, seed 0", "spe11b_fullcp3_50y_amg_s0"),
        ("neural AMG alone, hold-out models (unseen), seed 0", "spe11b_fullcp3_50y_amg_s0_unseen")]),
}
deck = sys.argv[1]
base, others = CASES[deck]
# 2026-12-03 22:15: the damped-retry runs (OPM_RETRY_DAMPED_DSMAX=0.1) and the new binary with the switch off
others = others + [("new binary, retry switch off", f"{deck}_rdoff_s0"),
                   ("damped retry, same step", f"{deck}_rd_same_s0"),
                   ("damped retry, cut step", f"{deck}_rd_cut_s0")]
# 2026-12-04: start-guess probe (binary flow_extrap_20261204)
others = others + [("start-guess binary, switch off", f"{deck}_extrapoff_s0"),
                   ("extrapolated start guess", f"{deck}_extrap_s0"),
                   ("extrapolated pressure only, ratio <= 1", f"{deck}_extrap_p_s0"),
                   ("extrapolated, ratio <= 1", f"{deck}_extrap_r1_s0")]
# 2026-12-04: cheaper preconditioner refresh
others = others + [("solver file = default", f"{deck}_cprjson_s0"),
                   ("CPR with DILU smoother", f"{deck}_cprdilu_s0"),
                   ("CPR with quasi-IMPES weights", f"{deck}_cprquasi_s0")]
# 2026-12-04 evening: local repair check, Flow's local nonlinear solves (run_models.sh arms nlddoff, nldd3)
others = others + [("local-solve mode, never firing", f"{deck}_nlddoff_s0"),
                   ("local solves after 3 global iterations", f"{deck}_nldd3_s0")]
# 2026-12-04 night: neural abort inside the linear solve (binary flow_linabort_20261204, threshold 0.9)
others = others + [("neural linear-solve abort, seen", f"{deck}_la_s0"),
                   ("neural linear-solve abort, unseen", f"{deck}_la_s0_unseen"),
                   ("neural AMG + abort + linear-solve abort, seen", f"{deck}_pair_la_s0"),
                   ("neural AMG + abort + linear-solve abort, unseen", f"{deck}_pair_la_s0_unseen")]
skip = ("TCPU", "TELAP", "TIMESTEP", "TIME", "DAYS")
for label, other in others:
    if not os.path.exists(os.path.join(R, other, "exit_code")) or open(os.path.join(R, other, "exit_code")).read().strip() != "0":
        print(f"{deck} | {label}: no finished run"); continue
    res = [r for r in smry.compare(os.path.join(R, base), os.path.join(R, other)) if not r[2].startswith(skip) and not r[2].split(":")[0].endswith("H")]
    def kind(k):
        m = k.split(":")[0]
        if m == "FPR" or m == "WBHP": return "pressure"
        if m.startswith("F") and (m.endswith("PT") or m.endswith("IT")): return "total"
        if m.startswith("F") and ("IP" in m): return "in place"
        return None
    sel = [r for r in res if kind(r[2])]
    tot = [r for r in sel if kind(r[2]) in ("total", "in place")]
    prs = [r for r in sel if kind(r[2]) == "pressure"]
    totals = sel
    t1 = tot[0] if tot else (0, 0, "-")
    p1 = prs[0] if prs else (0, 0, "-")
    top = res[0] if res else (0, 0, "-")
    n, dsg_max, dsg_mean, plume, dp = smry.compare_restart(os.path.join(R, base), os.path.join(R, other))
    print(f"{deck} | {label}: field totals/in place largest {100*t1[0]:.3f} % ({t1[2]}), at the end {100*max([t[1] for t in tot] or [0]):.3f} %; "
          f"field/well pressure largest {100*p1[0]:.3f} % ({p1[2]}) | "
          f"cells over {n} restart steps: gas saturation largest diff {dsg_max:.4f}, mean diff in the plume {dsg_mean:.5f}, "
          f"plume size {100*plume:.2f} %, pressure {100*dp:.3f} %", flush=True)
