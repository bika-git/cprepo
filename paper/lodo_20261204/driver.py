#!/usr/bin/env python3
"""2026-12-04 leave-one-deck-out campaign (tmp/lodo_20261204): release AMG sweep of Smeaheia
(Gassnova_simulation_model_FF_SMEAHEIA_21), replacing its old 6-setting sweep of 15 Nov (older code,
no damping 1.6).  Copy of tmp/sweeps_rel_spe9_norne_drogon_20261201/driver.py (itself a copy of the
release SPE11A/SPE11B sweep driver), unchanged except this note: same binary flow_rel_20261130, same
settings, same machine-load gate, so the Smeaheia data matches the release sweeps of the other decks.
Design: prolongationdamping 1.0/1.3/1.6 x coarsenTarget 1200/600/300, base config label_12, Flow's
default CPR reuse, 32 ranks x 2 threads, --bind-to none, per-solve sweep log (OPM_CPR_SWEEP_LOG).
No OPM_NEURAL_CPR_DISABLE: it would switch the sweep log off.

Machine load:
  * before each run, wait until the machine is quiet: the CPU time used by everything else over 5 s,
    measured from /proc/stat while no flow of ours runs, must be below QUIET_CORES cores (wait at most
    MAX_WAIT s, then run anyway and log it);
  * after each run, log the assembly time per linearization from the PRT (the AMG settings do not
    affect it, so it shows how fast the machine was during the run);
  * the repeats are full passes (a, then b, then c), so the repeats of one setting are spread in time.

  driver.py <pass letter> <deck> [<deck> ...]     (deck paths relative to the repo)
CSVs: sweep_amg_<deck stem lower>_rel_<pass>/<deck>_pd<damping>_ct<target>.csv, runs in .../<deck>/<tag>/
"""
import copy, json, os, re, subprocess, sys, time
from pathlib import Path

here = Path(__file__).resolve().parent
repo = here.parents[1]
# The recorded sweep used the binary flow_rel_20261130 (MD5 below); FLOW=<binary> overrides the default.
flow = Path(os.environ.get("FLOW", str(repo / "build/opm-simulators/bin/flow")))
MD5 = "976ce29a1f74a8ba7717cf834f318995"
base = json.loads((repo / "cpr_sweep_data/sweep_spe11/configs/label_12.json").read_text())
pas = sys.argv[1]
decks = [(repo / d) if not os.path.isabs(d) else Path(d) for d in sys.argv[2:]]
DAMPING = [1.0, 1.3, 1.6]
TARGET = [1200, 600, 300]
QUIET_CORES, MAX_WAIT = 6.0, 900

env = {k: v for k, v in os.environ.items() if not k.startswith("OPM_")}
env.update(OMP_NUM_THREADS="2")


def busy_cores(seconds=5.0):
    def snap():
        v = [int(x) for x in open("/proc/stat").readline().split()[1:]]
        return sum(v), v[3] + v[4]          # total, idle + iowait
    t0, i0 = snap(); time.sleep(seconds); t1, i1 = snap()
    return os.cpu_count() * (1.0 - (i1 - i0) / max(t1 - t0, 1))


def wait_quiet():
    t = time.time()
    while True:
        b = busy_cores()
        if b < QUIET_CORES:
            return b, time.time() - t
        if time.time() - t > MAX_WAIT:
            return b, -1.0
        time.sleep(25)


def asm_per_lin(out):
    prt = next(out.glob("*.PRT"), None)
    if not prt:
        return None
    t = prt.read_text(errors="replace")
    a, n = re.search(r"Assembly time:\s+([\d.]+)", t), re.search(r"Overall Linearizations:\s+(\d+)", t)
    return 1000.0 * float(a[1]) / int(n[1]) if a and n and int(n[1]) else None


if subprocess.run(["md5sum", str(flow)], capture_output=True, text=True).stdout.split()[0] != MD5:
    sys.exit("STOP: md5 of the release binary changed")
for deck in decks:
    sweep = here / f"sweep_amg_{deck.stem.lower()}_rel_{pas}"
    (sweep / "configs").mkdir(parents=True, exist_ok=True)
    for pd in DAMPING:
        for ct in TARGET:
            tag = f"pd{pd}_ct{ct}"
            out = sweep / deck.stem / tag
            status = out / "status.json"
            if status.exists():
                continue
            out.mkdir(parents=True, exist_ok=True)
            cfg = copy.deepcopy(base)
            amg = cfg["preconditioner"]["coarsesolver"]["preconditioner"]
            amg["prolongationdamping"], amg["coarsenTarget"] = pd, ct
            cfg_path = sweep / "configs" / f"{tag}.json"
            cfg_path.write_text(json.dumps(cfg, indent=2))
            sample = sweep / f"{deck.stem}_{tag}.csv"
            if sample.exists():
                sample.rename(sample.with_suffix(f".partial-{int(time.time())}.csv"))
            run_env = dict(env, OPM_CPR_SWEEP_LOG=str(sample))
            cmd = ["mpirun", "-np", "32", "--bind-to", "none", str(flow),
                   f"--linear-solver={cfg_path}", "--threads-per-process=2",
                   f"--output-dir={out}", str(deck)]
            (out / "command.json").write_text(json.dumps(cmd))
            load, waited = wait_quiet()
            print(f"START {pas} {deck.stem} {tag} {time.strftime('%H:%M:%S')} other load {load:.1f} cores"
                  + (f", waited {waited:.0f} s" if waited > 0 else (" (machine not quiet after "
                     f"{MAX_WAIT} s, run anyway)" if waited < 0 else "")), flush=True)
            t = time.time()
            with (out / "flow.log").open("w") as log:
                rc = subprocess.run(["timeout", "--kill-after=30s", "1800s", *cmd], env=run_env, stdout=log,
                                    cwd=repo, stdin=subprocess.DEVNULL, stderr=subprocess.STDOUT).returncode
            wall = time.time() - t
            speed = asm_per_lin(out)
            status.write_text(json.dumps({"exit": rc, "wall_seconds": wall, "load_before_cores": load,
                                          "assembly_ms_per_linearization": speed}))
            print(f"FINISH {pas} {deck.stem} {tag} exit={rc} wall={wall:.1f}s assembly/linearization="
                  + (f"{speed:.2f} ms" if speed else "n/a"), flush=True)
            if rc != 0:                         # a failed run's log is not training data
                sample.rename(sample.with_suffix(f".failed-exit{rc}.csv")) if sample.exists() else None
