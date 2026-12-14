#!/usr/bin/env bash
# bench_spe11_tables.sh: the SPE11A and SPE11B tables, every neural model and fixed AMG setting of the
# paper on the two decks, seen and unseen; one Flow run per cell, then the two tables.
#
# Per deck, seen (model set all5: the deck is a training deck) and unseen (noSPE11A or noSPE11B: the models
# were trained without it):
#   Flow default        Flow as it is (the neural code switched off); DEFAULT_RUNS runs
#   Neural, tuned fallback
#                       neural AMG model with a tuned fallback + the three-of-three neural abort model
#   Neural, default fallback
#                       the same with a default fallback (Flow's default setting only, never the tuned one)
#   Pure neural         the Seed 0 neural AMG model + the three-of-three neural abort model
#   Abort alone         the three-of-three and the two-of-three neural abort model; each abort seed model;
#                       each seed model and the three-of-three model waiting for the first failed linear solve
#   AMG alone           each neural AMG seed model from the first time step, and waiting for the first failed
#                       linear solve
#   Fixed AMG + abort   damping 1.3 / target 1200 (the setting of the tuned fallback) and 1.6 / 600
#                       at every rebuild, through a model file, + the three-of-three neural abort model
#   Fixed AMG, no model 1.3 / 1200 at every rebuild through a model file; plain Flow with one AMG setting for
#                       the whole run (a linear-solver file): the settings of the deck's sweep that give other
#                       iterations than Flow's default (SPE11A: 1.0/600, 1.3/1200, 1.3/600, 1.6/1200, 1.6/600;
#                       SPE11B: 1.0/300, 1.3/1200, 1.3/300, 1.6/1200, 1.6/300; the others repeat one of them)
# 98 runs (49 per deck), about 4 1/2 h at 32 ranks x 2 threads.  The arms, model files and Flow settings:
# bench/run_one.sh; the models: models/README.md.
#
# Before: ./setup_bench_env.sh (builds build/opm-simulators/bin/flow, checks out decks/).
# Usage:
#   ./bench_spe11_tables.sh                                   both decks (98 runs)
#   DRY_RUN=1 ./bench_spe11_tables.sh                         check everything, print the plan, run nothing
#   DECK_LIST=spe11a ./bench_spe11_tables.sh                  one deck (49 runs, about 2 h)
#   DEFAULT_RUNS=1 SEEDS=0 ./bench_spe11_tables.sh            quick: one default run, seed 0 only (62 runs,
#                                                             about 2 3/4 h)
#   nohup ./bench_spe11_tables.sh > spe11.out 2>&1 &          detached
# A rerun skips the runs that are done.  A file STOP in the output folder ends it before the next run.
# Output: OUT (default tmp/spe11_tables_<host>): TABLE_SPE11A.md and TABLE_SPE11B.md (the best values in
# red; also .html, and _chat.md with a red dot instead of colour), table_spe11a.csv and table_spe11b.csv,
# TABLE.md (both tables, then every run), all rewritten when a run starts and when it ends; by hand:
# python3 bench/spe11_tables.py OUT.  runs/ (Flow's output, one folder per run), queue.log.
#
# Launch, other machines and other settings: as bench_neural_cpr_table.sh (32 MPI ranks x 2 threads,
# pinned, where it fits; NPROCS, THREADS, PIN, MPI_ARGS, FLOW, DECKS, MODELS, FLOW_LOCK, WAIT_QUIET).
# Every cell is compared with the Flow default runs of the same output folder.
R=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DECK_LIST=${DECK_LIST:-spe11a spe11b}
DEFAULT_RUNS=${DEFAULT_RUNS:-3}
SEEDS=${SEEDS:-0 1 2}
export OUT=${OUT:-$R/tmp/spe11_tables_$(hostname -s)}
die() { echo "ERROR: $*" >&2; exit 1; }
[[ "$DEFAULT_RUNS" =~ ^[0-9]+$ ]] || die "DEFAULT_RUNS must be a number"
for i in $SEEDS; do [[ "$i" =~ ^[0-9]+$ ]] || die "SEEDS must be numbers (0, 1, 2)"; done
for d in $DECK_LIST; do [[ "$d" == spe11a || "$d" == spe11b ]] || die "not a deck of these tables: $d (spe11a, spe11b)"; done

plain_settings() {   # the deck's distinct plain-Flow settings
    case "$1" in
        spe11a) echo "pd1.0_ct600 pd1.3_ct1200 pd1.3_ct600 pd1.6_ct1200 pd1.6_ct600" ;;
        spe11b) echo "pd1.0_ct300 pd1.3_ct1200 pd1.3_ct300 pd1.6_ct1200 pd1.6_ct300" ;;
    esac
}
plan_of() {   # the runs of one deck, in run order, one per line as bench/run_one.sh takes them
    local d=$1 held k s i a p
    if [[ "$d" == spe11a ]]; then held=noSPE11A; else held=noSPE11B; fi
    for ((k = 0; k < DEFAULT_RUNS; k++)); do echo "$d default $k"; done
    for a in neural_choice neural_choice_default_fallback pure_neural abort_unanimous abort_majority; do
        for s in all5 $held; do echo "$d $a $s"; done
    done
    for a in abort abort_after_failure; do
        for i in $SEEDS; do for s in all5 $held; do echo "$d $a $s $i"; done; done
    done
    for s in all5 $held; do echo "$d abort_unanimous_after_failure $s"; done
    for a in amg amg_after_failure; do
        for i in $SEEDS; do for s in all5 $held; do echo "$d $a $s $i"; done; done
    done
    for p in pd1.3_ct1200 pd1.6_ct600; do for s in all5 $held; do echo "$d fixed_abort $p $s"; done; done
    echo "$d fixed pd1.3_ct1200"
    for p in $(plain_settings "$d"); do echo "$d plain $p"; done
}

LIST=$(mktemp "${TMPDIR:-/tmp}/spe11_tables_plan.XXXXXX") || die "cannot write a temporary file"
for d in $DECK_LIST; do plan_of "$d"; done >"$LIST" || { rm -f "$LIST"; exit 1; }
status=0
JOB_LIST=$LIST TABLE_PY=$R/bench/spe11_tables.py "$R/bench/run_all.sh" || status=$?
rm -f "$LIST"
exit "$status"
