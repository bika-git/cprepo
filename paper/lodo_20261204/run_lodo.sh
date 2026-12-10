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
# single-model arms (9 Dec; selector/README.md): one AMG model file per set, no seeds (seed must be 0),
# acting from the first step, each with the three-of-three neural abort model of the set
# (abort/cnv_lodo_<set>_unanimous, from the first step):
#   tuned_3of3   the tuned AMG setting (prolongation damping 1.3, coarsen target 1200) at every rebuild,
#                amg/tuned_damping13_target1200 (the same file for every set)
#   guard_3of3   grid-size guard, amg/guarded_seed0_<set>              (sets all5, noSPE11A, noSPE11B)
#   sel_3of3     neural AMG model with a learned fallback ("revised selector"),
#                amg/learned_reliability_<set>                         (sets all5, noSPE11A, noSPE11B)
#   seed0_3of3   "pure neural": the Seed 0 neural AMG model amg/5in_lodo_<set>_p1 at every rebuild from the
#                first step, no rule, no fallback (every set; added 10 Dec, bench_neural_cpr_table.sh)
#
# Environment: FLOW (flow binary; FLOW_LA for the linear-solve abort arms, default FLOW), DECKS (decks
# folder), NPROCS (MPI ranks, 32), THREADS (threads per rank, 2), PIN (launch, below), MPI_ARGS (mpirun
# flags; when set, they replace the launch PIN chooses), RUNS_DIR (run folders, runs/ here), FLOW_LOCK (a
# lock file held during each run; none by default).
# Launch (8 Dec): PIN=1 pins every rank to THREADS cores of its own, NUMA-locally: NPROCS/<NUMA nodes>
# ranks per NUMA node (32 x 2 on a 4-node machine: --map-by ppr:8:numa:PE=2 --bind-to core), OpenMP
# threads on those cores (OMP_PLACES=cores, OMP_PROC_BIND=close), bindings reported at the top of
# flow.log.  Same iteration counts as unpinned, wall about 6-23 % lower and repeatable to about 1 %.
# PIN=1 needs lscpu (Linux) and Open MPI.  macOS and other systems: PIN=0, or MPI_ARGS; what Linux alone
# has (timeout, md5sum, flock, /proc) is used where it exists and left out elsewhere (10 Dec).
# PIN=0 (the default here) = --bind-to none, the launch of every run before 8 Dec.  run_lodo_five.sh
# and run_lodo_seven.sh set PIN=1 unless told otherwise.  Pinned and unpinned walls must not be mixed.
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
launch_args() {   # the mpirun flags of this launch
    if [[ -n "${MPI_ARGS+x}" ]]; then echo "$MPI_ARGS"; return 0; fi
    if [[ "$PIN" != 1 ]]; then echo "--bind-to none"; return 0; fi
    local nodes cores per
    if ! command -v lscpu >/dev/null 2>&1; then
        echo "PIN=1: no lscpu on this system (the pinned launch is for Linux): set PIN=0 or MPI_ARGS" >&2
        return 1
    fi
    nodes=$(lscpu -p=NODE | grep -v '^#' | sort -u | wc -l)
    cores=$(lscpu -p=CORE,NODE | grep -v '^#' | sort -u |
            awk -F, '{c[$2]++} END {m = 0; for (n in c) if (m == 0 || c[n] < m) m = c[n]; print m}')
    if (( nodes < 1 || NPROCS % nodes != 0 )); then
        echo "PIN=1: $NPROCS ranks do not divide evenly over $nodes NUMA nodes (set NPROCS, MPI_ARGS or PIN=0)" >&2
        return 1
    fi
    per=$(( NPROCS / nodes ))
    if (( per * THREADS > cores )); then
        echo "PIN=1: $per ranks x $THREADS threads do not fit the $cores cores of a NUMA node (set NPROCS, THREADS, MPI_ARGS or PIN=0)" >&2
        return 1
    fi
    echo "--map-by ppr:$per:numa:PE=$THREADS --bind-to core --report-bindings"
}
if [[ "${1:-}" != summary ]]; then
    LAUNCH=$(launch_args) || exit 1
    if [[ -z "${MPI_ARGS+x}" && "$PIN" == 1 ]]; then
        export OMP_PLACES=${OMP_PLACES:-cores} OMP_PROC_BIND=${OMP_PROC_BIND:-close}
    fi
fi
FLOW_LOCK=${FLOW_LOCK:-}
if [[ -n "$FLOW_LOCK" ]] && ! command -v flock >/dev/null 2>&1; then
    echo "FLOW_LOCK: no flock on this system, runs without the lock" >&2; FLOW_LOCK=
fi
# md5 of standard input: md5sum (Linux), md5 (macOS)
md5_of() {
    if command -v md5sum >/dev/null 2>&1; then md5sum | cut -c1-32
    elif command -v md5 >/dev/null 2>&1; then md5 -q
    else cat >/dev/null; echo "no md5 tool"; fi
}
# The wall-time cap of a run, where the system has timeout (Linux; gtimeout = coreutils on macOS).
CAP=
if command -v timeout >/dev/null 2>&1; then CAP=timeout
elif command -v gtimeout >/dev/null 2>&1; then CAP=gtimeout; fi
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

# Flow processes of any binary whose name starts with "flow" (flow_rel_20261203 shows as flow_rel_202612).
# (macOS lists the full path: the folders are cut off)
flow_procs() { ps -eo comm= | awk -F/ '{ print $NF }' | grep -c '^flow'; }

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

# The AMG model file of a single-model arm: one_model <arm> <set>
one_model() {
    case "$1" in
        tuned_3of3) echo "$R/neural_models/lodo/amg/tuned_damping13_target1200.model" ;;
        guard_3of3) echo "$R/neural_models/lodo/amg/guarded_seed0_$2.model" ;;
        sel_3of3)   echo "$R/neural_models/lodo/amg/learned_reliability_$2.model" ;;
        seed0_3of3) echo "$R/neural_models/lodo/amg/5in_lodo_$2_p1.model" ;;
        *) return 1 ;;
    esac
}

# What an arm runs: the AMG model, the abort model, the linear-solve abort model.
uses_amg()      { [[ "$1" == amg* || "$1" == pair* ]]; }
uses_abort()    { [[ "$1" == abort* || "$1" == pair* ]]; }
uses_linabort() { [[ "$1" == la || "$1" == pair_la ]]; }

run() {
    local deck=$1 arm=$2 seed=$3 set=${4:-} dir amg= abort= linabort= models= status=0 flow=$FLOW f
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
        tuned_3of3|guard_3of3|sel_3of3|seed0_3of3)
            [[ -n "$set" ]] || { echo "arm $arm needs a model set" >&2; return 1; }
            [[ "$seed" == 0 ]] || { echo "arm $arm has one model per set: seed 0 only" >&2; return 1; }
            amg=$(one_model "$arm" "$set"); abort=$M/abort/cnv_lodo_${set}_unanimous.model; models=" $amg $abort"
            for f in "$amg" "$abort"; do
                [[ -s "$f" && -s "$f.meta" ]] || { echo "missing $f" >&2; return 1; }
            done ;;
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
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || uptime | sed 's/.*load average[s]*: *//')  start $(date '+%F %T')" >"$dir/run_info.txt"
    if compgen -G "/sys/devices/system/node/node*/meminfo" >/dev/null; then
        echo "GB free per NUMA node at start: $(for n in /sys/devices/system/node/node*/meminfo; do awk '/MemFree/ {printf "%d ", $4/1048576}' "$n"; done)" >>"$dir/run_info.txt"
    fi
    echo "deck: $(deck_file "$deck")" >>"$dir/run_info.txt"
    echo "flow: $flow ($(md5_of <"$flow"))" >>"$dir/run_info.txt"
    echo "host: $(hostname -s), $NPROCS ranks x $THREADS threads, mpirun $LAUNCH${OMP_PLACES:+, OMP_PLACES=$OMP_PLACES}${OMP_PROC_BIND:+ OMP_PROC_BIND=$OMP_PROC_BIND}" >>"$dir/run_info.txt"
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
            if [[ "$arm" != *norule && "$arm" != *_3of3 ]]; then export OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1; fi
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
        # the command line: [timeout ...] [mpirun <launch> -np N] flow ...  (one array, never empty: bash
        # before 4.4, as on macOS, takes an empty array under set -u for an unset variable)
        local cmd=()
        if [[ -n "$CAP" ]]; then cmd+=("$CAP" --signal=TERM --kill-after=60 "$(cap_seconds "$deck")"); fi
        # LAUNCH is split into words on purpose
        # shellcheck disable=SC2206
        if (( NPROCS > 1 )); then cmd+=(mpirun $LAUNCH -np "$NPROCS"); fi
        cmd+=("$flow")
        cd "$W" &&
        "${cmd[@]}" --threads-per-process="$THREADS" $(deck_flags "$deck") \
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

if [[ "${1:-}" == __launch__ ]]; then echo "$LAUNCH"; exit 0; fi   # for run_lodo_five.sh
if [[ "${1:-}" == __one_model__ ]]; then one_model "$2" "$3"; exit; fi   # for run_lodo_five.sh
if [[ "${1:-}" == summary ]]; then
    for d in "$RUNS_DIR"/*${2:-}*/; do [[ -d "$d" ]] && summary_dir "${d%/}"; done
    exit 0
fi
run "$@"
