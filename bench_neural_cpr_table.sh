#!/usr/bin/env bash
# bench_neural_cpr_table.sh: the neural CPR table, run from scratch on this machine.
#
# Decks: SPE9, SPE10 MOD01-01, Norne MSW, Norne, Smeaheia, SPE11A, SPE11B, Sleipner, in this order
# (quickest first, Sleipner last).  Per deck it runs Flow's default (the neural code switched off; three
# runs) and five arms:
#   AMG            neural AMG model alone: picks the prolongation damping and the coarsening target of the
#                  pressure AMG at each rebuild of the CPR preconditioner; three seeds
#   abort          neural abort model alone: gives up early on a time-step attempt that is likely to be cut
#                  anyway; three seeds
#   Pure neural    the Seed 0 neural AMG model + the three-of-three neural abort model (gives up only when
#                  all three abort seed models agree); one run
#   Neural choice  neural AMG model with a learned fallback (the Seed 0 model where the linear system
#                  looks like a training deck, else a fixed setting) + the three-of-three neural abort
#                  model; one run
#   Neural choice (Fallback to Flow default only)
#                  the same, except that where the linear system does not look like a training deck it
#                  always takes Flow's default setting, never the fixed tuned setting (damping 1.3,
#                  coarsening target 1200) + the three-of-three neural abort model; one run.  Elsewhere it
#                  repeats Neural choice.
# Every model acts from the first time step.
# Models: models/ (models/README.md).  all5 = trained on Norne, SPE9, SPE11A, SPE11B and Smeaheia;
# no<DECK> = the same without that deck.  A training deck runs with all5 (seen) and with its no<DECK> set
# (unseen); SPE10 MOD01-01, Norne MSW and Sleipner are test decks, in no training set (unseen).  Both
# Neural choice arms have hold-out models for SPE11A and SPE11B only, so they have no unseen run on SPE9,
# Norne and Smeaheia.
#
# 135 runs (24 default, 39 AMG, 39 abort, 13 pure neural, 10 Neural choice, 10 Neural choice with the
# fallback to Flow default only): about 5 h at 32 ranks x 2 threads, Sleipner (about 2 h) last.
#
# Before: ./setup_bench_env.sh (builds build/opm-simulators/bin/flow, checks out decks/).
# Usage:
#   ./bench_neural_cpr_table.sh                                  the eight decks (135 runs)
#   DEFAULT_RUNS=1 SEEDS=0 ./bench_neural_cpr_table.sh           quick: every run once (67 runs, about 2 1/2 h)
#   ARMS=neural_choice_default_fallback ./bench_neural_cpr_table.sh   one column: in the output folder of a
#                                                                     finished table its 10 runs (about 25 min)
#   DRY_RUN=1 ./bench_neural_cpr_table.sh                        check everything, print the plan, run nothing
#   DECK_LIST="spe9 spe11a" ./bench_neural_cpr_table.sh          some decks
#   nohup ./bench_neural_cpr_table.sh > table.out 2>&1 &         detached
# A rerun skips the runs that are done.  A file STOP in the output folder ends it before the next run.
# Output: OUT (default tmp/neural_cpr_table_<host>): TABLE.md (the table, then every run with its
# iteration counts; rewritten when a run starts and when it ends, printed at the end; by hand:
# python3 bench/table.py OUT), runs/ (Flow's output, one folder per run), queue.log.
#
# Launch.  Default: 32 MPI ranks x 2 threads, pinned (Open MPI: every rank on cores of its own, the same
# number of ranks on every NUMA node), as the runs of the paper.  On a machine where that does not fit,
# the script picks a launch that does and says so before the first run (bench/launch.sh):
#   - 32 ranks unpinned, if the machine has 32 x 2 cores but they do not split evenly over its NUMA
#     nodes, or if mpirun is not Open MPI;
#   - fewer ranks, if it has fewer than 32 x 2 cores: as many as fit, pinned where possible;
#   - one serial process per run, if there is no mpirun.
# Linux and macOS (unpinned there).  Needs bash 3.2 or later and python3 (3.8 or later, standard library).
# Every arm is compared with Flow's default run on the same machine with the same launch, so the table
# holds on any machine.  Iteration counts depend on the number of ranks (the grid is split differently),
# so they match the runs of the paper only at 32 ranks, and wall times only on the same machine.
# Your own choice wins: NPROCS, THREADS, PIN (0 = unpinned), MPI_ARGS (mpirun flags), e.g.
#   NPROCS=8 ./bench_neural_cpr_table.sh                         8 ranks x 2 threads
#   NPROCS=16 THREADS=1 PIN=0 ./bench_neural_cpr_table.sh        16 ranks x 1 thread, unpinned
# Fewer ranks take longer: roughly 5 h x 32 / NPROCS.  One output folder holds one launch.
# Other settings (bench/run_all.sh): FLOW, DECKS, MODELS (e.g. the folder of retrained models), ARMS, SEEDS,
# DEFAULT_RUNS, FLOW_LOCK, WAIT_QUIET.
R=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export DECK_LIST=${DECK_LIST:-spe9 spe10mod01 norne_msw norne smeaheia spe11a spe11b sleipner}
export OUT=${OUT:-$R/tmp/neural_cpr_table_$(hostname -s)}
exec "$R/bench/run_all.sh"
