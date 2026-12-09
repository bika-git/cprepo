#!/usr/bin/env bash
# run_lodo_selector.sh: the seven-arm leave-one-deck-out benchmark (run_lodo_seven.sh) plus the three
# single-model arms of 9 Dec (selector/README.md), each with the three-of-three neural abort model:
#   tuned_3of3   the tuned AMG setting (prolongation damping 1.3, coarsen target 1200) at every rebuild
#   guard_3of3   grid-size guard
#   sel_3of3     neural AMG model with a learned fallback ("revised selector")
# These arms have one model file per set and no seeds: one run per deck and set, for the sets whose AMG
# model file exists (guard_3of3 and sel_3of3: all5, and the hold-out sets of SPE11A and SPE11B).
# Same settings, usage and output folder as run_lodo_five.sh / run_lodo_seven.sh (see the header of
# run_lodo_five.sh; pinned launch and three default runs by default): after a seven-arm run in the same
# folder only the 36 single-model runs are added (about 1 h 25 min at 32 ranks x 2 threads, Sleipner
# 35 min of it); from an empty folder 27 default + 198 + 36 model runs.
# Output: TALLY.md with three more columns, and SELECTOR_TABLE.md (selector/table.py: Flow's default, the
# three arms and the quickest seed of the pair arms, per deck, seen and unseen).
#   ./run_lodo_selector.sh                                         all nine decks
#   DRY_RUN=1 ./run_lodo_selector.sh                               the plan only
#   ARMS="tuned_3of3 guard_3of3 sel_3of3" ./run_lodo_selector.sh   the three arms and the default runs only
#   nohup ./run_lodo_selector.sh > selector.out 2>&1 &
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARMS=${ARMS:-amg amg_norule abort abort_sw pair pair_sw pair_norule tuned_3of3 guard_3of3 sel_3of3}
exec "$W/run_lodo_five.sh" "$@"
