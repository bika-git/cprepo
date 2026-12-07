#!/usr/bin/env bash
# 2026-12-05: generic run chain (same as linabort_20261204/la_chain.sh): one "deck arm seed [unseen]" per
# argument, in the order given, each run under the lock file FLOW_LOCK (default flow.lock here), so that
# several queues on one machine take turns.
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
for job in "$@"; do
    echo "$(date +%T) $job"
    # shellcheck disable=SC2086
    flock "${FLOW_LOCK:-flow.lock}" ./run_models.sh $job
done
echo "$(date +%T) chain done"
