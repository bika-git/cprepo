#!/usr/bin/env bash
# bench_neural_cpr_9arms.sh: bench_neural_cpr.sh with all nine arms (see its header):
#   neural-amg, neural-amg-norule, neural-abort, neural-abort-waits, neural-amg+abort,
#   neural-amg+abort-waits, neural-amg-norule+abort, neural-linsolve-abort,
#   neural-amg+abort+linsolve-abort
# The two linear-solve abort arms need opm-simulators dfe494fdd or later (OPM_CPR_LINABORT_*).
# Same options as bench_neural_cpr.sh; output in tmp/bench_neural_cpr_9arms (pairs 2 and 3:
# tmp/bench_neural_cpr_9arms_pair<PAIR>) unless OUTDIR is set.
#   NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr_9arms.sh
#   for p in 1 2 3; do PAIR=$p NPROCS=32 FLOW_THREADS=2 ./bench_neural_cpr_9arms.sh; done
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARMS=${ARMS:-neural-amg neural-amg-norule neural-abort neural-abort-waits neural-amg+abort neural-amg+abort-waits neural-amg-norule+abort neural-linsolve-abort neural-amg+abort+linsolve-abort}
if [[ "${PAIR:-1}" == 1 ]]; then export OUTDIR=${OUTDIR:-$W/tmp/bench_neural_cpr_9arms}
else export OUTDIR=${OUTDIR:-$W/tmp/bench_neural_cpr_9arms_pair$PAIR}; fi
exec "$W/bench_neural_cpr.sh" "$@"
