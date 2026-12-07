#!/usr/bin/env bash
# 2026-12-04 night: runs for the linear-solve abort, one "deck arm seed [unseen]" per argument, in the
# order given, each under the lock file FLOW_LOCK (default flow.lock in ..), so that queues take turns.  Environment (LA_TAG,
# LA_THR) passes through to run_models.sh.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
for job in "$@"; do
    echo "$(date +%T) $job"
    # shellcheck disable=SC2086
    flock "${FLOW_LOCK:-flow.lock}" ./run_models.sh $job
done
echo "$(date +%T) chain done"
