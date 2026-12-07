#!/usr/bin/env bash
# 2026-12-04 leave-one-deck-out campaign: Flow runs.  Same command line as the paper campaign's
# run_models.sh (tmp/paper_decks_20261203): 32 ranks x 2 threads, mpirun --bind-to none,
# --threads-per-process=2, no deck-specific solver flags (SPE10 MOD02-01 gets the bench's
# --check-satfunc-consistency=false), the same deck files.  Binary: build/opm-simulators/bin/flow of
# setup_bench_env.sh (FLOW=<binary> overrides it); the recorded runs used flow_rel_20261203 (ce00bf81e).
#
#   ./run_lodo.sh <deck> <arm> <seed> [<set>]    one run
#   ./run_lodo.sh summary [pattern]              table of the runs done
# TALLY.md (live_tally.py) is rewritten when a run starts and when it ends.
#
# decks: rotation norne, spe9, spe11a, spe11b, smeaheia; test-only norne_msw, spe10mod01, spe10mod02,
#        sleipner
# sets (train.sh): all5 = trained on the five rotation decks; noNORNE, noSPE9, noSPE11A, noSPE11B,
#        noSMEAHEIA = trained on four, the named deck held out
# arms (pair i = neural AMG model models/amg/5in_lodo_<set>_p<seed+1> with its after-failure rule +
#       neural abort model models/abort/cnv_lodo_<set>_s<seed>):
#   default    Flow's default (OPM_NEURAL_CPR_DISABLE=1); set ignored
#   pair       AMG + abort, the abort model acting from the first step
#   pair_sw    AMG + abort with OPM_CPR_ABORT_AFTER_FAILURE=1 (the abort model also waits for the run's
#              first linear-solver failure)
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
PW=$R/paper/paper_decks_20261203
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
D=${DECKS:-$R/decks}
NP=32
export OMP_NUM_THREADS=2
for v in $(compgen -e); do
    case "$v" in OPM_NEURAL_CPR_*|OPM_CPR_*|OPM_TIMESTEP_*) unset "$v" ;; esac
done

deck_file() {
    case "$1" in
        norne)      echo "$D/norne/NORNE_ATW2013.DATA" ;;
        spe9)       echo "$D/spe9/SPE9.DATA" ;;
        spe11a)     echo "$D/spe11pyopm/SPE11A.DATA" ;;
        spe11b)     echo "$D/spe11b/SPE11B.DATA" ;;
        smeaheia)   echo "$D/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/Gassnova_simulation_model_FF_SMEAHEIA_21.DATA" ;;
        norne_msw)  echo "$D/norne/NORNE_ATW2013_1A_MSW.DATA" ;;
        spe10mod01) echo "$D/spe10/SPE10-MOD01-01.DATA" ;;
        spe10mod02) echo "$D/spe10/SPE10-MOD02-01.DATA" ;;
        sleipner)   echo "$D/sleipner/SLEIPNER_ORG.DATA" ;;
        *) echo "unknown deck $1" >&2; exit 1 ;;
    esac
}
deck_flags() {
    case "$1" in spe10mod02) echo "--check-satfunc-consistency=false" ;; esac
}
cap_seconds() {
    case "$1" in sleipner) echo 7200 ;; *) echo 3600 ;; esac
}

# Flow processes of any binary whose name starts with "flow" (flow_rel_20261203 shows as flow_rel_202612).
flow_procs() { ps -eo comm= | grep -c '^flow'; }

wait_quiet() {
    local said=0
    while (( $(flow_procs) > 0 )); do
        if (( said == 0 )); then echo "  $(date +%T) waiting for another Flow run to end"; said=1; fi
        sleep 60
    done
}

run_dir() {   # run_dir <deck> <arm> <seed> [set]
    if [[ "$2" == default ]]; then
        if [[ "${3:-0}" == 0 ]]; then echo "$W/runs/${1}_flow_default"
        else echo "$W/runs/${1}_flow_default_r${3}"; fi
    else echo "$W/runs/${1}_${2}_s${3}_${4}"; fi
}

run() {
    local deck=$1 arm=$2 seed=$3 set=${4:-} dir amg abort status=0
    case "$arm" in
        default) ;;
        pair|pair_sw)
            [[ -n "$set" ]] || { echo "arm $arm needs a model set" >&2; return 1; }
            amg=$R/neural_models/lodo/amg/5in_lodo_${set}_p$((seed + 1)).model
            abort=$R/neural_models/lodo/abort/cnv_lodo_${set}_s$seed.model
            [[ -s "$amg" && -s "$amg.meta" && -s "$abort" ]] || { echo "missing models of set $set seed $seed" >&2; return 1; } ;;
        *) echo "unknown arm $arm" >&2; return 1 ;;
    esac
    dir=$(run_dir "$deck" "$arm" "$seed" "$set")
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
        echo "$(basename "$dir"): done already"; return 0
    fi
    wait_quiet
    # drop the page cache of our own run outputs first (the paper campaign's evict_cache.py)
    python3 "$PW/evict_cache.py" "$R/paper" >/dev/null 2>&1 || true
    mkdir -p "$dir"; rm -f "$dir/exit_code" "$dir/max_flow_procs"
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)  start $(date '+%F %T')" >"$dir/run_info.txt"
    echo "GB free per NUMA node at start: $(for n in /sys/devices/system/node/node*/meminfo; do awk '/MemFree/ {printf "%d ", $4/1048576}' "$n"; done)" >>"$dir/run_info.txt"
    echo "deck: $(deck_file "$deck")" >>"$dir/run_info.txt"
    echo "flow: $FLOW ($(md5sum <"$FLOW" | cut -c1-32))" >>"$dir/run_info.txt"
    [[ -n "$set" && "$arm" != default ]] && echo "models: $amg $abort" >>"$dir/run_info.txt"
    touch "$dir/.running"
    python3 "$W/live_tally.py" >/dev/null 2>&1 || true   # TALLY.md: name the run
    (   maxn=0
        while [[ -e "$dir/.running" ]]; do
            n=$(flow_procs)
            if (( n > maxn )); then maxn=$n; echo "$maxn" >"$dir/max_flow_procs"; fi
            sleep 20
        done ) &
    local watcher=$!
    (
        case "$arm" in
            default)  export OPM_NEURAL_CPR_DISABLE=1 ;;
            pair|pair_sw)
                      export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg
                      export OPM_NEURAL_CPR_MIN_GAIN=0.05 OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1
                      export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95 ;;
        esac
        if [[ "$arm" == pair_sw ]]; then export OPM_CPR_ABORT_AFTER_FAILURE=1; fi
        env | grep -E '^(OPM_|OMP_NUM)' | sort >"$dir/env.txt"
        cd "$W" &&
        timeout --signal=TERM --kill-after=60 "$(cap_seconds "$deck")" \
            mpirun --bind-to none -np $NP "$FLOW" --threads-per-process=2 $(deck_flags "$deck") \
                --output-dir="$dir" "$(deck_file "$deck")" >"$dir/flow.log" 2>&1
    ) || status=$?
    rm -f "$dir/.running"; wait "$watcher" 2>/dev/null
    echo "$status" >"$dir/exit_code"
    echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
    summary_dir "$dir"
    python3 "$W/live_tally.py" >/dev/null 2>&1 || true   # TALLY.md: add its result
}

summary_dir() {
    local dir=$1 log dbg st n l su si g amgc amgn lf nf first over
    log=$dir/flow.log
    dbg=$(ls "$dir"/*.DBG 2>/dev/null | head -1)
    st=$(cat "$dir/exit_code" 2>/dev/null || echo running)
    n=$(grep "Overall Newton Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    l=$(grep "Overall Linear Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    su=$(grep "Setup time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    si=$(grep "Simulation time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    g=$(grep -c "NeuralAbortPolicy: giving up" "$dbg" 2>/dev/null)
    read -r amgc amgn < <(awk '/NeuralCprPolicy AMG decision/ { n++; if ($0 !~ /damping=1\.0+ coarsenTarget=1200 /) m++ }
                                END { print m + 0, n + 0 }' "$dbg" 2>/dev/null) || true
    lf=$(grep "Caught Exception.*Convergence failure for linear solver" "$dbg" 2>/dev/null | grep -vc "neural abort policy")
    nf=$(grep -c "Caught Exception.*Solver convergence failure" "$dbg" 2>/dev/null)
    first=$(grep -h -m1 "first linear-solver failure at day" "$dbg" 2>/dev/null | head -1 | grep -oE 'day [0-9.]+')
    over=$(cat "$dir/max_flow_procs" 2>/dev/null)
    printf "%-38s exit %-3s Newton %6s  linear %7s  setup %6s  sim %8s  give-ups %4s  AMG changed %4s/%-4s  failed: linear %4s Newton %4s  %s  procs %s\n" \
        "$(basename "$dir")" "$st" "${n:--}" "${l:--}" "${su:--}" "${si:--}" "${g:--}" "${amgc:--}" "${amgn:--}" "${lf:--}" "${nf:--}" "${first:+first failure $first}" "${over:--}"
}

if [[ "${1:-}" == summary ]]; then
    for d in "$W"/runs/*${2:-}*/; do [[ -d "$d" ]] && summary_dir "${d%/}"; done
    exit 0
fi
run "$@"
