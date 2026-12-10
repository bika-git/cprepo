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
#
# Launch.  Default: 32 MPI ranks x 2 threads, pinned (Open MPI: every rank on cores of its own, spread
# evenly over the NUMA nodes), as the runs of the paper.  On a machine where that does not fit, the
# script picks a launch that does, says so before the first run, and records it in OUT/nprocs.txt:
#   - 32 ranks unpinned, if the machine has at least 32 x 2 cores but they do not split evenly over its
#     NUMA nodes, or if mpirun is not Open MPI (the pinned flags are Open MPI's);
#   - fewer ranks, if it has fewer than 32 x 2 cores: as many as fit, pinned where possible;
#   - one serial process per run, without mpirun, if there is no mpirun.
# Linux and macOS.  On macOS (no lscpu; Open MPI cannot bind there) the launch is always unpinned: up to
# 32 ranks, as many as the physical cores hold.  Needs bash (3.2 or later) and python3 (standard library).
# Every arm is compared with Flow's default run on the same machine with the same launch, so the table
# holds on any machine.  Iteration counts depend on the number of ranks (the grid is split differently),
# so they match the runs of the paper only at 32 ranks, and wall times only on the same machine.
# Your own choice always wins: NPROCS, THREADS, PIN (0 = unpinned), MPI_ARGS (mpirun flags), e.g.
#   NPROCS=8 ./bench_neural_cpr_table.sh                         8 ranks x 2 threads
#   NPROCS=16 THREADS=1 PIN=0 ./bench_neural_cpr_table.sh        16 ranks x 1 thread, unpinned
# Fewer ranks take longer: roughly 4 1/2 h x 32 / NPROCS.  One output folder holds one rank count.
# Other settings as paper/lodo_20261204/run_lodo_five.sh (see its header): FLOW, DECKS, FLOW_LOCK.
R=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
W=$R/paper/lodo_20261204
export ARMS="amg_norule abort seed0_3of3 sel_3of3"
export DECK_LIST=${DECK_LIST:-spe9 spe10mod01 norne_msw norne smeaheia spe11a spe11b sleipner}
export OUT=${OUT:-$R/tmp/bench_neural_cpr_table_$(hostname -s)}
export THREADS=${THREADS:-2}

# ---- fit the launch to this machine, unless NPROCS or MPI_ARGS was given
WANT=32
note=
if [[ -z "${NPROCS:-}" && -z "${MPI_ARGS+x}" ]]; then
    if command -v lscpu >/dev/null 2>&1; then
        nodes=$(lscpu -p=NODE | grep -v '^#' | sort -u | wc -l)
        cores=$(lscpu -p=CORE | grep -v '^#' | sort -u | wc -l)
        per_node=$(lscpu -p=CORE,NODE | grep -v '^#' | sort -u |
                   awk -F, '{c[$2]++} END {m = 0; for (n in c) if (m == 0 || c[n] < m) m = c[n]; print m}')
        pin=${PIN:-1}
    else   # macOS, or a Linux without lscpu: no NUMA layout to pin to
        nodes=0; per_node=0; pin=0
        cores=$(sysctl -n hw.physicalcpu 2>/dev/null || nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
        note="no lscpu on this system ($(uname -s)): unpinned launch"
    fi
    if ! command -v mpirun >/dev/null 2>&1; then
        NPROCS=1; pin=0
        note="no mpirun: one serial Flow process per run"
    else
        if [[ "$pin" == 1 ]] && ! mpirun --version 2>&1 | grep -q 'Open MPI'; then
            pin=0; note="mpirun is not Open MPI: unpinned launch (no binding flags)"
        fi
        # --bind-to none is Open MPI's flag: no launch flags for another mpirun
        mpirun --version 2>&1 | grep -q 'Open MPI' || export MPI_ARGS=
        if [[ "$pin" == 1 ]] && (( nodes >= 1 && WANT % nodes == 0 && WANT / nodes * THREADS <= per_node )); then
            NPROCS=$WANT                                         # the launch of the paper
        elif (( cores >= WANT * THREADS )); then
            NPROCS=$WANT; [[ "$pin" == 1 ]] && pin=0             # all 32 ranks, unpinned
            note=${note:-"$WANT ranks x $THREADS threads do not split evenly over the $nodes NUMA nodes ($per_node cores each): $WANT ranks unpinned"}
        else
            per=0; (( nodes >= 1 && per_node >= THREADS )) && per=$(( per_node / THREADS ))
            (( nodes >= 1 && per > WANT / nodes )) && per=$(( WANT / nodes ))
            if [[ "$pin" == 1 ]] && (( per >= 1 )); then
                NPROCS=$(( nodes * per ))
            else
                pin=0; NPROCS=$(( cores / THREADS )); (( NPROCS < 1 )) && NPROCS=1
            fi
            note="${note:+$note; }this machine has fewer cores ($cores) than $WANT ranks x $THREADS threads need: $NPROCS rank$( ((NPROCS > 1)) && echo s) x $THREADS threads, $([[ "$pin" == 1 ]] && echo pinned || echo unpinned)"
        fi
    fi
    export NPROCS PIN=$pin
fi
export NPROCS=${NPROCS:-$WANT}
# A rank count given by hand: still no pinned launch where there is none (no lscpu; not Open MPI).
if [[ -z "${MPI_ARGS+x}" ]]; then
    command -v lscpu >/dev/null 2>&1 || export PIN=${PIN:-0}
    if command -v mpirun >/dev/null 2>&1 && ! mpirun --version 2>&1 | grep -q 'Open MPI'; then export MPI_ARGS=; fi
fi
if [[ -n "$note" ]]; then
    echo "bench_neural_cpr_table.sh: $note."
    if (( NPROCS == WANT )); then
        echo "  Same iteration counts as the runs of the paper (32 ranks); unpinned walls are higher and vary more between runs."
    else
        echo "  Iteration counts at $NPROCS rank$( ((NPROCS > 1)) && echo s) differ from the runs of the paper (32 ranks); the table compares every arm with Flow's default of this launch."
    fi
fi
if [[ -f "$OUT/nprocs.txt" && "$(cat "$OUT/nprocs.txt")" != "$NPROCS ranks x $THREADS threads" ]]; then
    echo "ERROR: $OUT holds runs with $(cat "$OUT/nprocs.txt"), not $NPROCS ranks x $THREADS threads: use another OUT, or set NPROCS and THREADS" >&2
    exit 1
fi
if [[ "${DRY_RUN:-0}" != 1 ]]; then mkdir -p "$OUT" && echo "$NPROCS ranks x $THREADS threads" >"$OUT/nprocs.txt"; fi
"$W/run_lodo_five.sh" "$@"
status=$?
if [[ "${DRY_RUN:-0}" == 1 || ! -d "$OUT/runs" ]]; then exit $status; fi
python3 "$W/bench_table.py" "$OUT" >"$OUT/TABLE.md.new" && mv "$OUT/TABLE.md.new" "$OUT/TABLE.md" &&
    { echo; cat "$OUT/TABLE.md"; }
exit $status
