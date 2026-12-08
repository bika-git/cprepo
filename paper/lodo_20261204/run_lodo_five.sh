#!/usr/bin/env bash
# run_lodo_five.sh: the five-arm leave-one-deck-out benchmark, to rerun on any machine (2026-12-07).
# run_lodo_seven.sh runs it with seven arms: these five plus amg_norule and pair_norule (below).
#
# Before: setup_bench_env.sh (repository root) builds build/opm-simulators/bin/flow from the pinned
# opm-simulators commit (dfe494fdd or later; the -waits arms need its OPM_CPR_ABORT_AFTER_FAILURE) and
# checks out decks/ (with Sleipner's grid unpacked).  Models: neural_models/lodo/ (committed).
#
# Arms (run_lodo.sh names; bench_neural_cpr.sh names in brackets):
#   amg       neural AMG model alone, with its after-failure rule            (neural-amg)
#   abort     neural abort model alone, from the first step                  (neural-abort)
#   abort_sw  abort model alone, waits for the run's first linear-solver failure (neural-abort-waits)
#   pair      AMG + abort from the first step                                (neural-amg+abort)
#   pair_sw   AMG + abort that waits                                         (neural-amg+abort-waits)
# Seed i = AMG pack p<i+1> + abort seed s<i>.  Model sets: all5 = trained on Norne, SPE9, SPE11A, SPE11B
# and Smeaheia; no<DECK> = the same without that deck.  A rotation deck runs with no<DECK> (UNSEEN) and
# all5 (SEEN); a test-only deck (Norne MSW, SPE10 MOD01-01, SPE10 MOD02-01, Sleipner) with all5 (UNSEEN).
#
# Per deck, quickest first (Sleipner last): Flow's default (DEFAULT_RUNS runs), then the arms for each
# seed and model set.  Runs that would repeat other runs exactly are left out.  If Flow's default run
# of the deck has no linear-solver failure, amg, abort_sw and pair_sw would repeat it (they act only
# after the run's first linear-solver failure, which then never comes): only pair runs.  abort then runs
# only for a seed and set whose pair run had a linear-solver failure; otherwise the AMG model never acted
# in it and abort = pair.  With the default's failures as on the machine of the paper, that is all five
# arms on SPE11A, SPE11B, SPE10 MOD02-01 and Norne MSW and pair alone on the other five decks:
# 27 default runs + 114 model runs a pass, about 6 h at 32 ranks x 2 threads (Sleipner 1 1/2 h of it).
# The no-rule arms of run_lodo_seven.sh,
#   amg_norule   AMG model alone, acting from the first step (no after-failure rule) (neural-amg-norule)
#   pair_norule  that AMG model + abort from the first step                    (neural-amg-norule+abort)
# act from the first step, so they run on every deck: 84 more model runs a pass (198 in all), about 3 h
# more a pass (Sleipner about 1 h of it).
# Five and seven arms share the output folder: a run of one reuses the finished runs of the other.
#
# Stable wall times (2026-12-08).  Iteration counts repeat exactly from run to run; wall times do not.
# With the launch of the recorded runs (mpirun --bind-to none) identical runs differed by 3-5 % in wall
# time within a night and each deck had one default run, whose error moved every arm of the deck.  So:
#   1. Pinned launch (PIN=1, see run_lodo.sh): identical runs agree within about 1 % (2 % on SPE9).
#   2. Flow's default runs DEFAULT_RUNS (3) times per deck and pass; the deck's default is their median.
#   3. The whole benchmark runs PASSES (2) times, pass 1 first, then pass 2, hours apart.  WALL.md
#      (wall_passes.py) gives every wall time as the mean of the passes and, next to each change, by how
#      much the passes differ: that difference is the timing error of the table.
#   4. A run must repeat its iteration counts in every pass; WALL.md lists a run that does not and
#      leaves it out of the means.
# Pinned and unpinned wall times must not be mixed (pinned runs are 6-23 % quicker, by a different
# amount on each deck): the script stops if OUT holds runs of another launch.
#
# Usage:
#   ./run_lodo_five.sh                                  all nine decks, two passes
#   DECK_LIST="spe9 spe11a" ./run_lodo_five.sh          some decks
#   DRY_RUN=1 ./run_lodo_five.sh                        print the plan only
#   nohup ./run_lodo_five.sh > five.out 2>&1 &          detached
#   PASSES=3 ./run_lodo_five.sh                         later: add a third pass to the same OUT
#   PIN=0 PASSES=1 DEFAULT_RUNS=1 ./run_lodo_five.sh    as the recorded runs of 7 Dec (unpinned, one pass)
# A rerun skips the runs that are done.  A file STOP in the output folder ends it before the next run.
#
# Environment: FLOW (flow binary), DECKS (decks folder), NPROCS (MPI ranks, 32), THREADS (threads per
# rank, 2), PIN (1 = pinned launch; 0 = mpirun --bind-to none), MPI_ARGS (mpirun flags given by hand;
# PIN is then ignored), PASSES (2), DEFAULT_RUNS (3), SEEDS ("0 1 2"), ARMS (a subset of
# "amg abort abort_sw pair pair_sw"; the other arms of run_lodo.sh also work), OUT (output folder, kept
# out of git; default runs_lodo_pinned_<host> here; for an unpinned launch runs_lodo_<host>, or
# runs_five_<host> if only that one exists from a run before 7 Dec 21:30), FLOW_LOCK (a lock file held
# during each run, for sharing the machine with other queues; a pinned run needs the machine to itself).
# Output: pass 1 in OUT, pass k > 1 in OUT/pass<k>, each with runs/ (one folder per run), TALLY.md
# (wall-time tally of the pass, rewritten after every run), summary.txt (one line per run), jobs.txt /
# jobs_done.txt (planned and finished runs), queue.log.  OUT/WALL.md: the wall times over all passes,
# rewritten after every pass (python3 wall_passes.py OUT rewrites it at any time).
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
D=${DECKS:-$R/decks}
SEEDS=${SEEDS:-0 1 2}
ARMS=${ARMS:-amg abort abort_sw pair pair_sw}
DEFAULT_RUNS=${DEFAULT_RUNS:-3}
PASSES=${PASSES:-2}
ALL_DECKS="spe9 spe10mod01 norne_msw norne smeaheia spe11a spe10mod02 spe11b sleipner"
DECK_LIST=${DECK_LIST:-$ALL_DECKS}
DRY_RUN=${DRY_RUN:-0}
QUEUE_LOG=/dev/null
die() { echo "ERROR: $*" >&2; exit 1; }
export FLOW DECKS=$D NPROCS=${NPROCS:-32} THREADS=${THREADS:-2} FLOW_LOCK=${FLOW_LOCK:-} PIN=${PIN:-1}
# The launch is settled once, here, so that every run of every pass gets the same.
if [[ -z "${MPI_ARGS+x}" ]]; then
    MPI_ARGS=$("$W/run_lodo.sh" launch) ||
        die "no pinned launch on this machine (reason above).  PIN=0 runs with mpirun --bind-to none (wall times then differ by several per cent between identical runs), or give the binding flags in MPI_ARGS"
fi
export MPI_ARGS
if [[ "$MPI_ARGS" == *"--bind-to core"* ]]; then LAUNCH=pinned; else LAUNCH=unpinned; fi
if [[ -z "${OUT:-}" ]]; then
    if [[ $LAUNCH == pinned ]]; then
        OUT=$W/runs_lodo_pinned_$(hostname -s)
    else
        OUT=$W/runs_lodo_$(hostname -s)
        [[ ! -d "$OUT" && -d "$W/runs_five_$(hostname -s)" ]] && OUT=$W/runs_five_$(hostname -s)   # older name
    fi
fi
[[ "$PASSES" =~ ^[1-9][0-9]*$ ]] || die "PASSES must be a whole number >= 1 (is '$PASSES')"
[[ "$DEFAULT_RUNS" =~ ^[1-9][0-9]*$ ]] || die "DEFAULT_RUNS must be a whole number >= 1 (is '$DEFAULT_RUNS')"
pass_dir() { if (( $1 == 1 )); then echo "$OUT"; else echo "$OUT/pass$1"; fi; }
use_pass() {   # the output files of pass $1
    P=$(pass_dir "$1")
    export RUNS_DIR=$P/runs JOBS_FILE=$P/jobs.txt JOBS_DONE=$P/jobs_done.txt TALLY=$P/TALLY.md QUEUE_LOG=$P/queue.log
}
# Arms that act only after the run's first linear-solver failure (= Flow's default on a deck without one).
WAITING="amg abort_sw pair_sw"
# Decks whose Flow default had linear-solver failures on the machine of the paper; used only to plan a
# deck whose default run has not finished (dry run, or a failed default run).
KNOWN_FAIL="spe11a spe11b spe10mod02 norne_msw"

log() { echo "$(date '+%F %T') $*" | tee -a "$QUEUE_LOG"; }
# (QUEUE_LOG is /dev/null in a dry run)
held_set() {   # the model set without the deck, for a rotation deck
    case "$1" in norne) echo noNORNE ;; spe9) echo noSPE9 ;; spe11a) echo noSPE11A ;;
                 spe11b) echo noSPE11B ;; smeaheia) echo noSMEAHEIA ;; *) echo "" ;; esac
}
run_dir() {   # as run_lodo.sh
    if [[ "$2" == default ]]; then
        if [[ "$3" == 0 ]]; then echo "$RUNS_DIR/${1}_flow_default"; else echo "$RUNS_DIR/${1}_flow_default_r$3"; fi
    else echo "$RUNS_DIR/${1}_${2}_s${3}_${4}"; fi
}
# linear-solver failures of a finished run (-1: no finished run)
linfail() {
    local dir=$1 dbg
    [[ "$(cat "$dir/exit_code" 2>/dev/null)" == 0 ]] || { echo -1; return; }
    dbg=$(ls "$dir"/*.DBG 2>/dev/null | head -1)
    grep "Caught Exception.*Convergence failure for linear solver" "$dbg" 2>/dev/null | grep -vc "neural abort policy"
}
# One launch, written two ways: the pinned run on cno-0008 of 8 Dec recorded "...numa:PE=2 --bind-to core
# --report-bindings, OMP_PLACES=cores OMP_PROC_BIND=close" for the binding this script gives as "...numa:pe=2
# --bind-to core" (same OMP settings; --report-bindings only prints the binding).
canon_launch() { sed -E 's/:PE=/:pe=/g; s/ --report-bindings//g; s/, OMP_PLACES=.*$//' <<<"$1"; }
same_launch() {   # the runs already in this pass's folder were launched as this run will be
    local f old new="$NPROCS ranks x $THREADS threads, mpirun $MPI_ARGS"
    f=$(ls "$RUNS_DIR"/*/run_info.txt 2>/dev/null | head -1)
    [[ -n "$f" ]] || return 0
    old=$(sed -n 's/^host: [^,]*, //p' "$f" | head -1)
    [[ "$(canon_launch "$old")" == "$(canon_launch "$new")" ]] ||
        die "$RUNS_DIR holds runs launched as '$old'; this run would be '$new'.  Wall times of different launches must not be mixed: choose another OUT, or set PIN / MPI_ARGS / NPROCS / THREADS as for those runs"
}
binary_knows() {   # the flow binary, or an OPM library it links, holds the text
    local f
    for f in "$FLOW" $(ldd "$FLOW" 2>/dev/null | grep -oE '/[^ ]*libopm[^ ]*' || true); do
        if LC_ALL=C grep -qaF "$1" "$f" 2>/dev/null; then return 0; fi
    done
    return 1
}

# ---- checks before the first run
[[ -x "$FLOW" ]] || die "flow binary not found: $FLOW (run setup_bench_env.sh, or set FLOW)"
for a in $ARMS; do
    case "$a" in amg|amg_norule|abort|abort_sw|pair|pair_sw|pair_norule|la|pair_la) ;; *) die "unknown arm $a" ;; esac
done
if [[ " $ARMS " == *_sw* ]] && ! binary_knows OPM_CPR_ABORT_AFTER_FAILURE; then
    die "the -waits arms (abort_sw, pair_sw) need OPM_CPR_ABORT_AFTER_FAILURE, which $FLOW does not know (opm-simulators before ce00bf81e?)"
fi
if [[ " $ARMS " == *" la "* || " $ARMS " == *" pair_la "* ]] && ! binary_knows OPM_CPR_LINABORT_MODEL; then
    die "the linear-solve abort arms need OPM_CPR_LINABORT_MODEL, which $FLOW does not know (opm-simulators before dfe494fdd?)"
fi
deck_path() {
    case "$1" in
        norne) echo "$D/norne/NORNE_ATW2013.DATA" ;; spe9) echo "$D/spe9/SPE9.DATA" ;;
        spe11a) echo "$D/spe11pyopm/SPE11A.DATA" ;; spe11b) echo "$D/spe11b/SPE11B.DATA" ;;
        smeaheia) echo "$D/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/Gassnova_simulation_model_FF_SMEAHEIA_21.DATA" ;;
        norne_msw) echo "$D/norne/NORNE_ATW2013_1A_MSW.DATA" ;; spe10mod01) echo "$D/spe10/SPE10-MOD01-01.DATA" ;;
        spe10mod02) echo "$D/spe10/SPE10-MOD02-01.DATA" ;; sleipner) echo "$D/sleipner/SLEIPNER_ORG.DATA" ;;
        *) die "unknown deck $1 (known: $ALL_DECKS)" ;;
    esac
}
for d in $DECK_LIST; do
    [[ " $ALL_DECKS " == *" $d "* ]] || die "unknown deck $d (known: $ALL_DECKS)"
    [[ -f "$(deck_path "$d")" ]] || die "deck not found: $(deck_path "$d") (run setup_bench_env.sh, or set DECKS)"
done
if [[ " $DECK_LIST " == *" sleipner "* && ! -f "$D/sleipner/Sleipner_Reference_Model_cleaned.grdecl" ]]; then
    die "Sleipner's grid is not unpacked: gunzip -k $D/sleipner/Sleipner_Reference_Model_cleaned.grdecl.gz"
fi
M=$R/neural_models/lodo
for d in $DECK_LIST; do
    for s in $(held_set "$d") all5; do
        for i in $SEEDS; do
            for f in "$M/amg/5in_lodo_${s}_p$((i + 1)).model" "$M/abort/cnv_lodo_${s}_s$i.model" \
                     $([[ " $ARMS " == *" la "* || " $ARMS " == *" pair_la "* ]] && echo "$M/linabort/lin_lodo_${s}_s$i.model"); do
                [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
            done
        done
    done
done
for ((p = 1; p <= PASSES; p++)); do use_pass "$p"; same_launch; done

plan() { grep -qxF "$*" "$JOBS_FILE" || echo "$*" >>"$JOBS_FILE"; }
job() {   # job <deck> <arm> <seed> [set]: one run (skipped if done)
    if [[ -e "$OUT/STOP" ]]; then log "STOP file: ends before '$*'"; exit 0; fi
    plan "$@"
    if (( DRY_RUN == 1 )); then echo "  would run: $*"; return; fi
    log "run: $*"
    "$W/run_lodo.sh" "$@" | tee -a "$QUEUE_LOG"
    grep -qxF "$*" "$JOBS_DONE" || echo "$*" >>"$JOBS_DONE"
}

for ((p = 1; p <= PASSES; p++)); do
use_pass "$p"
if (( DRY_RUN == 1 )); then JOBS_FILE=$(mktemp); QUEUE_LOG=/dev/null; else mkdir -p "$RUNS_DIR"; touch "$JOBS_FILE" "$JOBS_DONE"; fi
log "$(wc -w <<<"$ARMS")-arm leave-one-deck-out benchmark, pass $p of $PASSES: decks '$DECK_LIST', arms '$ARMS', seeds '$SEEDS', $DEFAULT_RUNS default runs per deck"
log "launch ($LAUNCH): $NPROCS ranks x $THREADS threads, mpirun $MPI_ARGS"
log "flow $FLOW ($(md5sum <"$FLOW" | cut -c1-32)), output $P"
for d in $DECK_LIST; do
    for ((k = 0; k < DEFAULT_RUNS; k++)); do job "$d" default "$k"; done
    lf=$(linfail "$(run_dir "$d" default 0)"); how="Flow's default has $lf linear-solver failures"
    if (( lf < 0 )); then
        if [[ " $KNOWN_FAIL " == *" $d "* ]]; then lf=1; how="planned from the machine of the paper: default with linear-solver failures"
        else lf=0; fi
        (( DRY_RUN == 1 )) || log "WARNING: $d: Flow's default run did not finish; planned as on the machine of the paper"
    fi
    sets="$(held_set "$d") all5"
    if (( lf > 0 )); then
        arms=$ARMS
        log "$d: $how: arms $arms"
    else
        arms=
        for a in $ARMS; do [[ " $WAITING abort " == *" $a "* ]] || arms+="${arms:+ }$a"; done
        log "$d: Flow's default has no linear-solver failure: arms ${arms:-none} (amg, abort_sw, pair_sw = default; abort only where pair has a linear-solver failure)"
    fi
    for i in $SEEDS; do for s in $sets; do for a in $arms; do plan "$d" "$a" "$i" "$s"; done; done; done
    for i in $SEEDS; do
        for s in $sets; do
            for a in $arms; do
                job "$d" "$a" "$i" "$s"
                # on a deck without failures, abort repeats pair unless pair met a linear-solver failure
                if (( lf == 0 )) && [[ "$a" == pair && " $ARMS " == *" abort "* ]] && (( DRY_RUN == 0 )); then
                    if (( $(linfail "$(run_dir "$d" pair "$i" "$s")") > 0 )); then
                        log "$d pair seed $i $s had a linear-solver failure: abort runs too"
                        job "$d" abort "$i" "$s"
                    fi
                fi
            done
        done
    done
done
(( DRY_RUN == 1 )) && { echo "planned runs: $(grep -c . "$JOBS_FILE") a pass, passes: $PASSES (list of a pass: $JOBS_FILE)"; exit 0; }
"$W/run_lodo.sh" summary >"$P/summary.txt"
python3 "$W/live_tally.py" || true
python3 "$W/wall_passes.py" "$OUT" || log "WARNING: wall_passes.py failed; $OUT/WALL.md is not up to date"
log "pass $p of $PASSES done: $(grep -c . "$JOBS_DONE") runs; tally of the pass $TALLY, one line per run $P/summary.txt, wall times over the passes $OUT/WALL.md"
done
