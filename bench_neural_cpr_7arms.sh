#!/usr/bin/env bash
# bench_neural_cpr_7arms.sh: bench_neural_cpr.sh with seven arms, the nine without the two
# linear-solve abort arms (the arms of the leave-one-deck-out runs, paper/lodo_20261204):
#   neural-amg, neural-amg-norule, neural-abort, neural-abort-waits, neural-amg+abort,
#   neural-amg+abort-waits, neural-amg-norule+abort
# The -waits arms need opm-simulators ce00bf81e or later (OPM_CPR_ABORT_AFTER_FAILURE).
# Same options as bench_neural_cpr.sh; output in tmp/bench_neural_cpr_7arms (pairs 2 and 3:
# tmp/bench_neural_cpr_7arms_pair<PAIR>) unless OUTDIR is set.
#   NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr_7arms.sh
#   for p in 1 2 3; do PAIR=$p NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr_7arms.sh; done
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARMS=${ARMS:-neural-amg neural-amg-norule neural-abort neural-abort-waits neural-amg+abort neural-amg+abort-waits neural-amg-norule+abort}
if [[ "${PAIR:-1}" == 1 ]]; then export OUTDIR=${OUTDIR:-$W/tmp/bench_neural_cpr_7arms}
else export OUTDIR=${OUTDIR:-$W/tmp/bench_neural_cpr_7arms_pair$PAIR}; fi
exec "$W/bench_neural_cpr.sh" "$@"
