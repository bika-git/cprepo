#!/usr/bin/env bash
# 2026-12-04 leave-one-deck-out campaign queue, systemd user unit lodo-20261204, started from a shell
# with the build's environment with
#   systemd-run --user --unit=lodo-20261204 --collect --setenv=PATH="$PATH" /bin/bash -c \
#     'exec bash <this dir>/run_queue.sh >> <this dir>/queue.log 2>&1'
# Steps:
#   1. wait until the paper campaign's queue (paper/paper_decks_20261203/queue.sh) has stopped at the
#      STOP file placed for this campaign (after its SPE11C default run), and no Flow runs;
#   2. Smeaheia release AMG sweep (driver.py, passes a, b, c);
#   3. training (train.sh -> train.log);
#   4. the Flow runs of jobs.txt in order (re-read before every job; finished ones go to jobs_done.txt);
#   5. remove the paper campaign's STOP file and restart its queue as unit paper-queue-20261204 (its
#      six SPE11C model runs), appending to its queue3.log.
# A file named STOP in this folder ends this queue before the next sweep pass or job; the paper queue is
# then NOT restarted (restart it by hand).  Stop at once: systemctl --user stop lodo-20261204 (same).
# A rerun skips what is done (sweep_done, train_done, jobs_done.txt, finished runs).
set -u
L=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
R=$(cd "$L/../.." && pwd)
PW=$R/paper/paper_decks_20261203
SMEAHEIA=decks/simulation_models_SMEAHEIA/Simulation_Models_SMEAHEIA/data/Gassnova_simulation_model_FF_SMEAHEIA_21.DATA
log() { echo "$(date '+%F %T') $*"; }
flow_procs() { ps -eo comm= | grep -c '^flow'; }
paper_queue_running() { pgrep -u "$USER" -f '^bash \./queue\.sh$' >/dev/null; }
restart_paper() {
    if [[ -e $PW/STOP ]]; then
        if grep -q lodo_20261204 "$PW/STOP"; then rm -f "$PW/STOP"
        else log "the paper campaign's STOP file is not ours: its queue is not restarted"; return; fi
    fi
    if paper_queue_running; then log "the paper queue runs already"; return; fi
    systemd-run --user --unit=paper-queue-20261204 --collect /bin/bash -c \
        "cd $PW && exec bash ./queue.sh >> $PW/queue3.log 2>&1" \
        && log "paper queue restarted as unit paper-queue-20261204" \
        || log "FAILED to restart the paper queue: restart it by hand"
}
cd $L || exit 1
for v in $(compgen -e | grep '^OPM_'); do unset "$v"; done
touch jobs_done.txt

log "waiting for the paper queue to stop at its STOP file and for no Flow run"
while paper_queue_running; do sleep 30; done
while (( $(flow_procs) > 0 )); do sleep 30; done
log "paper queue stopped, no Flow running"

if [[ ! -e sweep_done ]]; then
    for p in a b c; do
        [[ -e STOP ]] && { log "STOP file: queue ends before Smeaheia sweep pass $p"; exit 0; }
        (cd $R && python3 -u $L/driver.py $p $SMEAHEIA) || { log "Smeaheia sweep pass $p failed"; restart_paper; exit 1; }
        log "Smeaheia sweep pass $p done"
    done
    touch sweep_done
fi

if [[ ! -e train_done ]]; then
    log "training"
    if bash $L/train.sh > $L/train.log 2>&1; then touch train_done; log "training done"
    else log "training failed (train.log)"; restart_paper; exit 1; fi
fi

while :; do
    next=$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' jobs.txt | grep -v '^$' \
           | grep -v -x -F -f jobs_done.txt | head -1)
    [[ -z "$next" ]] && break
    [[ -e STOP ]] && { log "STOP file: queue ends before '$next' (paper queue not restarted)"; exit 0; }
    echo "== $(date '+%F %T') $next"
    # shellcheck disable=SC2086
    ./run_lodo.sh $next
    echo "$next" >> jobs_done.txt
done
log "runs done"
./run_lodo.sh summary > summary.txt
restart_paper
log "queue done"
