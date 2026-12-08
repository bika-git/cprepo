#!/usr/bin/env bash
# 2026-12-04 leave-one-deck-out campaign: Flow runs.  Same command line as the paper campaign's
# run_models.sh (tmp/paper_decks_20261203): 32 ranks x 2 threads, mpirun --bind-to none,
# --threads-per-process=2, no deck-specific solver flags (SPE10 MOD02-01 gets the bench's
# --check-satfunc-consistency=false), the same deck files.  Binary: build/opm-simulators/bin/flow of
# setup_bench_env.sh (FLOW=<binary> overrides it); the recorded runs of 4 Dec used flow_rel_20261203
# (ce00bf81e), those of the linear-solve abort arms flow_linabortA_20261207 (dfe494fdd).
#
#   ./run_lodo.sh <deck> <arm> <seed> [<set>]    one run
#   ./run_lodo.sh summary [pattern]              table of the runs done
#   ./run_lodo.sh launch                         print the mpirun flags a run would get, and stop
# TALLY.md (live_tally.py) is rewritten when a run starts and when it ends.
# run_lodo_five.sh runs the five-arm benchmark on any machine with this script.
#
# decks: rotation norne, spe9, spe11a, spe11b, smeaheia; test-only norne_msw, spe10mod01, spe10mod02,
#        sleipner
# sets (train.sh): all5 = trained on the five rotation decks; noNORNE, noSPE9, noSPE11A, noSPE11B,
#        noSMEAHEIA = trained on four, the named deck held out
# models of seed i (neural_models/lodo/): neural AMG model amg/5in_lodo_<set>_p<i+1> (with its
#   after-failure rule unless the arm says norule), neural abort model abort/cnv_lodo_<set>_s<i>, neural
#   linear-solve abort model linabort/lin_lodo_<set>_s<i> (train_linabort.sh)
# arms (the nine arms of bench_neural_cpr.sh, under the paper campaign's names; 2026-12-07):
#   default      Flow's default (OPM_NEURAL_CPR_DISABLE=1); set ignored; seed n > 0 = repeat run n
#   amg          AMG model alone                                  (bench neural-amg)
#   amg_norule   AMG model alone, without the rule                (bench neural-amg-norule)
#   abort        abort model alone, from the first step           (bench neural-abort)
#   abort_sw     abort model alone, waits for the run's first linear-solver failure
#                (OPM_CPR_ABORT_AFTER_FAILURE=1)                  (bench neural-abort-waits)
#   pair         AMG + abort, the abort model acting from the first step   (bench neural-amg+abort)
#   pair_sw      AMG + abort, the abort model waits as in abort_sw          (bench neural-amg+abort-waits)
#   pair_norule  AMG without the rule + abort from the first step          (bench neural-amg-norule+abort)
#   la           linear-solve abort model alone (threshold 0.9)            (bench neural-linsolve-abort)
#   pair_la      pair + linear-solve abort model                 (bench neural-amg+abort+linsolve-abort)
#   lalog        Flow's default with the linear-solve residual log <run dir>/linabort.log (training data
#                of the linear-solve abort model; must repeat Flow's default); set ignored
#
# Environment: FLOW (flow binary; FLOW_LA for the linear-solve abort arms, default FLOW), DECKS (decks
# folder), NPROCS (MPI ranks, 32), THREADS (threads per rank, 2), PIN (0), MPI_ARGS,
# RUNS_DIR (run folders, runs/ here), FLOW_LOCK (a lock file held during each run; none by default).
#
# Launch (2026-12-08).  PIN=0, the default here and the launch of all recorded runs: mpirun --bind-to
# none; the system may move the ranks between cores and sockets during a run.  PIN=1, the default of
# run_lodo_five.sh: every rank is fixed to THREADS cores of its own and the ranks are spread evenly over
# the NUMA nodes (Open MPI: --map-by ppr:<ranks per node>:numa:pe=<THREADS> --bind-to core, with
# OMP_PLACES=cores OMP_PROC_BIND=close for the threads).  On cno-0009 (4 x 18 cores) repeated default
# runs then agree within about 1 % in wall time (2 % on SPE9), against 3-5 % unpinned, with the same
# iteration counts; pinned runs are also 6-23 % quicker, by a different amount on each deck, so pinned
# and unpinned wall times must never be compared or mixed.  PIN=1 stops with the reason when the
# machine cannot be pinned this way.  MPI_ARGS, when set, is used as given and PIN is ignored
# (MPI_ARGS="" = no extra mpirun flag).
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
PW=$R/paper/paper_decks_20261203
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
FLOW_LA=${FLOW_LA:-$FLOW}
D=${DECKS:-$R/decks}
RUNS_DIR=${RUNS_DIR:-$W/runs}
export NPROCS=${NPROCS:-32} THREADS=${THREADS:-2} RUNS_DIR
PIN=${PIN:-0}
FLOW_LOCK=${FLOW_LOCK:-}
LA_THRESHOLD=0.9
export OMP_NUM_THREADS=$THREADS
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

# mpirun flags of the pinned launch: every rank on THREADS cores of its own, the ranks spread evenly over
# the NUMA nodes.  Fails with the reason on stderr when this machine cannot be pinned that way.
pinned_args() {
    local nodes cores per
    (( NPROCS > 1 )) || { echo "one rank runs without mpirun: nothing to pin" >&2; return 1; }
    mpirun --version 2>/dev/null | grep -q "Open MPI" ||
        { echo "mpirun is not Open MPI: give the binding flags of this MPI in MPI_ARGS" >&2; return 1; }
    command -v lscpu >/dev/null || { echo "lscpu not found: cannot read the core layout" >&2; return 1; }
    # NUMA nodes, and the physical cores of the smallest one
    read -r nodes cores < <(lscpu -p=CORE,NODE | awk -F, '!/^#/ { node = ($2 == "" ? 0 : $2)
                                if (!seen[node "," $1]++) n[node]++ }
                            END { for (k in n) { c++; if (m == "" || n[k] < m) m = n[k] }; print c + 0, m + 0 }')
    (( nodes >= 1 && cores >= 1 )) || { echo "could not read the core layout from lscpu" >&2; return 1; }
    per=$(( (NPROCS + nodes - 1) / nodes ))
    (( per * THREADS <= cores )) ||
        { echo "$NPROCS ranks x $THREADS threads need $(( per * THREADS )) cores on a NUMA node, this machine has $cores" >&2; return 1; }
    if (( nodes > 1 )); then echo "--map-by ppr:$per:numa:pe=$THREADS --bind-to core"
    else echo "--map-by slot:pe=$THREADS --bind-to core"; fi
}
if [[ -z "${MPI_ARGS+x}" ]]; then
    if [[ "$PIN" == 1 ]]; then
        MPI_ARGS=$(pinned_args) || { echo "PIN=1: this machine cannot be pinned (PIN=0 runs unpinned)" >&2; exit 1; }
    else
        MPI_ARGS="--bind-to none"
    fi
fi
# ranks bound to cores: fix each rank's threads to its cores too
if [[ "$MPI_ARGS" == *"--bind-to core"* ]]; then
    export OMP_PLACES=${OMP_PLACES:-cores} OMP_PROC_BIND=${OMP_PROC_BIND:-close}
fi
if [[ "${1:-}" == launch ]]; then echo "$MPI_ARGS"; exit 0; fi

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
        if [[ "${3:-0}" == 0 ]]; then echo "$RUNS_DIR/${1}_flow_default"
        else echo "$RUNS_DIR/${1}_flow_default_r${3}"; fi
    elif [[ "$2" == lalog ]]; then echo "$RUNS_DIR/${1}_lalog"
    else echo "$RUNS_DIR/${1}_${2}_s${3}_${4}"; fi
}

# What an arm runs: the AMG model, the abort model, the linear-solve abort model.
uses_amg()      { [[ "$1" == amg* || "$1" == pair* ]]; }
uses_abort()    { [[ "$1" == abort* || "$1" == pair* ]]; }
uses_linabort() { [[ "$1" == la || "$1" == pair_la ]]; }

run() {
    local deck=$1 arm=$2 seed=$3 set=${4:-} dir amg= abort= linabort= models= status=0 flow=$FLOW
    local M=$R/neural_models/lodo
    case "$arm" in
        default) ;;
        lalog) flow=$FLOW_LA ;;
        amg|amg_norule|abort|abort_sw|pair|pair_sw|pair_norule|la|pair_la)
            [[ -n "$set" ]] || { echo "arm $arm needs a model set" >&2; return 1; }
            if uses_amg "$arm"; then
                amg=$M/amg/5in_lodo_${set}_p$((seed + 1)).model; models+=" $amg"
                [[ -s "$amg" && -s "$amg.meta" ]] || { echo "missing $amg" >&2; return 1; }
            fi
            if uses_abort "$arm"; then
                abort=$M/abort/cnv_lodo_${set}_s$seed.model; models+=" $abort"
                [[ -s "$abort" ]] || { echo "missing $abort" >&2; return 1; }
            fi
            if uses_linabort "$arm"; then
                linabort=$M/linabort/lin_lodo_${set}_s$seed.model; models+=" $linabort"
                [[ -s "$linabort" && -s "$linabort.meta" ]] || { echo "missing $linabort" >&2; return 1; }
                flow=$FLOW_LA
            fi ;;
        *) echo "unknown arm $arm" >&2; return 1 ;;
    esac
    [[ -x "$flow" ]] || { echo "flow binary not found: $flow (run setup_bench_env.sh, or set FLOW)" >&2; return 1; }
    dir=$(run_dir "$deck" "$arm" "$seed" "$set")
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
        echo "$(basename "$dir"): done already"; return 0
    fi
    if [[ -n "$FLOW_LOCK" ]]; then exec 9>>"$FLOW_LOCK"; flock 9; fi
    wait_quiet
    # drop the page cache of our own run outputs first (the paper campaign's evict_cache.py)
    python3 "$PW/evict_cache.py" "$R/paper" >/dev/null 2>&1 || true
    mkdir -p "$dir"; rm -f "$dir/exit_code" "$dir/max_flow_procs"
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg)  start $(date '+%F %T')" >"$dir/run_info.txt"
    echo "GB free per NUMA node at start: $(for n in /sys/devices/system/node/node*/meminfo; do awk '/MemFree/ {printf "%d ", $4/1048576}' "$n"; done)" >>"$dir/run_info.txt"
    echo "deck: $(deck_file "$deck")" >>"$dir/run_info.txt"
    echo "flow: $flow ($(md5sum <"$flow" | cut -c1-32))" >>"$dir/run_info.txt"
    echo "host: $(hostname -s), $NPROCS ranks x $THREADS threads, mpirun $MPI_ARGS" >>"$dir/run_info.txt"
    [[ -n "$models" ]] && echo "models:$models" >>"$dir/run_info.txt"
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
        if [[ -n "$amg" ]]; then
            export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg OPM_NEURAL_CPR_MIN_GAIN=0.05
            if [[ "$arm" != *norule ]]; then export OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1; fi
        else
            export OPM_NEURAL_CPR_DISABLE=1
        fi
        if [[ -n "$abort" ]]; then
            export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95
            if [[ "$arm" == *_sw ]]; then export OPM_CPR_ABORT_AFTER_FAILURE=1; fi
        fi
        if [[ -n "$linabort" ]]; then
            export OPM_CPR_LINABORT_MODEL="$linabort" OPM_CPR_LINABORT_THRESHOLD=$LA_THRESHOLD
        fi
        if [[ "$arm" == lalog ]]; then export OPM_CPR_LINABORT_LOG="$dir/linabort.log"; fi
        env | grep -E '^(OPM_|OMP_)' | sort >"$dir/env.txt"
        local np=()
        # MPI_ARGS is split into words on purpose
        # shellcheck disable=SC2206
        if (( NPROCS > 1 )); then np=(mpirun $MPI_ARGS -np "$NPROCS"); fi
        cd "$W" &&
        timeout --signal=TERM --kill-after=60 "$(cap_seconds "$deck")" \
            "${np[@]}" "$flow" --threads-per-process="$THREADS" $(deck_flags "$deck") \
                --output-dir="$dir" "$(deck_file "$deck")" >"$dir/flow.log" 2>&1
    ) || status=$?
    rm -f "$dir/.running"; wait "$watcher" 2>/dev/null
    echo "$status" >"$dir/exit_code"
    echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
    if [[ -n "$FLOW_LOCK" ]]; then flock -u 9; exec 9>&-; fi
    summary_dir "$dir"
    python3 "$W/live_tally.py" >/dev/null 2>&1 || true   # TALLY.md: add its result
}

summary_dir() {
    local dir=$1 log dbg st n l su si g amgc amgn lf nf first over le
    log=$dir/flow.log
    dbg=$(ls "$dir"/*.DBG 2>/dev/null | head -1)
    st=$(cat "$dir/exit_code" 2>/dev/null || echo running)
    n=$(grep "Overall Newton Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    l=$(grep "Overall Linear Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1)
    su=$(grep "Setup time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    si=$(grep "Simulation time:" "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1)
    g=$(grep -c "NeuralAbortPolicy: giving up" "$dbg" 2>/dev/null)
    le=$(grep -c "NeuralLinearAbortPolicy: linear solve ended" "$dbg" 2>/dev/null)
    read -r amgc amgn < <(awk '/NeuralCprPolicy AMG decision/ { n++; if ($0 !~ /damping=1\.0+ coarsenTarget=1200 /) m++ }
                                END { print m + 0, n + 0 }' "$dbg" 2>/dev/null) || true
    lf=$(grep "Caught Exception.*Convergence failure for linear solver" "$dbg" 2>/dev/null | grep -vc "neural abort policy")
    nf=$(grep -c "Caught Exception.*Solver convergence failure" "$dbg" 2>/dev/null)
    first=$(grep -h -m1 "first linear-solver failure at day" "$dbg" 2>/dev/null | head -1 | grep -oE 'day [0-9.]+')
    over=$(cat "$dir/max_flow_procs" 2>/dev/null)
    printf "%-38s exit %-3s Newton %6s  linear %7s  setup %6s  sim %8s  give-ups %4s  AMG changed %4s/%-4s  failed: linear %4s Newton %4s  %s  procs %s  solves ended %s\n" \
        "$(basename "$dir")" "$st" "${n:--}" "${l:--}" "${su:--}" "${si:--}" "${g:--}" "${amgc:--}" "${amgn:--}" "${lf:--}" "${nf:--}" "${first:+first failure $first}" "${over:--}" "${le:--}"
}

if [[ "${1:-}" == summary ]]; then
    for d in "$RUNS_DIR"/*${2:-}*/; do [[ -d "$d" ]] && summary_dir "${d%/}"; done
    exit 0
fi
run "$@"
