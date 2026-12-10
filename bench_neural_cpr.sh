#!/usr/bin/env bash
# bench_neural_cpr.sh — benchmark the neural CPR models against Flow's default.
#
# On each deck it runs Flow's default (neural code switched off with
# OPM_NEURAL_CPR_DISABLE=1, i.e. upstream Flow's solver) and these arms:
#   neural-amg               neural AMG model: picks the prolongation damping and the
#                            coarsening target of the pressure AMG at each CPR setup
#                            rebuild.  It keeps Flow's values until the run's first
#                            linear-solver failure (the after-failure rule).
#   neural-amg-norule        the same model without the rule: it acts from the first step
#   neural-abort             neural abort model: gives up early on a time-step attempt
#                            that is likely to be cut anyway; it may act from the first step
#   neural-abort-waits       neural-abort, waiting for the run's first linear-solver
#                            failure before it gives up on any attempt
#                            (OPM_CPR_ABORT_AFTER_FAILURE=1, opm-simulators ce00bf81e and later)
#   neural-amg+abort         neural-amg and neural-abort together (the abort model may act
#                            from the first step)
#   neural-amg+abort-waits   neural-amg and neural-abort-waits together
#   neural-amg-norule+abort  neural-amg-norule and neural-abort together
#   neural-linsolve-abort    neural linear-solve abort: ends a linear solve that it expects
#                            to miss the tolerance at the iteration cap, and Flow cuts the
#                            time step as it does at the cap (OPM_CPR_LINABORT_*,
#                            opm-simulators dfe494fdd and later).  The cap, the tolerances
#                            and the step control are unchanged.
#   neural-amg+abort+linsolve-abort   neural-amg+abort and neural-linsolve-abort together
# The arms after neural-amg-norule+abort, and neural-abort-waits, are the arms abort_sw,
# pair_sw, la and pair_la of paper/paper_decks_20261203/run_models.sh (without its
# residual log).  The script stops before the first run if the flow binary does not
# know their switches.
#
# Seen and unseen.  SEEN = the deck is in the training data of the main models
# (models/README.md): Norne, Drogon HIST, SPE9, SPE11A, SPE11B and Smeaheia (its
# training runs come from the older code).  UNSEEN = it is in no training set:
# Norne MSW, SPE10 MOD01-01, SPE10 MOD02-01 and Sleipner.  SPE11A and SPE11B are
# run a second time with the hold-out models of models/holdout/, trained without
# that deck, so each of them has a SEEN and an UNSEEN table, and a last table puts
# the four side by side.  The linear-solve abort model has its own training decks:
# SPE11A, SPE11B, SPE10 MOD02-01, Norne MSW and Smeaheia (residual logs of Flow's
# default, and of the AMG + abort pair on SPE11A and SPE11B; neural_models/linabort,
# train_all.log of paper/paper_decks_20261203/linabort_20261204).  So in the two
# linsolve-abort arms it is SEEN on those five decks and UNSEEN on SPE9, SPE10
# MOD01-01, Drogon HIST, Norne and Sleipner, whatever the table title says (the
# title is about the AMG and abort models).  Every run of SPE10 MOD02-01 has the Flow flag
# --check-satfunc-consistency=false (the reason is where it is run, below).
#
# Models: pair PAIR of the main set (AMG pack p<PAIR> with abort seed s<PAIR-1>), the
# linear-solve abort model of seed s<PAIR-1> (neural_models/linabort/all_s<PAIR-1>)
# and the matching hold-outs.  "Wall" is Flow's "Simulation time" (without setup).
# Each arm is run once, so a wall difference of a few percent can be noise: read the
# Newton and linear counts beside it, and run all three pairs.  On Sleipner two runs
# doing identical work have taken 849 s and 1014 s.
#
# The decks run from the quickest to the slowest, by the time of Flow's default run
# (setup + simulation, 32 ranks x 2 threads, OPM 2026.10 release, on the machine of
# the published results): SPE9 4 s, SPE10 MOD01-01 17 s, Drogon HIST 18 s, Norne
# MSW 60 s, Norne 66 s, Smeaheia 72 s, SPE11A 188 s, SPE11B 189 s, SPE10 MOD02-01
# 194 s, Sleipner 876 s.  Decks this close can swap places on another machine.  A
# full run (all nine arms) takes about 5 1/2 hours, almost half of it on Sleipner;
# DECKS and ARMS run a part.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#
#   NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr.sh     # 32 ranks x 2 threads, as for
#                                                      # the published results
#   DECKS="spe11a spe11b" NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr.sh
#                                                      # only the SPE11 seen and unseen tests
#   for p in 1 2 3; do PAIR=$p NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr.sh; done
#                                                      # all three model pairs
#   ./bench_neural_cpr_9arms.sh, ./bench_neural_cpr_7arms.sh   the same with all nine arms,
#                                                      # or the seven without the two linear-solve
#                                                      # abort arms; each writes to its own folder
#                                                      # (tmp/bench_neural_cpr_9arms, _7arms)
#   ./bench_neural_cpr_table.sh                        the four-arm table of 10 Dec with the
#                                                      # leave-one-deck-out models, pinned: AMG, abort,
#                                                      # pure neural, Neural choice (see its header)
#
#   Options (environment variables):
#   NPROCS, FLOW_THREADS   MPI ranks per run (default 1 = serial) and threads per rank
#   MPI_ARGS               extra mpirun flags (default "--bind-to none")
#   SPE11_NPROCS           ranks for SPE11A and SPE11B (default NPROCS, at most 48)
#   SPE11B_NPROCS          ranks for SPE11B alone (default SPE11_NPROCS)
#   PAIR=1|2|3             model pair (default 1); pairs 2 and 3 write to
#                          tmp/bench_neural_cpr_pair<PAIR>
#   DECKS="..."            decks to run, of: spe9 spe10mod01 drogon_hist norne_msw
#                          norne smeaheia spe11a spe11b spe10mod02 sleipner (default:
#                          all; DECKS=none: none); they always run in this order
#   ARMS="..."             arms to run (default: all nine; ARMS=none: only Flow's default)
#   UNSEEN_TESTS=0         skip the hold-out runs on SPE11A and SPE11B
#   EXTRA_DECKS="a.DATA b.DATA"   further decks, run like the others (paths absolute
#                          or relative to this folder)
#   AMG_MIN_GAIN=0.05, ABORT_THRESHOLD=0.95
#   LINABORT_THRESHOLD=0.9 the linear-solve abort's threshold, as in the paper campaign
#                          (Flow's own default is 0.99)
#   AMG_MODEL, ABORT_MODEL the main models (default: pair PAIR of models/amg, models/abort)
#   LINABORT_MODEL         the linear-solve abort model (default: seed PAIR-1,
#                          neural_models/linabort/all_s<PAIR-1>.model)
#   SPE11A_UNSEEN_AMG_MODEL, SPE11A_UNSEEN_ABORT_MODEL, SPE11B_UNSEEN_AMG_MODEL,
#   SPE11B_UNSEEN_ABORT_MODEL   the hold-out models (default: pair PAIR of models/holdout)
#   SPE11A_UNSEEN_LINABORT_MODEL, SPE11B_UNSEEN_LINABORT_MODEL   the linear-solve abort
#                          hold-outs (default: neural_models/linabort/noSPE11A_s<PAIR-1>,
#                          noSPE11B_s<PAIR-1>)
#   OUTDIR, DECKS_DIR, FLOW   output folder (tmp/bench_neural_cpr), decks folder (decks)
#                          and flow binary (build/opm-simulators/bin/flow)
#
# Each run prints its counts when it ends and each deck its table when its runs are
# done; all tables are printed again at the end, with a list of the failed runs.
# The header prints build/BUILD_COMMITS.txt (written by setup_bench_env.sh) and
# warns if the flow binary, a module or the decks have changed since the build.

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$SCRIPT_DIR"

# Flow takes its neural settings from OPM_* environment variables.  Clear all of
# them, so that a value left in the calling shell cannot change a run; each run
# then sets its own in a subshell.
CLEARED=
for v in $(compgen -e); do
    case "$v" in
        OPM_NEURAL_CPR_*|OPM_CPR_*|OPM_TIMESTEP_*) unset "$v"; CLEARED+=" $v" ;;
    esac
done

FLOW=${FLOW:-$SCRIPT_DIR/build/opm-simulators/bin/flow}
if [[ ! -x "$FLOW" ]]; then
    echo "ERROR: flow binary not found: $FLOW (run setup_bench_env.sh, or set FLOW)" >&2
    exit 1
fi

NPROCS=${NPROCS:-1}
# Unset gives "--bind-to none"; MPI_ARGS="" passes no extra flag.
MPI_ARGS=${MPI_ARGS---bind-to none}
FLOW_THREADS=${FLOW_THREADS:-}
if [[ -n "$FLOW_THREADS" ]]; then export OMP_NUM_THREADS="$FLOW_THREADS"; fi
# More ranks than 48 would leave some without cells on SPE11A.
SPE11_NPROCS=${SPE11_NPROCS:-$NPROCS}
if (( SPE11_NPROCS > 48 )); then SPE11_NPROCS=48; fi
# SPE11B sends much larger messages than SPE11A; if its runs fail because the
# shared-memory MPI transport fills /dev/shm, give SPE11B fewer ranks.
SPE11B_NPROCS=${SPE11B_NPROCS:-$SPE11_NPROCS}

# ── what to run ──────────────────────────────────────────────────────────────

ALL_ARMS="neural-amg neural-amg-norule neural-abort neural-abort-waits neural-amg+abort"
ALL_ARMS+=" neural-amg+abort-waits neural-amg-norule+abort neural-linsolve-abort"
ALL_ARMS+=" neural-amg+abort+linsolve-abort"
ARMS=${ARMS-${NEW_POLICY_ARMS-$ALL_ARMS}}     # NEW_POLICY_ARMS, NEW_POLICIES=0: the earlier names
if [[ "$ARMS" == none || "${NEW_POLICIES:-1}" == 0 ]]; then ARMS=; fi
# An arm named twice runs once.
uniq_arms=
for arm in $ARMS; do
    if [[ " $uniq_arms " != *" $arm "* ]]; then uniq_arms+="${uniq_arms:+ }$arm"; fi
done
ARMS=$uniq_arms
# What an arm runs, from its name: the neural AMG model, the abort model, the
# linear-solve abort model.  An arm ending in -waits sets OPM_CPR_ABORT_AFTER_FAILURE=1.
uses_amg()      { [[ "$1" == neural-amg* ]]; }
uses_abort()    { [[ "$1" == neural-abort* || "$1" == *+abort* ]]; }
uses_linabort() { [[ "$1" == *linsolve-abort ]]; }
need_amg=0; need_abort=0; need_linabort=0
for arm in $ARMS; do
    if [[ " $ALL_ARMS " != *" $arm "* ]]; then
        echo "ERROR: unknown arm in ARMS: $arm (known: $ALL_ARMS)" >&2; exit 1
    fi
    if uses_amg "$arm"; then need_amg=1; fi
    if uses_abort "$arm"; then need_abort=1; fi
    if uses_linabort "$arm"; then need_linabort=1; fi
done

# The -waits and linsolve-abort arms need switches that older builds do not have;
# such a build ignores them and would run another arm under their name.
binary_knows() {   # binary_knows <name>: the flow binary, or an OPM library it links, holds <name>
    local f
    for f in "$FLOW" $( { ldd "$FLOW" 2>/dev/null || otool -L "$FLOW" 2>/dev/null; } \
                        | grep -oE '/[^ ]*libopm[^ ]*' || true); do
        if LC_ALL=C grep -qaF "$1" "$f" 2>/dev/null; then return 0; fi
    done
    return 1
}
for arm in $ARMS; do
    case "$arm" in
        *-waits)               switch=OPM_CPR_ABORT_AFTER_FAILURE since=ce00bf81e ;;
        *linsolve-abort)       switch=OPM_CPR_LINABORT_MODEL      since=dfe494fdd ;;
        *) continue ;;
    esac
    if ! binary_knows "$switch"; then
        echo "ERROR: arm $arm needs $switch, which this flow binary does not know (built from" >&2
        echo "       opm-simulators before $since?): rerun setup_bench_env.sh, set FLOW, or leave" >&2
        echo "       the arm out of ARMS" >&2
        exit 1
    fi
done

# Quickest first (see the top of this file).
ALL_DECKS="spe9 spe10mod01 drogon_hist norne_msw norne smeaheia spe11a spe11b spe10mod02 sleipner"
DECKS=${DECKS-$ALL_DECKS}
if [[ "$DECKS" == none ]]; then DECKS=; fi
for d in $DECKS; do
    if [[ " $ALL_DECKS " != *" $d "* ]]; then
        echo "ERROR: unknown deck in DECKS: $d (known: $ALL_DECKS)" >&2; exit 1
    fi
done
want() { [[ " $DECKS " == *" $1 "* ]]; }
RUN_DECKS=   # the selected decks, in the order they run
for d in $ALL_DECKS; do if want "$d"; then RUN_DECKS+="${RUN_DECKS:+ }$d"; fi; done
EXTRA_DECKS=${EXTRA_DECKS:-}
UNSEEN_TESTS=${UNSEEN_TESTS:-1}
DECKS_DIR=${DECKS_DIR:-$SCRIPT_DIR/decks}

deck_file() {   # deck_file <deck name>: its .DATA file
    case "$1" in
        norne)       echo "$DECKS_DIR/norne/NORNE_ATW2013.DATA" ;;
        norne_msw)   echo "$DECKS_DIR/norne/NORNE_ATW2013_1A_MSW.DATA" ;;
        drogon_hist) echo "$DECKS_DIR/drogon/model/DROGON_HIST.DATA" ;;
        spe9)        echo "$DECKS_DIR/spe9/SPE9.DATA" ;;
        spe10mod01)  echo "$DECKS_DIR/spe10/SPE10-MOD01-01.DATA" ;;
        spe10mod02)  echo "$DECKS_DIR/spe10/SPE10-MOD02-01.DATA" ;;
        smeaheia)    echo "$DECKS_DIR/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/Gassnova_simulation_model_FF_SMEAHEIA_21.DATA" ;;
        spe11a)      echo "$DECKS_DIR/spe11pyopm/SPE11A.DATA" ;;
        spe11b)      echo "$DECKS_DIR/spe11b/SPE11B.DATA" ;;
        sleipner)    echo "$DECKS_DIR/sleipner/SLEIPNER_ORG.DATA" ;;
    esac
}
# Stored gzipped in the decks repository; setup_bench_env.sh unpacks it.
SLEIPNER_GRID=$DECKS_DIR/sleipner/Sleipner_Reference_Model_cleaned.grdecl

# ── models ───────────────────────────────────────────────────────────────────

PAIR=${PAIR:-1}
case "$PAIR" in
    1|2|3) ;;
    *) echo "ERROR: PAIR must be 1, 2 or 3 (got '$PAIR')" >&2; exit 1 ;;
esac
SEED=$((PAIR - 1))
if [[ "$PAIR" == 1 ]]; then
    OUTDIR=${OUTDIR:-$SCRIPT_DIR/tmp/bench_neural_cpr}
else
    OUTDIR=${OUTDIR:-$SCRIPT_DIR/tmp/bench_neural_cpr_pair$PAIR}
fi
AMG_MODEL=${AMG_MODEL:-$SCRIPT_DIR/models/amg/5in_6deck_rel2_p$PAIR.model}
ABORT_MODEL=${ABORT_MODEL:-$SCRIPT_DIR/models/abort/cnv_6deck_rel2_s$SEED.model}
SPE11A_UNSEEN_AMG_MODEL=${SPE11A_UNSEEN_AMG_MODEL:-$SCRIPT_DIR/models/holdout/amg/5in_5deck_noSPE11A_rel2_p$PAIR.model}
SPE11A_UNSEEN_ABORT_MODEL=${SPE11A_UNSEEN_ABORT_MODEL:-$SCRIPT_DIR/models/holdout/abort/cnv_5deck_noSPE11A_rel2_s$SEED.model}
SPE11B_UNSEEN_AMG_MODEL=${SPE11B_UNSEEN_AMG_MODEL:-$SCRIPT_DIR/models/holdout/amg/5in_5deck_noSPE11B_rel2_p$PAIR.model}
SPE11B_UNSEEN_ABORT_MODEL=${SPE11B_UNSEEN_ABORT_MODEL:-$SCRIPT_DIR/models/holdout/abort/cnv_5deck_noSPE11B_rel2_s$SEED.model}
LINABORT_MODEL=${LINABORT_MODEL:-$SCRIPT_DIR/neural_models/linabort/all_s$SEED.model}
SPE11A_UNSEEN_LINABORT_MODEL=${SPE11A_UNSEEN_LINABORT_MODEL:-$SCRIPT_DIR/neural_models/linabort/noSPE11A_s$SEED.model}
SPE11B_UNSEEN_LINABORT_MODEL=${SPE11B_UNSEEN_LINABORT_MODEL:-$SCRIPT_DIR/neural_models/linabort/noSPE11B_s$SEED.model}
AMG_MIN_GAIN=${AMG_MIN_GAIN:-0.05}
ABORT_THRESHOLD=${ABORT_THRESHOLD:-0.95}
LINABORT_THRESHOLD=${LINABORT_THRESHOLD:-0.9}

check_model() {   # check_model <amg|abort|linabort> <variable name> <path>
    if [[ "$1" == amg && $need_amg == 0 ]] || [[ "$1" == abort && $need_abort == 0 ]] \
       || [[ "$1" == linabort && $need_linabort == 0 ]]; then return 0; fi
    if [[ ! -f "$3" ]]; then
        echo "ERROR: $2 not found: $3" >&2; exit 1
    fi
    if [[ ! -f "$3.meta" ]]; then
        echo "WARNING: $2 has no .meta file beside it; Flow then assumes its default input layout" >&2
    fi
}
check_model amg      AMG_MODEL      "$AMG_MODEL"
check_model abort    ABORT_MODEL    "$ABORT_MODEL"
check_model linabort LINABORT_MODEL "$LINABORT_MODEL"
if (( UNSEEN_TESTS == 1 )) && want spe11a; then
    check_model amg      SPE11A_UNSEEN_AMG_MODEL      "$SPE11A_UNSEEN_AMG_MODEL"
    check_model abort    SPE11A_UNSEEN_ABORT_MODEL    "$SPE11A_UNSEEN_ABORT_MODEL"
    check_model linabort SPE11A_UNSEEN_LINABORT_MODEL "$SPE11A_UNSEEN_LINABORT_MODEL"
fi
if (( UNSEEN_TESTS == 1 )) && want spe11b; then
    check_model amg      SPE11B_UNSEEN_AMG_MODEL      "$SPE11B_UNSEEN_AMG_MODEL"
    check_model abort    SPE11B_UNSEEN_ABORT_MODEL    "$SPE11B_UNSEEN_ABORT_MODEL"
    check_model linabort SPE11B_UNSEEN_LINABORT_MODEL "$SPE11B_UNSEEN_LINABORT_MODEL"
fi

mkdir -p "$OUTDIR"
FAILED_RUNS=$OUTDIR/failed_runs.txt
: >"$FAILED_RUNS"

# ── running Flow ─────────────────────────────────────────────────────────────

set_flow_cmd() {   # set_flow_cmd N: the Flow command line for N ranks
    FLOW_NP=$1
    FLOW_CMD=()
    if (( FLOW_NP > 1 )); then
        # MPI_ARGS is split into words on purpose.
        # shellcheck disable=SC2206
        FLOW_CMD=(mpirun $MPI_ARGS -np "$FLOW_NP")
    fi
    FLOW_CMD+=("$FLOW")
    if [[ -n "$FLOW_THREADS" ]]; then FLOW_CMD+=(--threads-per-process="$FLOW_THREADS"); fi
}
ranks_label() { if (( $1 > 1 )); then echo "$1 ranks"; else echo "serial"; fi; }
DECK_ARGS=()   # Flow flags of the current deck, set by bench_deck

# extract <run dir>: "newton linear wall" of a run; FAIL for a failed run, - for a
# value that is not there (the run has not ended)
extract() {
    local dir=$1 log=$1/flow.log newton linear wall
    if [[ "$(cat "$dir/exit_code" 2>/dev/null || echo 0)" != 0 ]] \
       || grep -Eq "Assertion failed|Aborted|Segmentation fault" "$log" 2>/dev/null; then
        echo "FAIL FAIL FAIL"; return
    fi
    newton=$(grep "Overall Newton Iterations" "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
    linear=$(grep "Overall Linear Iterations"  "$log" 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
    wall=$(grep "Simulation time:"             "$log" 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)
    echo "${newton:--} ${linear:--} ${wall:--}"
}

# run_deck <tag> <deck> <run dir>: one Flow run with the neural settings of the
# current environment; prints its counts
run_deck() {
    local tag=$1 deck=$2 dir=$3 status=0 n=- l=- w=-
    mkdir -p "$dir"
    rm -f "$dir/exit_code"
    printf "  → %-32s" "$tag"
    "${FLOW_CMD[@]}" ${DECK_ARGS[@]+"${DECK_ARGS[@]}"} --output-dir="$dir" "$deck" >"$dir/flow.log" 2>&1 || status=$?
    echo "$status" >"$dir/exit_code"
    read -r n l w < <(extract "$dir") || true
    if [[ "$n" == FAIL ]]; then
        echo "FAILED (exit $status), see $dir/flow.log"
        echo "$dir/flow.log" >>"$FAILED_RUNS"
    else
        echo "Newton $n, linear $l, wall $w s"
    fi
}

# Flow's default, i.e. upstream Flow's solver.  Leaving OPM_NEURAL_CPR_WEIGHTS
# unset is not enough: Flow then runs a rule-based fallback policy.
# OPM_NEURAL_CPR_DISABLE=1 switches the neural code off completely.
run_default() {   # run_default <deck> <run dir>
    ( export OPM_NEURAL_CPR_DISABLE=1; run_deck flow_default "$1" "$2" )
}

arm_dir() { local a=${1//-/_}; echo "${a//+/_}"; }   # neural-amg+abort -> neural_amg_abort

# run_arms <out prefix> <deck> <AMG model> <abort model> <linear-solve abort model>:
# every arm of ARMS, each in a subshell so that its settings do not reach the next run
run_arms() {
    local prefix=$1 deck=$2 amg=$3 abort=$4 linabort=$5 arm
    for arm in $ARMS; do
        (
            if uses_amg "$arm"; then
                export OPM_NEURAL_CPR_WEIGHTS="$amg" OPM_NEURAL_CPR_ACTIONS=amg
                export OPM_NEURAL_CPR_MIN_GAIN="$AMG_MIN_GAIN"
                if [[ "$arm" != *norule* ]]; then export OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1; fi
            else
                export OPM_NEURAL_CPR_DISABLE=1
            fi
            if uses_abort "$arm"; then
                export OPM_CPR_ABORT_MODEL="$abort" OPM_CPR_ABORT_THRESHOLD="$ABORT_THRESHOLD"
                if [[ "$arm" == *-waits ]]; then export OPM_CPR_ABORT_AFTER_FAILURE=1; fi
            fi
            if uses_linabort "$arm"; then
                export OPM_CPR_LINABORT_MODEL="$linabort" OPM_CPR_LINABORT_THRESHOLD="$LINABORT_THRESHOLD"
            fi
            run_deck "$arm" "$deck" "$OUTDIR/${prefix}_$(arm_dir "$arm")"
        )
    done
}

# ── tables ───────────────────────────────────────────────────────────────────

pct_delta() {   # pct_delta <reference> <value>: the change in percent
    local base=$1 new=$2
    if [[ "$base" == "-" || "$new" == "-" || "$base" == "FAIL" || "$new" == "FAIL" ]]; then echo "n/a"; return; fi
    awk "BEGIN { printf \"%+.1f%%\", ($new - $base) / $base * 100 }"
}

print_table() {
    # Usage: print_table "title" tag1 n1 l1 w1  [tag2 n2 l2 w2 ...]
    # The first row is the reference of the Δ wall column.
    local title=$1; shift
    local ref_w first=1
    local btag b10 b12
    btag=$(printf '─%.0s' {1..33}); b10=$(printf '─%.0s' {1..10}); b12=$(printf '─%.0s' {1..12})
    echo ""
    echo "┌${btag}─${b10}─${b10}─${b10}─${b12}┐"
    printf "│  %-77s│\n" "$title"
    echo "├${btag}┬${b10}┬${b10}┬${b10}┬${b12}┤"
    # "Δ" and "—" take two and three bytes; printf pads by bytes.
    printf "│ %-31s │ %8s │ %8s │ %8s │ %11s │\n" "Run" "Newton" "Linear" "Wall (s)" "Δ wall"
    echo "├${btag}┼${b10}┼${b10}┼${b10}┼${b12}┤"
    while [[ $# -ge 4 ]]; do
        local tag=$1 rn=$2 rl=$3 rw=$4; shift 4
        if [[ $first -eq 1 ]]; then
            ref_w=$rw; first=0
            printf "│ %-31s │ %8s │ %8s │ %8s │ %12s │\n" "$tag" "$rn" "$rl" "$rw" "—"
        else
            printf "│ %-31s │ %8s │ %8s │ %8s │ %10s │\n" "$tag" "$rn" "$rl" "$rw" "$(pct_delta "$ref_w" "$rw")"
        fi
    done
    echo "└${btag}┴${b10}┴${b10}┴${b10}┴${b12}┘"
}

# policy_check <arms prefix> <deck>: what the models did, from each run's .DBG file
policy_check() {
    local prefix=$1 stem arm dir note
    if [[ -z "$ARMS" ]]; then return 0; fi
    stem=$(basename "$2" .DATA)
    echo "  What the models did:"
    for arm in $ARMS; do
        dir=$OUTDIR/${prefix}_$(arm_dir "$arm")
        if [[ "$(extract "$dir")" == FAIL* ]]; then
            note="run failed"
        elif [[ ! -f "$dir/$stem.DBG" ]]; then
            note="no $stem.DBG"
        else
            note=
            if uses_amg "$arm"; then
                note=$(awk '/NeuralCprPolicy AMG decision/ {
                                n++; if ($0 !~ /damping=1\.0+ coarsenTarget=1200 /) moved++ }
                            END { printf "AMG changed at %d of %d setups", moved, n }' "$dir/$stem.DBG")
            fi
            if uses_abort "$arm"; then
                note+="${note:+; }gave up $(grep -c "NeuralAbortPolicy: giving up" "$dir/$stem.DBG" || true) time-step attempts"
            fi
            if uses_linabort "$arm"; then
                # A model that fails to load leaves Flow's default running.
                if grep -q "NeuralLinearAbortPolicy: loaded model" "$dir/$stem.DBG"; then
                    note+="${note:+; }ended $(grep -c "NeuralLinearAbortPolicy: linear solve ended" "$dir/$stem.DBG" || true) linear solves"
                else
                    note+="${note:+; }model NOT loaded (see $stem.DBG): this run is Flow's default"
                fi
            fi
        fi
        printf "    %-32s %s\n" "$arm" "$note"
    done
}

# report_deck <deck name> <deck> "title" <arms prefix>: Flow's default of the deck
# and the arm runs <arms prefix>_*
report_deck() {
    local name=$1 deck=$2 title=$3 prefix=$4 arm n=- l=- w=- rows
    read -r n l w < <(extract "$OUTDIR/${name}_flow_default") || true
    rows=(flow_default "$n" "$l" "$w")
    for arm in $ARMS; do
        read -r n l w < <(extract "$OUTDIR/${prefix}_$(arm_dir "$arm")") || true
        rows+=("$arm" "$n" "$l" "$w")
    done
    print_table "$title" "${rows[@]}"
    policy_check "$prefix" "$deck"
}

# table: report_deck now, and once more with all the others at the end
T_NAME=(); T_DECK=(); T_TITLE=(); T_PREFIX=()
table() {
    T_NAME+=("$1"); T_DECK+=("$2"); T_TITLE+=("$3"); T_PREFIX+=("$4")
    report_deck "$@"
}

# bench_deck <deck name> <deck> "title" [Flow flags...]: Flow's default and the arms
# with the main models; the flags go to every run of the deck
bench_deck() {
    local name=$1 deck=$2 title=$3
    echo ""
    echo "── $title [$(ranks_label "$FLOW_NP")] ──"
    if [[ ! -f "$deck" ]]; then
        echo "  deck not found, skipped: $deck"
        return 0
    fi
    DECK_ARGS=("${@:4}")
    if (( ${#DECK_ARGS[@]} > 0 )); then echo "  Flow flags for this deck: ${DECK_ARGS[*]}"; fi
    if (( FLOW_NP != NPROCS )); then title+=" [$(ranks_label "$FLOW_NP")]"; fi
    run_default "$deck" "$OUTDIR/${name}_flow_default"
    run_arms "$name" "$deck" "$AMG_MODEL" "$ABORT_MODEL" "$LINABORT_MODEL"
    DECK_ARGS=()
    table "$name" "$deck" "$title" "$name"
}

# unseen_deck <deck name> <deck> "title" <AMG model> <abort model> <linear-solve abort
# model>: the arms with hold-out models, against the Flow default run of bench_deck
unseen_deck() {
    local name=$1 deck=$2 title=$3
    if (( UNSEEN_TESTS != 1 )) || [[ -z "$ARMS" || ! -f "$deck" ]]; then return 0; fi
    echo ""
    echo "── $title [$(ranks_label "$FLOW_NP")] ──"
    if (( FLOW_NP != NPROCS )); then title+=" [$(ranks_label "$FLOW_NP")]"; fi
    run_arms "${name}_unseen" "$deck" "$4" "$5" "$6"
    table "$name" "$deck" "$title" "${name}_unseen"
}

# ── build record ─────────────────────────────────────────────────────────────

file_md5() { { md5sum "$1" 2>/dev/null || md5 -q "$1" 2>/dev/null; } | cut -d' ' -f1; }

# build/BUILD_COMMITS.txt is written by setup_bench_env.sh after the build: print
# it, and warn if the flow binary, a module or the decks have changed since.
check_build_record() {
    local record=$SCRIPT_DIR/build/BUILD_COMMITS.txt md5 name commit ref state dir now stale=0
    md5=$(file_md5 "$FLOW" || true)
    echo "  Flow md5    : ${md5:-unknown}"
    if [[ ! -f "$record" ]]; then
        echo "  Build record: none (setup_bench_env.sh writes build/BUILD_COMMITS.txt)"
        return 0
    fi
    if [[ "$md5" != "$(awk '$1 == "flow" { print $2 }' "$record")" ]]; then
        if [[ "$FLOW" == "$SCRIPT_DIR/build/opm-simulators/bin/flow" ]]; then
            echo "  WARNING: the flow binary has changed since build/BUILD_COMMITS.txt was written"
            echo "           (rebuilt outside setup_bench_env.sh?); the record does not describe it"
        else
            echo "  Build record: not shown, build/BUILD_COMMITS.txt describes another flow binary"
        fi
        return 0
    fi
    echo "  Build record (build/BUILD_COMMITS.txt):"
    sed 's/^/    /' "$record"
    while read -r name commit ref state; do
        case "$name" in ""|\#*|flow) continue ;; esac
        dir=$SCRIPT_DIR/$name
        if [[ "$name" == cprepo ]]; then dir=$SCRIPT_DIR; fi
        now=$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)
        if [[ "$name" == cprepo ]]; then
            # Not built, but it holds the pinned commits of setup_bench_env.sh.
            if [[ -n "$now" && "$commit" != - && "$now" != "$commit" ]]; then
                echo "  NOTE: this repository has moved since the build (${commit:0:12} -> ${now:0:12});"
                echo "        rerun setup_bench_env.sh in case its pinned commits changed"
            fi
        elif [[ "$now" != "$commit" ]]; then
            now=${now:-no checkout}
            echo "  WARNING: $name has moved since the build: built ${commit:0:12}, now ${now:0:12}"; stale=1
        elif [[ "$state" != clean ]]; then
            echo "  WARNING: $name was built with local changes to tracked files"; stale=1
        elif [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
            echo "  WARNING: $name has local changes to tracked files since the build"; stale=1
        fi
    done <"$record"
    if (( stale == 1 )); then
        echo "  -> rerun setup_bench_env.sh before benchmarking"
    fi
}

# ── benchmark ────────────────────────────────────────────────────────────────

rel() { echo "${1#"$SCRIPT_DIR"/}"; }   # a path below this folder, printed relative to it

echo ""
echo "========================================"
echo "  Neural CPR benchmark (pair $PAIR)"
echo "  Folder      : $SCRIPT_DIR"
echo "  Flow        : $(rel "$FLOW")"
echo "  flow_default: Flow's default solver (neural code off, OPM_NEURAL_CPR_DISABLE=1)"
echo "  Arms        : ${ARMS:-none}"
echo "  Decks       : ${RUN_DECKS:-none}${EXTRA_DECKS:+ + $EXTRA_DECKS}"
if (( need_amg == 1 )); then
    echo "  AMG model   : $(rel "$AMG_MODEL") (min gain $AMG_MIN_GAIN; after-failure rule on, off in the -norule arms)"
fi
if (( need_abort == 1 )); then
    waits=
    if [[ " $ARMS " == *"-waits "* ]]; then waits="; waits for the first linear-solver failure in the -waits arms"; fi
    echo "  Abort model : $(rel "$ABORT_MODEL") (threshold $ABORT_THRESHOLD$waits)"
fi
if (( need_linabort == 1 )); then
    echo "  Solve abort : $(rel "$LINABORT_MODEL") (linear-solve abort, threshold $LINABORT_THRESHOLD;"
    echo "                seen on SPE11A, SPE11B, SPE10 MOD02-01, Norne MSW and Smeaheia, unseen on the others)"
fi
holdout_line() {   # holdout_line <deck> <AMG model> <abort model> <linear-solve abort model>
    local models=
    if (( need_amg == 1 )); then models=$(rel "$2"); fi
    if (( need_abort == 1 )); then models+="${models:+, }$(rel "$3")"; fi
    if (( need_linabort == 1 )); then models+="${models:+, }$(rel "$4")"; fi
    echo "  $1 unseen: $models"
}
if (( UNSEEN_TESTS == 1 )) && [[ -n "$ARMS" ]]; then
    if want spe11a; then
        holdout_line SPE11A "$SPE11A_UNSEEN_AMG_MODEL" "$SPE11A_UNSEEN_ABORT_MODEL" "$SPE11A_UNSEEN_LINABORT_MODEL"
    fi
    if want spe11b; then
        holdout_line SPE11B "$SPE11B_UNSEEN_AMG_MODEL" "$SPE11B_UNSEEN_ABORT_MODEL" "$SPE11B_UNSEEN_LINABORT_MODEL"
    fi
fi
if (( NPROCS > 1 )); then
    echo "  MPI         : $NPROCS ranks${FLOW_THREADS:+ x $FLOW_THREADS threads}${MPI_ARGS:+ (mpirun $MPI_ARGS)}"
else
    echo "  MPI         : serial${FLOW_THREADS:+, $FLOW_THREADS threads} (the published results: NPROCS=32 FLOW_THREADS=2)"
fi
echo "  Output      : $(rel "$OUTDIR")"
if [[ -n "$CLEARED" ]]; then
    echo "  NOTE: ignored from the calling environment:$CLEARED"
fi
for d in $DECKS; do
    if [[ ! -f "$(deck_file "$d")" ]]; then
        echo "  NOTE: deck not found, $d will be skipped: $(rel "$(deck_file "$d")")"
    fi
done
for deck in $EXTRA_DECKS; do
    if [[ ! -f "$deck" ]]; then echo "  NOTE: deck not found, will be skipped: $deck"; fi
done
if want sleipner && [[ -f "$(deck_file sleipner)" && ! -f "$SLEIPNER_GRID" ]]; then
    echo "  NOTE: Sleipner's grid file is not unpacked, Sleipner will be skipped; run"
    echo "        setup_bench_env.sh, or: gunzip -k $(rel "$SLEIPNER_GRID").gz"
fi
check_build_record
echo "========================================"

# run_named <deck name>: Flow's default and the arms on one deck of ALL_DECKS
run_named() {
    set_flow_cmd "$NPROCS"
    case "$1" in
        spe9)        bench_deck spe9        "$(deck_file spe9)"        "SPE9: SEEN" ;;
        spe10mod01)  bench_deck spe10mod01  "$(deck_file spe10mod01)"  "SPE10 MOD01-01: UNSEEN" ;;
        drogon_hist) bench_deck drogon_hist "$(deck_file drogon_hist)" "Drogon HIST (DROGON_HIST): SEEN" ;;
        norne_msw)   bench_deck norne_msw   "$(deck_file norne_msw)"   "Norne MSW 1A (NORNE_ATW2013_1A_MSW): UNSEEN" ;;
        norne)       bench_deck norne       "$(deck_file norne)"       "Norne (NORNE_ATW2013): SEEN" ;;
        smeaheia)    bench_deck smeaheia    "$(deck_file smeaheia)"    "Smeaheia: SEEN (trained on runs of the older code)" ;;
        spe11a)
            set_flow_cmd "$SPE11_NPROCS"
            bench_deck  spe11a "$(deck_file spe11a)" "SPE11A: SEEN (main models, trained with SPE11A)"
            unseen_deck spe11a "$(deck_file spe11a)" "SPE11A: UNSEEN (hold-out models, trained without SPE11A)" \
                        "$SPE11A_UNSEEN_AMG_MODEL" "$SPE11A_UNSEEN_ABORT_MODEL" "$SPE11A_UNSEEN_LINABORT_MODEL" ;;
        spe11b)
            set_flow_cmd "$SPE11B_NPROCS"
            bench_deck  spe11b "$(deck_file spe11b)" "SPE11B: SEEN (main models, trained with SPE11B)"
            unseen_deck spe11b "$(deck_file spe11b)" "SPE11B: UNSEEN (hold-out models, trained without SPE11B)" \
                        "$SPE11B_UNSEEN_AMG_MODEL" "$SPE11B_UNSEEN_ABORT_MODEL" "$SPE11B_UNSEEN_LINABORT_MODEL" ;;
        spe10mod02)
            # Flow's start-up check of the saturation functions stops this deck over
            # round-off in its tables (SOGCR = -5.6e-17, required >= 0).  With the check
            # off, Flow runs its older diagnostic instead, which only reports; neither
            # changes the simulation.
            bench_deck spe10mod02 "$(deck_file spe10mod02)" "SPE10 MOD02-01: UNSEEN" --check-satfunc-consistency=false ;;
        sleipner)
            if [[ -f "$(deck_file sleipner)" && ! -f "$SLEIPNER_GRID" ]]; then
                echo ""
                echo "── Sleipner: skipped, its grid file is not unpacked (see the note at the top) ──"
            else
                bench_deck sleipner "$(deck_file sleipner)" "Sleipner (SLEIPNER_ORG): UNSEEN"
            fi ;;
    esac
}

for d in $ALL_DECKS; do
    if want "$d"; then run_named "$d"; fi
done
set_flow_cmd "$NPROCS"
for deck in $EXTRA_DECKS; do
    stem=$(basename "$deck" .DATA)
    bench_deck "extra_$stem" "$deck" "$stem (extra deck)"
done

# ── results ──────────────────────────────────────────────────────────────────

echo ""
echo "========================================"
echo "  RESULTS (pair $PAIR; wall = Flow's simulation time)"
echo "========================================"
if (( ${#T_NAME[@]} > 0 )); then
    for i in "${!T_NAME[@]}"; do
        report_deck "${T_NAME[$i]}" "${T_DECK[$i]}" "${T_TITLE[$i]}" "${T_PREFIX[$i]}"
    done
fi

# SPE11 seen against unseen: each arm's change of wall time, and of the Newton
# iterations in brackets, against the deck's Flow default.
cell() {   # cell <deck name> <run dir name>
    local dn=- dl=- dw=- n=- l=- w=-
    read -r dn dl dw < <(extract "$OUTDIR/${1}_flow_default") || true
    read -r n l w < <(extract "$OUTDIR/$2") || true
    echo "$(pct_delta "$dw" "$w") ($(pct_delta "$dn" "$n"))"
}
has_unseen() { [[ " ${T_PREFIX[*]-} " == *" ${1}_unseen "* ]]; }   # did the deck's hold-out runs run?
if has_unseen spe11a || has_unseen spe11b; then
    echo ""
    echo "  SPE11, seen against unseen: change of the wall time (of the Newton iterations)"
    echo "  against Flow's default on the same deck"
    line=$(printf "    %-32s" "Run")
    for d in spe11a spe11b; do
        if has_unseen "$d"; then line+=$(printf " %18s %18s" "${d^^} SEEN" "${d^^} UNSEEN"); fi
    done
    echo "$line"
    for arm in $ARMS; do
        line=$(printf "    %-32s" "$arm")
        for d in spe11a spe11b; do
            if has_unseen "$d"; then
                line+=$(printf " %18s %18s" "$(cell "$d" "${d}_$(arm_dir "$arm")")" \
                                            "$(cell "$d" "${d}_unseen_$(arm_dir "$arm")")")
            fi
        done
        echo "$line"
    done
fi

if [[ -s "$FAILED_RUNS" ]]; then
    echo ""
    echo "  FAILED RUNS ($(wc -l <"$FAILED_RUNS")):"
    sed 's/^/    /' "$FAILED_RUNS"
fi
