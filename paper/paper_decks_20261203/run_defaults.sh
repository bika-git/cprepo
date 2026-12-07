#!/usr/bin/env bash
# 2026-12-03: Flow's default once on each candidate deck of the paper that was never
# run, fastest first (user: "the fastest first").
#
# Same command line as bench_neural_cpr.sh: 32 ranks x 2 threads, mpirun --bind-to
# none, --threads-per-process=2, OPM_NEURAL_CPR_DISABLE=1, no deck-specific solver
# flags.  The solver options in the SPE11 collection's TOML files (cpr_trueimpes,
# newton-iteration time-step control, ...) are NOT used: the models were trained
# and benchmarked on Flow's default solver, as the training decks were run.
#
# Binary: build/opm-simulators/bin/flow of setup_bench_env.sh (FLOW=<binary> overrides it); the
# recorded runs used flow_rel_20261203 = opm-simulators ce00bf81e (497afcc63 + the abort
# switch, which is off here), the binary for the model runs that follow.
#
# Each run waits until no other Flow runs, has a time cap, and records the largest
# number of Flow processes seen while it ran (more than 32 = another run overlapped).
#   ./run_defaults.sh [name ...]     (default: all, in the order below)
#   ./run_defaults.sh summary
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
D=${DECKS:-$R/decks}
S=$D/spe11_decks
NP=32
export OMP_NUM_THREADS=2
for v in $(compgen -e); do
    case "$v" in OPM_NEURAL_CPR_*|OPM_CPR_*|OPM_TIMESTEP_*) unset "$v" ;; esac
done

ORDER="spe11a_r1 spe11b_r2 spe11b_r3 statoil_sector spe11b_fullcp3 spe11c"

deck_file() {
    case "$1" in
        spe11a_r1)      echo "$S/benchmark/spe11a/r1_Cart_1cm/R1_CART_1CM.DATA" ;;
        spe11b_r2)      echo "$S/benchmark/spe11b/r2_cp_10mish/R2_CP_10MISH.DATA" ;;
        spe11b_r3)      echo "$S/benchmark/spe11b/r3_cp_10mish_convective/R3_CP_10MISH_CONVECTIVE.DATA" ;;
        statoil_sector) echo "$W/decks/statoil_sector/Statoil_Feasibility_sim_model_with_depletion_KROSS_INJ_SECTOR_20.DATA" ;;
        spe11b_fullcp3) echo "$S/convergence/full_cp3-z5mish-x5m/FULL_CP3-Z5MISH-X5M.DATA" ;;
        spe11c)         echo "$S/SPE11C/SPE11C.DATA" ;;
        *) echo "unknown deck $1" >&2; exit 1 ;;
    esac
}
cap_seconds() { case "$1" in spe11c|spe11b_fullcp3) echo 7200 ;; *) echo 3600 ;; esac; }

wait_quiet() {
    local said=0
    while pgrep -x flow >/dev/null; do
        if (( said == 0 )); then echo "  $(date +%T) waiting for another Flow run to end"; said=1; fi
        sleep 60
    done
}

run() {
    local name=$1 deck dir status=0
    deck=$(deck_file "$name")
    dir=$W/runs/${name}_flow_default
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
        echo "$name: done already"; return 0
    fi
    wait_quiet
    mkdir -p "$dir"; rm -f "$dir/exit_code" "$dir/max_flow_procs"
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)  start $(date '+%F %T')" >"$dir/run_info.txt"
    echo "deck: $deck" >>"$dir/run_info.txt"
    echo "flow: $FLOW ($(md5sum <"$FLOW" | cut -c1-32))" >>"$dir/run_info.txt"
    touch "$dir/.running"
    (   maxn=0
        while [[ -e "$dir/.running" ]]; do
            n=$(pgrep -x flow | wc -l)
            if (( n > maxn )); then maxn=$n; echo "$maxn" >"$dir/max_flow_procs"; fi
            sleep 20
        done ) &
    local watcher=$!
    (
        export OPM_NEURAL_CPR_DISABLE=1
        env | grep -E '^(OPM_|OMP_NUM)' | sort >"$dir/env.txt"
        cd "$W" &&
        timeout --signal=TERM --kill-after=60 "$(cap_seconds "$name")" \
            mpirun --bind-to none -np $NP "$FLOW" --threads-per-process=2 \
                --output-dir="$dir" "$deck" >"$dir/flow.log" 2>&1
    ) || status=$?
    rm -f "$dir/.running"; wait "$watcher" 2>/dev/null
    echo "$status" >"$dir/exit_code"
    echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
    summary "$name"
}

summary() {
    local name=$1 dir log dbg n l su si cells steps lf nf last end over st
    dir=$W/runs/${name}_flow_default
    log=$dir/flow.log
    dbg=$(ls "$dir"/*.DBG 2>/dev/null | head -1)
    st=$(cat "$dir/exit_code" 2>/dev/null || echo running)
    [[ "$st" == 124 ]] && st="124 (time cap)"
    n=$(grep "Overall Newton Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    l=$(grep "Overall Linear Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    su=$(grep "Setup time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    si=$(grep "Simulation time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    cells=$(grep -m1 "Total number of active cells:" "$log" 2>/dev/null | sed -E 's/.*cells: ([0-9]+).*/\1/')
    steps=$(grep -c "^Starting time step" "$log" 2>/dev/null)
    lf=$(grep -c "Caught Exception.*Convergence failure for linear solver" "$dbg" 2>/dev/null)
    nf=$(grep -c "Caught Exception.*Solver convergence failure" "$dbg" 2>/dev/null)
    last=$(grep "^Starting time step" "$log" 2>/dev/null | tail -1 | sed -E 's/.*at day ([^,]+),.*/\1/')
    over=$(cat "$dir/max_flow_procs" 2>/dev/null)
    printf "%-15s exit %-15s cells %8s  Newton %6s  linear %7s  setup %6s s  sim %8s s  steps %5s  failed: linear %4s Newton %4s  last day %s  max flow procs %s\n" \
        "$name" "$st" "${cells:--}" "${n:--}" "${l:--}" "${su:--}" "${si:--}" "${steps:--}" "${lf:--}" "${nf:--}" "${last:--}" "${over:--}"
}

if [[ "${1:-}" == summary ]]; then
    for d in $ORDER; do [[ -d $W/runs/${d}_flow_default ]] && summary "$d"; done
    exit 0
fi
for d in ${@:-$ORDER}; do run "$d"; done
echo "queue done $(date '+%F %T')"
