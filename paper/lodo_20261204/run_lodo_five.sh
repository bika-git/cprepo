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
# Launch (8 Dec): pinned (PIN=1, the default here; see run_lodo.sh): every rank on cores of its own,
# NUMA-locally.  Same iteration counts as the unpinned launch of the runs before 8 Dec, wall about 6-23 %
# lower and repeatable to about 1 %, so Flow's default runs DEFAULT_RUNS = 3 times.  The launch is
# recorded in OUT/launch.txt; a folder is never continued with another launch (pinned and unpinned walls
# must not be mixed).  PIN=0 = the old --bind-to none.
#
# Per deck, quickest first (Sleipner last): Flow's default (DEFAULT_RUNS runs), then the arms for each
# seed and model set.  Runs that would repeat other runs exactly are left out.  If Flow's default run
# of the deck has no linear-solver failure, amg, abort_sw and pair_sw would repeat it (they act only
# after the run's first linear-solver failure, which then never comes): only pair runs.  abort then runs
# only for a seed and set whose pair run had a linear-solver failure; otherwise the AMG model never acted
# in it and abort = pair.  With the default's failures as on the machine of the paper, that is all five
# arms on SPE11A, SPE11B, SPE10 MOD02-01 and Norne MSW and pair alone on the other five decks:
# 27 default runs + 114 model runs, about 5 1/2 h at 32 ranks x 2 threads (Sleipner about 1 h of it).
# The no-rule arms of run_lodo_seven.sh,
#   amg_norule   AMG model alone, acting from the first step (no after-failure rule) (neural-amg-norule)
#   pair_norule  that AMG model + abort from the first step                    (neural-amg-norule+abort)
# act from the first step, so they run on every deck: 84 more model runs (198 in all), about 3 h more (Sleipner about 1 h of it).
# Five and seven arms share the output folder: a run of one reuses the finished runs of the other.
# The single-model arms of run_lodo_selector.sh (9 Dec; selector/README.md),
#   tuned_3of3   the tuned AMG setting (damping 1.3, coarsen target 1200) + three-of-three neural abort model
#   guard_3of3   grid-size guard + three-of-three abort model
#   sel_3of3     neural AMG model with a learned fallback ("revised selector") + three-of-three abort model
# have one model file per set and no seeds: one run per deck and set, on every deck, for the sets whose AMG
# model file exists (guard_3of3 and sel_3of3: all5, and the hold-out sets of SPE11A and SPE11B).  36 more
# runs, about 1 h 25 min (Sleipner 35 min of it).  With one of them in ARMS, selector/table.py writes
# OUT/SELECTOR_TABLE.md at the end.  run_revised_selector.sh runs sel_3of3 alone, without default runs
# (11 runs, about 26 min), and keeps the other columns of that table as recorded.
# seed0_3of3 ("pure neural": the Seed 0 AMG model at every rebuild + three-of-three abort; every set) is a
# fourth single-model arm, run by bench_neural_cpr_table.sh (repository root).  Without pair in ARMS,
# abort runs on every deck (with pair, a deck without linear-solver failures plans it as above).
#
# Usage:
#   ./run_lodo_five.sh                                  all nine decks
#   DECK_LIST="spe9 spe11a" ./run_lodo_five.sh          some decks
#   DRY_RUN=1 ./run_lodo_five.sh                        print the plan only
#   nohup ./run_lodo_five.sh > five.out 2>&1 &          detached
# A rerun skips the runs that are done.  A file STOP in the output folder ends it before the next run.
#
# Environment: FLOW (flow binary), DECKS (decks folder), NPROCS (MPI ranks, 32), THREADS (threads per
# rank, 2), PIN (1 = pinned launch, default; 0 = --bind-to none), MPI_ARGS (mpirun flags, replace the
# launch PIN chooses), SEEDS ("0 1 2"), ARMS (a subset of "amg abort abort_sw pair pair_sw"; the other
# arms of run_lodo.sh also work; the single-model arms ignore SEEDS), DEFAULT_RUNS (3; 0 = none),
# OUT (output folder, default runs_lodo_pinned_<host> here; unpinned: runs_lodo_<host>, or
# runs_five_<host> if only that one exists from a run before 7 Dec 21:30; kept out of git), FLOW_LOCK (a lock file held
# during each run, for sharing the machine with other queues).
# Output in OUT: runs/ (one folder per run), TALLY.md (wall-time tally, rewritten after every run),
# summary.txt (one line per run), jobs.txt / jobs_done.txt (planned and finished runs), queue.log.
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$W/../.." && pwd)
FLOW=${FLOW:-$R/build/opm-simulators/bin/flow}
D=${DECKS:-$R/decks}
SEEDS=${SEEDS:-0 1 2}
ARMS=${ARMS:-amg abort abort_sw pair pair_sw}
DEFAULT_RUNS=${DEFAULT_RUNS:-3}
export PIN=${PIN:-1}
if [[ "$PIN" == 1 && -z "${MPI_ARGS+x}" ]]; then   # as run_lodo.sh sets them, here for the log
    export OMP_PLACES=${OMP_PLACES:-cores} OMP_PROC_BIND=${OMP_PROC_BIND:-close}
fi
if [[ -z "${OUT:-}" ]]; then
    if [[ "$PIN" == 1 && -z "${MPI_ARGS+x}" ]]; then
        OUT=$W/runs_lodo_pinned_$(hostname -s)
    else
        OUT=$W/runs_lodo_$(hostname -s)
        [[ ! -d "$OUT" && -d "$W/runs_five_$(hostname -s)" ]] && OUT=$W/runs_five_$(hostname -s)   # older name
    fi
fi
ALL_DECKS="spe9 spe10mod01 norne_msw norne smeaheia spe11a spe10mod02 spe11b sleipner"
DECK_LIST=${DECK_LIST:-$ALL_DECKS}
DRY_RUN=${DRY_RUN:-0}
export FLOW DECKS=$D NPROCS=${NPROCS:-32} THREADS=${THREADS:-2} FLOW_LOCK=${FLOW_LOCK:-}
[[ -n "${MPI_ARGS+x}" ]] && export MPI_ARGS
export RUNS_DIR=$OUT/runs JOBS_FILE=$OUT/jobs.txt JOBS_DONE=$OUT/jobs_done.txt TALLY=$OUT/TALLY.md QUEUE_LOG=$OUT/queue.log
# Arms that act only after the run's first linear-solver failure (= Flow's default on a deck without one).
WAITING="amg abort_sw pair_sw"
# Arms with one model file per set and no seeds; the other arms of ARMS run per seed.
SINGLE_ALL="tuned_3of3 guard_3of3 sel_3of3 seed0_3of3"
SINGLE=; SEEDED=
for a in $ARMS; do
    if [[ " $SINGLE_ALL " == *" $a "* ]]; then SINGLE+="${SINGLE:+ }$a"; else SEEDED+="${SEEDED:+ }$a"; fi
done
# Decks whose Flow default had linear-solver failures on the machine of the paper; used only to plan a
# deck whose default run has not finished (dry run, or a failed default run).
KNOWN_FAIL="spe11a spe11b spe10mod02 norne_msw"

log() { echo "$(date '+%F %T') $*" | tee -a "$QUEUE_LOG"; }
# (QUEUE_LOG is /dev/null in a dry run)
die() { echo "ERROR: $*" >&2; exit 1; }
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
binary_knows() {   # the flow binary, or an OPM library it links, holds the text
    local f
    for f in "$FLOW" $({ ldd "$FLOW" || otool -L "$FLOW"; } 2>/dev/null | grep -oE '/[^ ]*libopm[^ ]*' || true); do
        if LC_ALL=C grep -qaF "$1" "$f" 2>/dev/null; then return 0; fi
    done
    return 1
}

# ---- checks before the first run
[[ -x "$FLOW" ]] || die "flow binary not found: $FLOW (run setup_bench_env.sh, or set FLOW)"
for a in $ARMS; do
    case "$a" in amg|amg_norule|abort|abort_sw|pair|pair_sw|pair_norule|la|pair_la|tuned_3of3|guard_3of3|sel_3of3|seed0_3of3) ;;
                 *) die "unknown arm $a" ;; esac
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
        for i in $([[ -n "$SEEDED" ]] && echo "$SEEDS"); do
            for f in "$M/amg/5in_lodo_${s}_p$((i + 1)).model" "$M/abort/cnv_lodo_${s}_s$i.model" \
                     $([[ " $ARMS " == *" la "* || " $ARMS " == *" pair_la "* ]] && echo "$M/linabort/lin_lodo_${s}_s$i.model"); do
                [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
            done
        done
        if [[ -n "$SINGLE" ]]; then
            f=$M/abort/cnv_lodo_${s}_unanimous.model
            [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
        fi
    done
done
for a in $SINGLE; do   # every single-model arm has its all5 model; hold-out models where they exist
    f=$("$W/run_lodo.sh" __one_model__ "$a" all5) || die "no launch for this machine (see the message above)"
    [[ -s "$f" && -s "$f.meta" ]] || die "model missing: $f"
done
single_has() {   # single_has <arm> <set>: the arm's AMG model file of the set exists
    local f
    f=$("$W/run_lodo.sh" __one_model__ "$1" "$2")
    [[ -s "$f" && -s "$f.meta" ]]
}

# ---- launch: one per output folder
LAUNCH=$("$W/run_lodo.sh" __launch__) || die "no launch for this machine (see the message above)"
if [[ -f "$OUT/launch.txt" ]]; then
    [[ "$(cat "$OUT/launch.txt")" == "$LAUNCH" ]] ||
        die "$OUT holds runs launched with '$(cat "$OUT/launch.txt")', not '$LAUNCH': use another OUT (or the same PIN / MPI_ARGS)"
elif compgen -G "$RUNS_DIR/*/exit_code" >/dev/null; then
    [[ "$LAUNCH" == "--bind-to none" ]] ||
        die "$OUT holds runs from before 8 Dec, launched with --bind-to none, not '$LAUNCH': use another OUT (or PIN=0)"
fi
if (( DRY_RUN == 1 )); then JOBS_FILE=$(mktemp "${TMPDIR:-/tmp}/lodo_plan.XXXXXX"); QUEUE_LOG=/dev/null
else mkdir -p "$RUNS_DIR"; touch "$JOBS_FILE" "$JOBS_DONE"; echo "$LAUNCH" >"$OUT/launch.txt"; fi
plan() { grep -qxF "$*" "$JOBS_FILE" || echo "$*" >>"$JOBS_FILE"; }
job() {   # job <deck> <arm> <seed> [set]: one run (skipped if done)
    if [[ -e "$OUT/STOP" ]]; then log "STOP file: ends before '$*'"; exit 0; fi
    plan "$@"
    if (( DRY_RUN == 1 )); then echo "  would run: $*"; return; fi
    log "run: $*"
    "$W/run_lodo.sh" "$@" | tee -a "$QUEUE_LOG"
    grep -qxF "$*" "$JOBS_DONE" || echo "$*" >>"$JOBS_DONE"
}

log "$(set -- $ARMS; echo $#)-arm leave-one-deck-out benchmark: decks '$DECK_LIST', arms '$ARMS', seeds '$SEEDS', $NPROCS ranks x $THREADS threads"
log "flow $FLOW ($({ md5sum <"$FLOW" || md5 -q <"$FLOW"; } 2>/dev/null | cut -c1-32)), output $OUT"
log "launch: mpirun $LAUNCH -np $NPROCS, $THREADS threads per rank${OMP_PLACES:+, OMP_PLACES=$OMP_PLACES OMP_PROC_BIND=${OMP_PROC_BIND:-}}"

for d in $DECK_LIST; do
    for ((k = 0; k < DEFAULT_RUNS; k++)); do job "$d" default "$k"; done
    lf=$(linfail "$(run_dir "$d" default 0)"); how="Flow's default has $lf linear-solver failures"
    if (( lf < 0 )); then
        if [[ " $KNOWN_FAIL " == *" $d "* ]]; then lf=1; how="planned from the machine of the paper: default with linear-solver failures"
        else lf=0; fi
        (( DRY_RUN == 1 )) || [[ -z "$SEEDED" ]] ||
            log "WARNING: $d: Flow's default run did not finish; planned as on the machine of the paper"
    fi
    sets="$(held_set "$d") all5"
    if [[ -z "$SEEDED" ]]; then   # single-model arms only: they act from the first step on every deck
        arms=
        log "$d: arms $SINGLE"
    elif (( lf > 0 )); then
        arms=$SEEDED
        log "$d: $how: arms $arms"
    else
        arms=
        # abort repeats pair there unless pair meets a linear-solver failure; without pair in ARMS it runs
        skip=$WAITING; [[ " $ARMS " == *" pair "* ]] && skip+=" abort"
        for a in $SEEDED; do [[ " $skip " == *" $a "* ]] || arms+="${arms:+ }$a"; done
        log "$d: Flow's default has no linear-solver failure: arms ${arms:-none} (amg, abort_sw, pair_sw = default; abort only where pair has a linear-solver failure, if pair runs)"
    fi
    for i in $SEEDS; do for s in $sets; do for a in $arms; do plan "$d" "$a" "$i" "$s"; done; done; done
    for s in $sets; do for a in $SINGLE; do if single_has "$a" "$s"; then plan "$d" "$a" 0 "$s"; fi; done; done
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
    for s in $sets; do   # the single-model arms: one run per set, where the arm has a model of the set
        for a in $SINGLE; do
            if single_has "$a" "$s"; then job "$d" "$a" 0 "$s"; fi
        done
    done
done
(( DRY_RUN == 1 )) && { echo "planned runs: $(grep -c . "$JOBS_FILE") (list: $JOBS_FILE)"; exit 0; }
"$W/run_lodo.sh" summary >"$OUT/summary.txt"
python3 "$W/live_tally.py" || true
if [[ -n "$SINGLE" ]]; then
    python3 "$W/selector/table.py" "$OUT" >"$OUT/SELECTOR_TABLE.md.new" && mv "$OUT/SELECTOR_TABLE.md.new" "$OUT/SELECTOR_TABLE.md" &&
        log "selector table: $OUT/SELECTOR_TABLE.md"
fi
log "done: $(grep -c . "$JOBS_DONE") runs; tally $TALLY, one line per run $OUT/summary.txt"
