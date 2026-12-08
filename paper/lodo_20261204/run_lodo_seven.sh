#!/usr/bin/env bash
# run_lodo_seven.sh: the seven-arm leave-one-deck-out benchmark (2026-12-07) = run_lodo_five.sh with its
# five arms (amg, abort, abort_sw, pair, pair_sw) plus
#   amg_norule   neural AMG model alone, acting from the first step (no after-failure rule)
#   pair_norule  that AMG model + neural abort model from the first step
# The two no-rule arms show what the AMG model's rule is for.  Same settings, usage and output folder as
# run_lodo_five.sh (see its header; pinned launch and three default runs by default): after a five-arm
# run in the same folder only the 84 no-rule runs are added.  27 default + 198 model runs in all.
#   ./run_lodo_seven.sh                      all nine decks
#   DRY_RUN=1 ./run_lodo_seven.sh            the plan only
#   nohup ./run_lodo_seven.sh > seven.out 2>&1 &
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARMS=${ARMS:-amg amg_norule abort abort_sw pair pair_sw pair_norule}
exec "$W/run_lodo_five.sh" "$@"
