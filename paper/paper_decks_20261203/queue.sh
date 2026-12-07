#!/usr/bin/env bash
# Runs the jobs of jobs.txt one after another; a line holds the arguments of
# run_models.sh ("<deck> <arm> <seed> [unseen]"), # starts a comment.
# jobs.txt is read again before every job, so jobs can be added or reordered
# while the queue runs (write jobs.txt.new, then mv it over jobs.txt).
# Finished jobs (also failed ones) go to jobs_done.txt.  A file named STOP ends
# the queue before the next job.
set -u
W=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$W"
touch jobs_done.txt
while :; do
    next=$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' jobs.txt | grep -v '^$' \
           | grep -v -x -F -f jobs_done.txt | head -1)
    if [[ -z "$next" ]]; then break; fi
    if [[ -e STOP ]]; then echo "$(date '+%F %T') STOP file: queue ends before '$next'"; exit 0; fi
    echo "== $(date '+%F %T') $next"
    # The job's words are run_models.sh arguments on purpose.
    # shellcheck disable=SC2086
    ./run_models.sh $next
    echo "$next" >>jobs_done.txt
done
echo "queue done $(date '+%F %T')"
