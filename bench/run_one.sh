#!/usr/bin/env bash
# run_one.sh: one Flow run of the neural CPR benchmark.  bench_neural_cpr_table.sh, run_neural_cpr.sh and
# compare_neural_cpr.sh all run Flow through this script.
#
#   bench/run_one.sh <deck> default [<n>]         Flow's default: the neural code switched off; n = repeat
#                                                 run number (0 if left out)
#   bench/run_one.sh <deck> amg <set> <seed>      neural AMG model alone
#   bench/run_one.sh <deck> abort <set> <seed>    neural abort model alone
#   bench/run_one.sh <deck> pure_neural <set>     Seed 0 neural AMG model + three-of-three neural abort model
#   bench/run_one.sh <deck> neural_choice <set>   neural AMG model with a tuned fallback + three-of-three
#                                                 neural abort model
#   bench/run_one.sh <deck> neural_choice_default_fallback <set>
#                                                 the same with a default fallback: Flow's default setting only
#                                                 (never the tuned setting) + three-of-three neural abort model
#   bench/run_one.sh <deck> custom                your own model files: AMG_MODEL and / or ABORT_MODEL
#   bench/run_one.sh summary [pattern]            one line per run in RUNS_DIR
# The arms of the SPE11A and SPE11B tables (bench_spe11_tables.sh) besides these:
#   bench/run_one.sh <deck> amg_after_failure <set> <seed>    neural AMG model alone, acting only from the first
#                                                             failed linear solve on
#   bench/run_one.sh <deck> abort_after_failure <set> <seed>  neural abort model alone, acting only from the
#                                                             first failed linear solve on
#   bench/run_one.sh <deck> abort_unanimous <set>             three-of-three neural abort model alone
#   bench/run_one.sh <deck> abort_unanimous_after_failure <set>
#                                                             the same, acting only from the first failed
#                                                             linear solve on
#   bench/run_one.sh <deck> abort_majority <set>              two-of-three neural abort model alone
#   bench/run_one.sh <deck> fixed <setting>                   one AMG setting at every rebuild, through a model
#                                                             file (Flow's default after a failed linear solve)
#   bench/run_one.sh <deck> fixed_abort <setting> <set>       the same + three-of-three neural abort model
#   bench/run_one.sh <deck> plain <setting>                   Flow with the neural code switched off and one
#                                                             AMG setting for the whole run (a linear-solver file)
#   <setting>: pd<damping>_ct<target>, damping 1.0, 1.3 or 1.6, coarsening target 1200, 600 or 300 (Flow's
#   default: pd1.0_ct1200).
#
# <deck>: a key of bench/decks.txt.  <set>: all5 (trained on Norne, SPE9, SPE11A, SPE11B and Smeaheia) or
# no<DECK> (the same without that deck: noNORNE, noSPE9, noSPE11A, noSPE11B, noSMEAHEIA).  <seed>: 0, 1, 2.
#
# What the models do.  The neural AMG model picks the prolongation damping and the coarsening target of
# the pressure AMG at each rebuild of the CPR preconditioner; it acts from the first time step.  The
# neural abort model gives up early on a time-step attempt that is likely to be cut anyway.
#
# Model files (models/, or MODELS=<folder>):
#   amg            amg/5in_lodo_<set>_p<seed + 1>.model
#   abort          abort/cnv_lodo_<set>_s<seed>.model
#   pure_neural    amg/5in_lodo_<set>_p1.model          + abort/cnv_lodo_<set>_unanimous.model
#   neural_choice  amg/learned_reliability_<set>.model  + abort/cnv_lodo_<set>_unanimous.model
#   neural_choice_default_fallback
#                  amg/learned_reliability_default_fallback_<set>.model + abort/cnv_lodo_<set>_unanimous.model
#   amg_after_failure    amg/5in_lodo_<set>_p<seed + 1>.model
#   abort_after_failure  abort/cnv_lodo_<set>_s<seed>.model
#   abort_unanimous, abort_unanimous_after_failure   abort/cnv_lodo_<set>_unanimous.model
#   abort_majority       abort/cnv_lodo_<set>_majority.model
#   fixed                amg/fixed_<setting>.model
#   fixed_abort          amg/fixed_<setting>.model + abort/cnv_lodo_<set>_unanimous.model
#   plain                no model; the linear-solver file bench/linear_solver/<setting>.json
#
# Flow's settings; the arms differ in nothing else.  Every OPM_NEURAL_CPR_*, OPM_CPR_* and OPM_TIMESTEP_*
# variable of the calling shell is unset first.
#   no AMG model   OPM_NEURAL_CPR_DISABLE=1
#   AMG model      OPM_NEURAL_CPR_WEIGHTS=<file> OPM_NEURAL_CPR_ACTIONS=amg OPM_NEURAL_CPR_MIN_GAIN=0.05
#   abort model    OPM_CPR_ABORT_MODEL=<file> OPM_CPR_ABORT_THRESHOLD=0.95
#   amg_after_failure    also OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1
#   abort_after_failure, abort_unanimous_after_failure   also OPM_CPR_ABORT_AFTER_FAILURE=1
#   plain          also the Flow option --linear-solver=bench/linear_solver/<setting>.json: Flow's default
#                  linear solver with only the damping and the coarsening target changed
# Command line:  [mpirun <flags> -np <ranks>] flow --threads-per-process=<threads> [the deck's Flow options]
#                --output-dir=<run folder> <deck file>          with OMP_NUM_THREADS=<threads>
#
# Environment: FLOW (flow binary, default build/opm-simulators/bin/flow), DECKS (decks folder, default
# decks/), MODELS (default models/), RUNS_DIR (run folders), NPROCS, THREADS, PIN, MPI_ARGS (the launch:
# bench/launch.sh), DECKS_TABLE (default bench/decks.txt), FLOW_LOCK (a lock file held during the run, to
# share the machine with other queues), WAIT_QUIET (1, the default: wait until no other Flow runs on the
# machine; 0: do not wait), TABLE_PY (the table script it updates when a run starts and ends; default
# bench/table.py), CHECK_ONLY=1 (check the deck and the model files of the run, run nothing).
#
# In the run folder: Flow's output, flow.log, exit_code, run_info.txt (deck, binary, launch, models and
# their checksums), env.txt (every OPM_ and OMP_ variable of the run), max_flow_procs (most Flow processes
# seen on the machine during the run: more than its own ranks = another Flow run ran alongside).
# A run that is done (exit_code 0) is not repeated.  Linux and macOS; bash 3.2 or later.
set -u
BENCH_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$BENCH_DIR/.." && pwd)
. "$BENCH_DIR/launch.sh"
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
D=${DECKS:-$R/decks}
M=${MODELS:-$R/models}
RUNS_DIR=${RUNS_DIR:-$R/tmp/neural_cpr_table_$(hostname -s)/runs}
[[ "$RUNS_DIR" == /* ]] || RUNS_DIR=$PWD/$RUNS_DIR
OUT=$(dirname "$RUNS_DIR")

# md5 of standard input: md5sum (Linux), md5 (macOS)
md5_of() {
    if command -v md5sum >/dev/null 2>&1; then md5sum | cut -c1-32
    elif command -v md5 >/dev/null 2>&1; then md5 -q
    else cat >/dev/null; echo "no md5 tool"; fi
}

run_name() {   # run_name <deck> <arm> [<set> [<seed>]]
    case "$2" in
        default)   if [[ "${3:-0}" == 0 ]]; then echo "${1}_default"; else echo "${1}_default_r$3"; fi ;;
        amg|abort|amg_after_failure|abort_after_failure) echo "${1}_${2}_${3}_s${4}" ;;
        fixed_abort) echo "${1}_${2}_${3}_${4}" ;;
        custom)    echo "${1}_custom" ;;
        *)         echo "${1}_${2}_${3}" ;;
    esac
}

summary_dir() {   # one line: what the run did
    local dir=$1 log dbg st n l su si g amgc amgn lf nf over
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
    over=$(cat "$dir/max_flow_procs" 2>/dev/null)
    printf "%-34s exit %-3s Newton %6s  linear %7s  setup %6s s  simulation %8s s  give-ups %4s  AMG picks changed %4s of %-4s  failed attempts: linear %4s Newton %4s  Flow processes %s\n" \
        "$(basename "$dir")" "$st" "${n:--}" "${l:--}" "${su:--}" "${si:--}" "${g:--}" "${amgc:--}" "${amgn:--}" "${lf:--}" "${nf:--}" "${over:--}"
}

if [[ "${1:-}" == summary ]]; then
    for d in "$RUNS_DIR"/*${2:-}*/; do [[ -d "$d" ]] && summary_dir "${d%/}"; done
    exit 0
fi
if [[ "${1:-}" == __name__ ]]; then shift; run_name "$@"; exit 0; fi   # for run_all.sh
if (( $# < 2 )); then sed -n '2,/^set -u/p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//'; exit 1; fi

deck=$1 arm=$2 a3=${3:-} a4=${4:-}
amg= abort= set= setting=
extra_env=() extra_options=()   # arm-specific switches and Flow options

# ---- the deck
deck_path=$(deck_field "$deck" 4)
[[ -n "$deck_path" ]] || { echo "unknown deck $deck (known: $(deck_keys | tr '\n' ' '))" >&2; exit 1; }
[[ "$deck_path" == /* ]] || deck_path=$D/$deck_path
[[ -f "$deck_path" ]] || { echo "deck not found: $deck_path (run setup_bench_env.sh, or set DECKS)" >&2; exit 1; }
deck_options=$(deck_field "$deck" 6); [[ "$deck_options" == - ]] && deck_options=
cap=$(deck_field "$deck" 5)

# ---- the arm's model files
case "$arm" in
    default) ;;
    amg|abort)
        set=$a3
        [[ -n "$set" && "$a4" =~ ^[0-9]+$ ]] || { echo "arm $arm needs a model set and a seed: $0 $deck $arm <set> <seed>" >&2; exit 1; }
        if [[ "$arm" == amg ]]; then amg=$M/amg/5in_lodo_${set}_p$((a4 + 1)).model
        else abort=$M/abort/cnv_lodo_${set}_s$a4.model; fi ;;
    pure_neural|neural_choice|neural_choice_default_fallback)
        set=$a3
        [[ -n "$set" ]] || { echo "arm $arm needs a model set: $0 $deck $arm <set>" >&2; exit 1; }
        case "$arm" in
            pure_neural)   amg=$M/amg/5in_lodo_${set}_p1.model ;;
            neural_choice) amg=$M/amg/learned_reliability_${set}.model ;;
            *)             amg=$M/amg/learned_reliability_default_fallback_${set}.model ;;
        esac
        abort=$M/abort/cnv_lodo_${set}_unanimous.model ;;
    amg_after_failure|abort_after_failure)
        set=$a3
        [[ -n "$set" && "$a4" =~ ^[0-9]+$ ]] || { echo "arm $arm needs a model set and a seed: $0 $deck $arm <set> <seed>" >&2; exit 1; }
        if [[ "$arm" == amg_after_failure ]]; then
            amg=$M/amg/5in_lodo_${set}_p$((a4 + 1)).model; extra_env=(OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1)
        else
            abort=$M/abort/cnv_lodo_${set}_s$a4.model; extra_env=(OPM_CPR_ABORT_AFTER_FAILURE=1)
        fi ;;
    abort_unanimous|abort_unanimous_after_failure|abort_majority)
        set=$a3
        [[ -n "$set" ]] || { echo "arm $arm needs a model set: $0 $deck $arm <set>" >&2; exit 1; }
        if [[ "$arm" == abort_majority ]]; then abort=$M/abort/cnv_lodo_${set}_majority.model
        else abort=$M/abort/cnv_lodo_${set}_unanimous.model; fi
        if [[ "$arm" == abort_unanimous_after_failure ]]; then extra_env=(OPM_CPR_ABORT_AFTER_FAILURE=1); fi ;;
    fixed|fixed_abort|plain)
        setting=$a3
        [[ "$setting" =~ ^pd(1\.0|1\.3|1\.6)_ct(1200|600|300)$ ]] || { echo "arm $arm needs a setting pd<damping>_ct<target> (damping 1.0, 1.3, 1.6; target 1200, 600, 300): $0 $deck $arm <setting>${a4:+ <set>}" >&2; exit 1; }
        case "$arm" in
            fixed) amg=$M/amg/fixed_${setting}.model ;;
            fixed_abort)
                set=$a4
                [[ -n "$set" ]] || { echo "arm fixed_abort needs a setting and a model set: $0 $deck fixed_abort <setting> <set>" >&2; exit 1; }
                amg=$M/amg/fixed_${setting}.model; abort=$M/abort/cnv_lodo_${set}_unanimous.model ;;
            plain)
                f=$BENCH_DIR/linear_solver/$setting.json
                [[ -s "$f" ]] || { echo "linear-solver file not found: $f" >&2; exit 1; }
                extra_options=(--linear-solver="$f") ;;
        esac ;;
    custom)
        amg=${AMG_MODEL:-}; abort=${ABORT_MODEL:-}
        [[ -n "$amg$abort" ]] || { echo "arm custom needs AMG_MODEL and / or ABORT_MODEL" >&2; exit 1; } ;;
    *) echo "unknown arm $arm (default, amg, abort, pure_neural, neural_choice, neural_choice_default_fallback, custom; for the SPE11 tables: amg_after_failure, abort_after_failure, abort_unanimous, abort_unanimous_after_failure, abort_majority, fixed, fixed_abort, plain)" >&2; exit 1 ;;
esac
for f in "$amg" "$abort"; do
    [[ -z "$f" ]] && continue
    [[ -s "$f" ]] || { echo "model file not found: $f" >&2; exit 1; }
    [[ -s "$f.meta" ]] || echo "note: $f has no .meta file beside it: Flow reads it with its default input layout" >&2
done
[[ -x "$FLOW" ]] || { echo "flow binary not found: $FLOW (run setup_bench_env.sh, or set FLOW)" >&2; exit 1; }
[[ "${CHECK_ONLY:-0}" == 1 ]] && exit 0
TABLE_PY=${TABLE_PY:-$BENCH_DIR/table.py}

# ---- the launch
fit_launch || exit 1
LAUNCH=$(launch_flags) || exit 1
if (( NPROCS > 1 )) && ! command -v mpirun >/dev/null 2>&1; then
    echo "$NPROCS ranks asked for, but there is no mpirun on this system" >&2; exit 1
fi
if [[ "$PIN" == 1 && -z "${MPI_ARGS+x}" ]]; then
    export OMP_PLACES=${OMP_PLACES:-cores} OMP_PROC_BIND=${OMP_PROC_BIND:-close}
fi
export OMP_NUM_THREADS=$THREADS
for v in $(compgen -e); do
    case "$v" in OPM_NEURAL_CPR_*|OPM_CPR_*|OPM_TIMESTEP_*) unset "$v" ;; esac
done
FLOW_LOCK=${FLOW_LOCK:-}
if [[ -n "$FLOW_LOCK" ]] && ! command -v flock >/dev/null 2>&1; then
    echo "FLOW_LOCK: no flock on this system, runs without the lock" >&2; FLOW_LOCK=
fi
# The wall-time cap of a run, where the system has timeout (Linux; gtimeout = coreutils on macOS).
CAP=
if command -v timeout >/dev/null 2>&1; then CAP=timeout
elif command -v gtimeout >/dev/null 2>&1; then CAP=gtimeout; fi
if [[ "$cap" =~ ^[0-9]+$ ]]; then
    (( NPROCS < PAPER_RANKS )) && cap=$(( cap * PAPER_RANKS / NPROCS ))
else
    CAP=
fi

# Flow processes on the machine: any program whose name starts with "flow" (macOS lists the full path:
# the folders are cut off).
flow_procs() { ps -eo comm= | awk -F/ '{ print $NF }' | grep -c '^flow'; }
wait_quiet() {
    local said=0
    [[ "${WAIT_QUIET:-1}" == 1 ]] || return 0
    while (( $(flow_procs) > 0 )); do
        if (( said == 0 )); then echo "  $(date +%T) waiting for another Flow run on this machine to end (WAIT_QUIET=0: do not wait)"; said=1; fi
        sleep 60
    done
}

# ---- the run
dir=$RUNS_DIR/$(run_name "$deck" "$arm" "$a3" "$a4")
if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
    echo "$(basename "$dir"): done already"; exit 0
fi
mkdir -p "$RUNS_DIR" || exit 1
if [[ -n "$FLOW_LOCK" ]]; then exec 9>>"$FLOW_LOCK"; flock 9; fi
wait_quiet
# drop the page cache of the earlier runs' output (Linux): on a machine whose memory is full of file
# cache, a rank's memory lands on another NUMA node than its cores and the run is slower
python3 "$BENCH_DIR/evict_cache.py" "$RUNS_DIR" >/dev/null 2>&1 || true
mkdir -p "$dir"; rm -f "$dir/exit_code" "$dir/max_flow_procs"
{
    echo "load before: $(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || uptime | sed 's/.*load average[s]*: *//')  start $(date '+%F %T')"
    if compgen -G "/sys/devices/system/node/node*/meminfo" >/dev/null; then
        echo "GB free per NUMA node at start: $(for n in /sys/devices/system/node/node*/meminfo; do awk '/MemFree/ {printf "%d ", $4/1048576}' "$n"; done)"
    fi
    echo "deck: $deck_path${deck_options:+ (Flow options: $deck_options)}"
    echo "flow: $FLOW ($(md5_of <"$FLOW"))"
    if (( NPROCS > 1 )); then
        echo "host: $(hostname -s), $NPROCS ranks x $THREADS threads, mpirun $LAUNCH${OMP_PLACES:+, OMP_PLACES=$OMP_PLACES}${OMP_PROC_BIND:+ OMP_PROC_BIND=$OMP_PROC_BIND}"
    else
        echo "host: $(hostname -s), 1 process x $THREADS threads, without mpirun"
    fi
    for f in "$amg" "$abort"; do [[ -n "$f" ]] && echo "model: $f ($(md5_of <"$f"))"; done
    for o in ${extra_options[@]+"${extra_options[@]}"}; do echo "Flow option: $o"; done
    for e in ${extra_env[@]+"${extra_env[@]}"}; do echo "switch: $e"; done
} >"$dir/run_info.txt"
touch "$dir/.running"
python3 "$TABLE_PY" "$OUT" >/dev/null 2>&1 || true   # TABLE.md: name the run
(   maxn=0
    while [[ -e "$dir/.running" ]] && kill -0 $$ 2>/dev/null; do   # (ends with this script, e.g. on Ctrl-C)
        n=$(flow_procs)
        if (( n > maxn )); then maxn=$n; echo "$maxn" >"$dir/max_flow_procs"; fi
        sleep 20
    done ) </dev/null >/dev/null 2>&1 &   # (its own output: a pipe after this script must not wait for its sleep)
watcher=$!
status=0
(
    if [[ -n "$amg" ]]; then
        export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg OPM_NEURAL_CPR_MIN_GAIN=0.05
    else
        export OPM_NEURAL_CPR_DISABLE=1
    fi
    if [[ -n "$abort" ]]; then
        export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD=0.95
    fi
    for e in ${extra_env[@]+"${extra_env[@]}"}; do export "${e?}"; done
    env | grep -E '^(OPM_|OMP_)' | sort >"$dir/env.txt"
    # the command line: [timeout ...] [mpirun <flags> -np N] flow ...  (one array, never empty: bash
    # before 4.4, as on macOS, takes an empty array under set -u for an unset variable)
    cmd=()
    if [[ -n "$CAP" ]]; then cmd+=("$CAP" --signal=TERM --kill-after=60 "$cap"); fi
    # LAUNCH and the deck's Flow options are split into words on purpose
    # shellcheck disable=SC2206
    if (( NPROCS > 1 )); then cmd+=(mpirun $LAUNCH -np "$NPROCS"); fi
    cmd+=("$FLOW" --threads-per-process="$THREADS")
    # shellcheck disable=SC2206
    cmd+=($deck_options)
    cmd+=(${extra_options[@]+"${extra_options[@]}"})
    "${cmd[@]}" --output-dir="$dir" "$deck_path" >"$dir/flow.log" 2>&1
) || status=$?
rm -f "$dir/.running"; kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
echo "$status" >"$dir/exit_code"
echo "end $(date '+%F %T')" >>"$dir/run_info.txt"
if [[ -n "$FLOW_LOCK" ]]; then flock -u 9; exec 9>&-; fi
summary_dir "$dir"
python3 "$TABLE_PY" "$OUT" >/dev/null 2>&1 || true   # TABLE.md: add the result
exit "$status"
