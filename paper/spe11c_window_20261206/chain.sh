#!/usr/bin/env bash
# 2026-12-06: SPE11C window test, injection year 45 -> 75 (report steps 11 -> 13, days 381425 -> 392375).
# In Flow's default run (paper_decks_20261203/runs/spe11c_flow_default) this window holds 145 of the
# run's 278 failed attempts and 1382 s of its 7832 s simulation time.
#
#   prefix     release binary, Flow's default, deck cut after report step 11, with
#              --enable-opm-rst-file=true: the campaign run's restart file lacks the dissolved CO2
#              (RSW, DISGASW) and evaporated water (RVW, VAPWAT), so it cannot be restarted from
#   w_default  release binary, Flow's default, restart from the prefix at report step 11
#              (gate, check_window.py: stop unless it fails at least 50 times, CO2 in place is within 1 % of the
#              full run at years 50 and 75, and the temperature within 1 C; first try 06:02 restarted at 15.56 C:
#              Flow 2026.10 overwrites a CO2STORE restart's temperature with TEMPI, so the deck sets TEMPI to the
#              year-45 field, and re-states BCPROP and the injection SOURCE that SKIPREST skips)
#   w_pair     release binary, neural AMG + abort, main models seed 0; the AMG model acts from the
#              first solve (no after-failure rule: at year 45 the full run had already failed 37 times)
#
# 32 ranks x 2 threads, mpirun --bind-to none, no other solver flags (Flow's default tolerance 0.01).
# Each run waits until no Flow process runs and holds the lock file FLOW_LOCK (default flow.lock here).
# Binary: build/opm-simulators/bin/flow of setup_bench_env.sh (FLOW=<binary> overrides it); the recorded
# runs used flow_rel_20261203 (opm-simulators ce00bf81e).
set -u
T=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$T/../.." && pwd)
REL=${FLOW:-$R/build/opm-simulators/bin/flow}
LOCK=${FLOW_LOCK:-$T/flow.lock}
M=$R/models
for v in $(compgen -e); do case "$v" in OPM_*) unset "$v" ;; esac; done
export OMP_NUM_THREADS=2

wait_quiet() {
    local said=0
    while pgrep -x 'flow.*' >/dev/null; do
        if (( said == 0 )); then echo "  $(date +%T) waiting for another Flow run to end"; said=1; fi
        sleep 60
    done
}

run() {   # run <name> <binary> <deck> <cap seconds> [extra flag]
    local name=$1 flow=$2 deck=$3 cap=$4 extra=${5:-} dir=$T/runs/$1 status=0
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then echo "$name: done already"; return 0; fi
    wait_quiet
    mkdir -p "$dir"; rm -f "$dir/exit_code"
    {   echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)  start $(date '+%F %T')"
        echo "deck: $deck"; echo "flow: $flow ($(md5sum <"$flow" | cut -c1-32))"; } >"$dir/run_info.txt"
    env | grep -E '^(OPM_|OMP_NUM)' | sort >"$dir/env.txt"
    touch "$dir/.running"
    (   maxn=0
        while [[ -e "$dir/.running" ]]; do
            n=$(pgrep -x 'flow.*' | wc -l)
            if (( n > maxn )); then maxn=$n; echo "$maxn" >"$dir/max_flow_procs"; fi
            sleep 20
        done ) &
    local watcher=$!
    echo "$(date +%T) $name: start"
    local t0=$(date +%s.%N)
    flock "$LOCK" timeout --signal=TERM --kill-after=60 "$cap" \
        mpirun --bind-to none -np 32 "$flow" --threads-per-process=2 $extra \
            --output-dir="$dir" "$deck" >"$dir/flow.log" 2>&1 || status=$?
    echo "$(echo "$(date +%s.%N) - $t0" | bc)" >"$dir/wall_seconds"
    rm -f "$dir/.running"; wait "$watcher" 2>/dev/null
    echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
    echo "$status" >"$dir/exit_code"
    echo "$(date +%T) $name: exit $status, $(grep -h 'Simulation time' "$dir"/*.DBG 2>/dev/null | tail -1)"
    return "$status"
}

(   export OPM_NEURAL_CPR_DISABLE=1
    run prefix "$REL" "$T/deck/SPE11C_PREFIX.DATA" 5400 --enable-opm-rst-file=true ) || exit 1
(   export OPM_NEURAL_CPR_DISABLE=1
    run w_default "$REL" "$T/deck/SPE11C_W45.DATA" 3600 ) || exit 1
python3 "$T/check_window.py" "$T/runs/w_default" >"$T/runs/w_default/check.txt"; gate=$?; cat "$T/runs/w_default/check.txt"
if (( gate != 0 )); then echo "gate: the restarted window does not reproduce the full run; stopping"; exit 2; fi
(   export OPM_NEURAL_CPR_WEIGHTS=$M/amg/5in_6deck_rel2_p1.model OPM_NEURAL_CPR_ACTIONS=amg OPM_NEURAL_CPR_MIN_GAIN=0.05
    export OPM_CPR_ABORT_MODEL=$M/abort/cnv_6deck_rel2_s0.model OPM_CPR_ABORT_THRESHOLD=0.95
    run w_pair "$REL" "$T/deck/SPE11C_W45.DATA" 3600 )
echo "$(date +%T) chain done"
