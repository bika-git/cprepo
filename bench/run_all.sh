#!/usr/bin/env bash
# run_all.sh: the Flow runs of the neural CPR table, one after the other, and the table.
# bench_neural_cpr_table.sh (the decks of the paper) and compare_neural_cpr.sh (a deck of your own) call it.
#
# Per deck of DECK_LIST, in that order:
#   1. Flow's default, DEFAULT_RUNS times;
#   2. for each seed of SEEDS and each model set of the deck: the arms amg and abort;
#   3. for each model set of the deck: the arms pure_neural, neural_choice and neural_choice_default_fallback
#      (one model per set, no seeds), where the set has the arm's model (both Neural choice arms: all5,
#      noSPE11A, noSPE11B).
# Model sets of a deck (bench/decks.txt): a training deck runs with the set trained without it (unseen)
# and with all5 (seen); a deck in no training set runs with all5.  The arms, their model files and Flow's
# settings: bench/run_one.sh.
#
# Environment:
#   DECK_LIST     keys of bench/decks.txt, in run order (default: every deck of the table, in its order)
#   ARMS          a subset of "amg abort pure_neural neural_choice neural_choice_default_fallback" (default:
#                 all five)
#   SEEDS         seeds of amg and abort (default "0 1 2")
#   DEFAULT_RUNS  runs of Flow's default per deck (default 3; 0 = none)
#   OUT           output folder (default tmp/neural_cpr_table_<host>)
#   DRY_RUN=1     check everything, print the plan, run nothing
#   PRINT_ALL=1   print the whole TABLE.md at the end, not only the table
#   VERBOSE=1     also print every run's iterations, failed attempts and AMG picks (default: one
#                 line per run: status, deck, arm, time)
#   JOB_LIST      a file with the runs to make, one per line, as bench/run_one.sh takes them ("<deck> <arm>
#                 [<set or setting> [<seed or set>]]"), in run order; in place of DECK_LIST, ARMS, SEEDS and
#                 DEFAULT_RUNS (bench_spe11_tables.sh uses it)
#   TABLE_PY      the table script (default bench/table.py; bench_spe11_tables.sh: bench/spe11_tables.py)
#   FLOW, DECKS, MODELS, NPROCS, THREADS, PIN, MPI_ARGS, DECKS_TABLE, FLOW_LOCK, WAIT_QUIET: bench/run_one.sh
#   and bench/launch.sh
# In OUT: runs/ (one folder per run), TABLE.md (the table and every run, rewritten when a run starts and
# when it ends), jobs.txt (the planned runs), queue.log, launch.txt (the launch; a folder holds one launch
# only: wall times and iteration counts of different launches are not mixed).
# A rerun skips the runs that are done.  A file STOP in OUT ends the queue before the next run.
set -u
BENCH_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$BENCH_DIR/.." && pwd)
. "$BENCH_DIR/launch.sh"
export FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
export DECKS=${DECKS:-$R/decks}
export MODELS=${MODELS:-$R/models}
[[ -n "${DECKS_TABLE:-}" ]] && export DECKS_TABLE
ALL_ARMS="amg abort pure_neural neural_choice neural_choice_default_fallback"
SINGLE_ARMS="pure_neural neural_choice neural_choice_default_fallback"   # one model per set, no seeds
ARMS=${ARMS:-$ALL_ARMS}
SEEDS=${SEEDS:-0 1 2}
DEFAULT_RUNS=${DEFAULT_RUNS:-3}
DECK_LIST=${DECK_LIST:-$(deck_keys | tr '\n' ' ')}
OUT=${OUT:-$R/tmp/neural_cpr_table_$(hostname -s)}
[[ "$OUT" == /* ]] || OUT=$PWD/$OUT
DRY_RUN=${DRY_RUN:-0}
export RUNS_DIR=$OUT/runs FLOW_LOCK=${FLOW_LOCK:-}
JOBS_FILE=$OUT/jobs.txt
QUEUE_LOG=$OUT/queue.log
M=$MODELS
JOB_LIST=${JOB_LIST:-}
export TABLE_PY=${TABLE_PY:-$BENCH_DIR/table.py}
LISTED=()   # the runs of JOB_LIST
if [[ -n "$JOB_LIST" ]]; then
    [[ -s "$JOB_LIST" ]] || { echo "ERROR: JOB_LIST: no such file, or empty: $JOB_LIST" >&2; exit 1; }
    while IFS= read -r line; do [[ -n "${line// /}" ]] && LISTED+=("$line"); done <"$JOB_LIST"
    DECK_LIST=$(for j in "${LISTED[@]}"; do echo "${j%% *}"; done | awk '!seen[$0]++' | tr '\n' ' ')
fi

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "$(date '+%F %T') $*" | tee -a "$QUEUE_LOG"; }
sets_of() {   # the model sets a deck runs with
    local held; held=$(deck_field "$1" 3)
    if [[ -n "$held" && "$held" != - ]]; then echo "$held all5"; else echo all5; fi
}
has_arm() { [[ " $ARMS " == *" $1 "* ]]; }
single_model() {   # the AMG model file of a one-model-per-set arm
    case "$1" in
        pure_neural)                    echo "$M/amg/5in_lodo_$2_p1.model" ;;
        neural_choice)                  echo "$M/amg/learned_reliability_$2.model" ;;
        neural_choice_default_fallback) echo "$M/amg/learned_reliability_default_fallback_$2.model" ;;
    esac
}

# ---- checks before the first run
[[ -x "$FLOW" ]] || die "flow binary not found: $FLOW (run setup_bench_env.sh, or set FLOW)"
if [[ -z "$JOB_LIST" ]]; then
    for a in $ARMS; do [[ " $ALL_ARMS " == *" $a "* ]] || die "unknown arm $a (known: $ALL_ARMS)"; done
    [[ "$DEFAULT_RUNS" =~ ^[0-9]+$ ]] || die "DEFAULT_RUNS must be a number"
    for i in $SEEDS; do [[ "$i" =~ ^[0-9]+$ ]] || die "SEEDS must be numbers (0, 1, 2)"; done
fi
for d in $DECK_LIST; do
    f=$(deck_field "$d" 4)
    [[ -n "$f" ]] || die "unknown deck $d (known: $(deck_keys | tr '\n' ' '))"
    [[ "$f" == /* ]] || f=$DECKS/$f
    [[ -f "$f" ]] || die "deck not found: $f (run setup_bench_env.sh, or set DECKS)"
    if [[ "$d" == sleipner && ! -f "$(dirname "$f")/Sleipner_Reference_Model_cleaned.grdecl" ]]; then
        die "Sleipner's grid is not unpacked: gunzip -k $(dirname "$f")/Sleipner_Reference_Model_cleaned.grdecl.gz"
    fi
    [[ -z "$JOB_LIST" ]] || continue
    for s in $(sets_of "$d"); do
        for i in $SEEDS; do
            if has_arm amg; then f=$M/amg/5in_lodo_${s}_p$((i + 1)).model; [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"; fi
            if has_arm abort; then f=$M/abort/cnv_lodo_${s}_s$i.model; [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"; fi
        done
        if has_arm pure_neural || has_arm neural_choice || has_arm neural_choice_default_fallback; then
            f=$M/abort/cnv_lodo_${s}_unanimous.model; [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
        fi
    done
done
for j in ${LISTED[@]+"${LISTED[@]}"}; do   # JOB_LIST: the deck, arm and model files of every run
    # shellcheck disable=SC2086
    msg=$(CHECK_ONLY=1 "$BENCH_DIR/run_one.sh" $j 2>&1) || die "JOB_LIST run '$j': $msg"
done
for a in $SINGLE_ARMS; do   # the all5 model must be there; hold-out models where they exist
    [[ -z "$JOB_LIST" ]] || break
    has_arm "$a" || continue
    f=$(single_model "$a" all5); [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
    for d in $DECK_LIST; do
        for s in $(sets_of "$d"); do
            f=$(single_model "$a" "$s"); [[ ! -s "$f" || -s "$f.meta" ]] || die "model without its .meta file: $f"
        done
    done
done

# ---- the launch: one per output folder
fit_launch || exit 1
export NPROCS THREADS PIN
[[ -n "${MPI_ARGS+x}" ]] && export MPI_ARGS
if [[ "$PIN" == 1 && -z "${MPI_ARGS+x}" ]]; then   # as bench/run_one.sh sets them, here for the log
    export OMP_PLACES=${OMP_PLACES:-cores} OMP_PROC_BIND=${OMP_PROC_BIND:-close}
fi
FLAGS=$(launch_flags) || die "no launch for this machine (see the message above)"
if (( NPROCS > 1 )); then LAUNCH="$NPROCS ranks x $THREADS threads, mpirun $FLAGS"
else LAUNCH="1 process x $THREADS threads, without mpirun"; fi
say_launch "$(basename "$0")"
if [[ -f "$OUT/launch.txt" && "$(cat "$OUT/launch.txt")" != "$LAUNCH" ]]; then
    die "$OUT holds runs launched with '$(cat "$OUT/launch.txt")', not '$LAUNCH': use another OUT, or set NPROCS, THREADS, PIN or MPI_ARGS to that launch"
fi
if (( DRY_RUN == 1 )); then
    JOBS_FILE=$(mktemp "${TMPDIR:-/tmp}/neural_cpr_plan.XXXXXX"); QUEUE_LOG=/dev/null
else
    mkdir -p "$RUNS_DIR" || die "cannot create $RUNS_DIR"
    touch "$JOBS_FILE"; echo "$LAUNCH" >"$OUT/launch.txt"
fi

plan() { grep -qxF "$*" "$JOBS_FILE" || echo "$*" >>"$JOBS_FILE"; }
N=0 TOTAL=0
count() { TOTAL=$((TOTAL + 1)); }
mmss() { printf '%d:%02d' $(($1 / 60)) $(($1 % 60)); }
wall_of() {   # setup + simulation time of a finished run, from its flow.log
    awk '/Setup time:/ && s == "" { s = $3 } /Simulation time:/ && t == "" { t = $3 }
         END { if (t != "") printf "%.1f s", s + t }' "$1/flow.log" 2>/dev/null
}
setting_words() { local x=${1#pd}; echo "${x%_ct*}/${x#*_ct}"; }   # pd1.3_ct1200 -> 1.3/1200
what_of() {   # "deck: <deck>  arm: <arm>" of a run, for the screen
    local d=$1 a=$2 s=${3:-} i=${4:-} w held set=${3:-}
    case "$a" in
        default)       w="Flow default, run $(( ${s:-0} + 1 ))"; set= ;;
        amg)           w="AMG" ;;
        pure_neural)   w="pure neural" ;;
        neural_choice) w="neural choice" ;;
        neural_choice_default_fallback) w="neural choice, default fallback" ;;
        amg_after_failure)             w="AMG after a failure" ;;
        abort_after_failure)           w="abort after a failure" ;;
        abort_unanimous)               w="abort 3/3" ;;
        abort_unanimous_after_failure) w="abort 3/3 after a failure" ;;
        abort_majority)                w="abort 2 of 3" ;;
        fixed)         w="fixed AMG $(setting_words "$s")"; set= ;;
        fixed_abort)   w="fixed AMG $(setting_words "$s") + abort 3/3"; set=$i; i= ;;
        plain)         w="plain Flow $(setting_words "$s")"; set= ;;
        *)             w=$a ;;
    esac
    if [[ -n "$set" ]]; then
        held=$(deck_field "$d" 3)
        if [[ "$set" != all5 ]]; then w+=", unseen"
        elif [[ -n "$held" && "$held" != - ]]; then w+=", seen"
        else w+=", test deck"; fi
    fi
    if [[ -n "$i" ]]; then w+=", seed $i"; fi
    printf 'deck: %-11s arm: %-42s' "$d" "$w"
}
# The screen: one line per run, "[n/total]  <status>  deck: <deck>  arm: <arm>  <time>", the status
# (starting, waiting, running, done, FAILED) updated in place on a terminal.  The details of each run
# (iterations, failed attempts, AMG picks) go to queue.log and TABLE.md; VERBOSE=1 prints them here too.
job() {   # job <deck> <arm> [<set> [<seed>]]: one run (skipped if done)
    if [[ -e "$OUT/STOP" ]]; then log "STOP file: ends before '$*'"; exit 0; fi
    N=$((N + 1))
    if (( DRY_RUN == 1 )); then echo "  would run: $*"; return; fi
    if [[ "${VERBOSE:-0}" == 1 ]]; then
        log "run: $*"
        "$BENCH_DIR/run_one.sh" "$@" 2>&1 | tee -a "$QUEUE_LOG"
        return
    fi
    local name dir head what st=0 ticker= over note=
    name=$("$BENCH_DIR/run_one.sh" __name__ "$@")
    dir=$RUNS_DIR/$name
    head=$(printf '[%3d/%d]' "$N" "$TOTAL")
    what=$(what_of "$@")
    if [[ -f "$dir/exit_code" && "$(cat "$dir/exit_code")" == 0 ]]; then
        printf '%s  %-8s %s %s (earlier)\n' "$head" done "$what" "$(wall_of "$dir")"; return
    fi
    echo "$(date '+%F %T') run: $*" >>"$QUEUE_LOG"
    if [[ -t 1 ]]; then   # a terminal: the status updated in place every 5 s
        (   t0= w0=$SECONDS
            while kill -0 $$ 2>/dev/null; do   # ends with the queue
                if [[ -e "$dir/.running" ]]; then
                    [[ -n "$t0" ]] || t0=$SECONDS
                    printf '\r%s  %-8s %s %-12s' "$head" running "$what" "$(mmss $((SECONDS - t0)))"
                elif [[ -n "$t0" ]]; then printf '\r%s  %-8s %s %-12s' "$head" running "$what" ""
                elif (( SECONDS - w0 < 15 )); then printf '\r%s  %-8s %s %-12s' "$head" starting "$what" ""
                else printf '\r%s  %-8s %s %-12s' "$head" waiting "$what" "$(mmss $((SECONDS - w0)))"
                fi
                sleep 5
            done ) &
        ticker=$!
    else
        printf '%s  %-8s %s\n' "$head" running "$what"
    fi
    "$BENCH_DIR/run_one.sh" "$@" >>"$QUEUE_LOG" 2>&1 || st=$?
    if [[ -n "$ticker" ]]; then kill "$ticker" 2>/dev/null; wait "$ticker" 2>/dev/null; printf '\r'; fi
    if (( st == 0 )); then
        over=$(cat "$dir/max_flow_procs" 2>/dev/null)
        if [[ -n "$over" ]] && (( over > NPROCS )); then note=" (another Flow run alongside)"; fi
        printf '%s  %-8s %s %-12s\n' "$head" done "$what" "$(wall_of "$dir")$note"
    else
        printf '%s  %-8s %s %s\n' "$head" FAILED "$what" "exit $st, see runs/$name/flow.log"
    fi
}
jobs_of() {   # the runs of a deck, in order: calls "$1" (plan or job) for each
    local fn=$1 d=$2 k i s a
    for ((k = 0; k < DEFAULT_RUNS; k++)); do "$fn" "$d" default "$k"; done
    for i in $SEEDS; do
        for s in $(sets_of "$d"); do
            for a in amg abort; do
                if has_arm "$a"; then "$fn" "$d" "$a" "$s" "$i"; fi
            done
        done
    done
    for s in $(sets_of "$d"); do
        for a in $SINGLE_ARMS; do
            if has_arm "$a" && [[ -s "$(single_model "$a" "$s")" ]]; then "$fn" "$d" "$a" "$s"; fi
        done
    done
}

if [[ -n "$JOB_LIST" ]]; then log "neural CPR runs: ${#LISTED[@]} runs listed in $JOB_LIST (decks $DECK_LIST)"
else log "neural CPR table: decks '$DECK_LIST', arms '$ARMS', seeds '$SEEDS', $DEFAULT_RUNS default run$( (( DEFAULT_RUNS == 1 )) || echo s) per deck"; fi
log "flow $FLOW ($({ md5sum <"$FLOW" || md5 -q <"$FLOW"; } 2>/dev/null | cut -c1-32)), models $MODELS, output $OUT"
log "launch: $LAUNCH${OMP_PLACES:+, OMP_PLACES=$OMP_PLACES OMP_PROC_BIND=${OMP_PROC_BIND:-}}"
# shellcheck disable=SC2086
if [[ -n "$JOB_LIST" ]]; then   # the whole plan first: TABLE.md counts against it
    for j in "${LISTED[@]}"; do plan $j; count; done
else
    for d in $DECK_LIST; do jobs_of plan "$d"; jobs_of count "$d"; done
fi
(( DRY_RUN == 1 )) || log "$TOTAL runs, one line each (details of every run: $QUEUE_LOG; the table: $OUT/TABLE.md)"
# shellcheck disable=SC2086
if [[ -n "$JOB_LIST" ]]; then for j in "${LISTED[@]}"; do job $j; done
else for d in $DECK_LIST; do jobs_of job "$d"; done; fi
if (( DRY_RUN == 1 )); then
    echo "planned runs: $(grep -c . "$JOBS_FILE")"; rm -f "$JOBS_FILE"; exit 0
fi
python3 "$TABLE_PY" "$OUT" "$([[ "${PRINT_ALL:-0}" == 1 ]] && echo --print-all || echo --print)" || die "the runs are done, but $TABLE_PY failed (python3?): rerun it with $OUT"
log "done: table and every run in $OUT/TABLE.md"
