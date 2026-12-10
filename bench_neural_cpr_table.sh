#!/usr/bin/env bash
# bench_neural_cpr_table.sh — the four-arm neural CPR table of 10 Dec, run from scratch on this machine.
#
# Decks: SPE9, SPE10 MOD01-01, Norne MSW, Norne, Smeaheia, SPE11A, SPE11B, Sleipner, in this order
# (quickest first, Sleipner last; SPE10 MOD02-01 left out, 10 Dec).
# Per deck it runs Flow's default (neural code switched off, OPM_NEURAL_CPR_DISABLE=1; three runs) and:
#   AMG            neural AMG model alone, acting from the first step (no after-failure rule): picks the
#                  prolongation damping and coarsening target of the pressure AMG at each CPR rebuild
#                  (bench_neural_cpr.sh: neural-amg-norule); three seeds
#   abort          neural abort model alone, from the first step: gives up early on a time-step attempt
#                  that is likely to be cut anyway (bench_neural_cpr.sh: neural-abort); three seeds
#   Pure neural    the Seed 0 neural AMG model at every rebuild + the three-of-three neural abort model
#                  (gives up only when all three abort seed models agree); one run
#   Neural choice  neural AMG model with a learned fallback (revised selector: the Seed 0 model where the
#                  linear system looks like a training deck, else a fixed setting) + three-of-three abort;
#                  one run.  The first-rebuild network of 9 Dec ("Neural choice"; offline, archived in
#                  paper/lodo_20261204/neural_choice/) kept the revised selector's own first setting on
#                  every deck, so this column runs the revised selector.
# Models: the leave-one-deck-out sets of neural_models/lodo/ (committed).  all5 = trained on Norne, SPE9,
# SPE11A, SPE11B and Smeaheia; no<DECK> = the same without that deck.  SEEN = all5 on a training deck;
# UNSEEN = the deck's no<DECK> set; test-only decks (SPE10 MOD01-01, Norne MSW, Sleipner) are in no
# training set.  The revised selector has hold-out models for SPE11A and SPE11B only, so Neural
# choice has no unseen run on SPE9, Norne and Smeaheia.
#
# 125 runs (24 default, 39 AMG, 39 abort, 13 pure neural, 10 Neural choice): about 4 1/2 h at 32 ranks x
# 2 threads, Sleipner (about 1 3/4 h) last.
#
# Before: setup_bench_env.sh (builds build/opm-simulators/bin/flow, checks out decks/).
# Usage:
#   ./bench_neural_cpr_table.sh                                  the eight decks above
#   DRY_RUN=1 ./bench_neural_cpr_table.sh                        print the plan only
#   DECK_LIST="spe9 spe11a" ./bench_neural_cpr_table.sh          some decks
#   nohup ./bench_neural_cpr_table.sh > table.out 2>&1 &         detached
# A rerun skips the runs that are done.  A file STOP in the output folder ends it before the next run.
# Output: OUT (default tmp/bench_neural_cpr_table_<host>): TABLE.md (the table, also printed at the end;
# rewrite it at any time with python3 paper/lodo_20261204/bench_table.py OUT), TALLY.md (every run),
# summary.txt, runs/.
# Launch and settings as paper/lodo_20261204/run_lodo_five.sh (see its header): pinned by default
# (32 ranks x 2 threads spread over the NUMA nodes); NPROCS, THREADS, PIN, MPI_ARGS, FLOW, DECKS, FLOW_LOCK.
R=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
W=$R/paper/lodo_20261204
export ARMS="amg_norule abort seed0_3of3 sel_3of3"
export DECK_LIST=${DECK_LIST:-spe9 spe10mod01 norne_msw norne smeaheia spe11a spe11b sleipner}
export OUT=${OUT:-$R/tmp/bench_neural_cpr_table_$(hostname -s)}
"$W/run_lodo_five.sh" "$@"
status=$?
if [[ "${DRY_RUN:-0}" == 1 || ! -d "$OUT/runs" ]]; then exit $status; fi
python3 "$W/bench_table.py" "$OUT" >"$OUT/TABLE.md.new" && mv "$OUT/TABLE.md.new" "$OUT/TABLE.md" &&
    { echo; cat "$OUT/TABLE.md"; }
exit $status
