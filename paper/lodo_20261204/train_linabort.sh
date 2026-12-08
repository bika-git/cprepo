#!/usr/bin/env bash
# 2026-12-07: neural linear-solve abort models for the leave-one-deck-out design (arms la and pair_la of
# run_lodo.sh).  The model ends a linear solve it expects to miss the relaxed tolerance at the iteration
# cap.  Recipe of the paper campaign's models (../paper_decks_20261203/linabort_20261204,
# train_linabort.py with its defaults: 13 inputs, one hidden layer of 16, 80 epochs, negative weight 3,
# three seeds), but on the rotation decks only:
#   all5        trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia
#   no<DECK>    the same without that deck (SPE11A and SPE11B: without their default and pair logs)
# Norne MSW and SPE10 MOD02-01, which the paper campaign's models were trained on, are test-only here: in
# no set; they are given to train_linabort.py only as excluded runs, so its replay shows them as unseen.
# Residual logs (training_data/ of this folder, see README "Training data"; WORK = the folder that holds
# 5release/cprepo/tmp, e.g. the unpacked archive):
#   paper campaign runs, tmp/paper_decks_20261203/runs: <deck>_linlog_s0 (Flow's default with
#     --linear-solver-verbosity=2) and spe11a/spe11b_pair_lalog_s0 (pair with OPM_CPR_LINABORT_LOG);
#   tmp/lodo_20261204/runs/norne_lalog, spe9_lalog: made with "run_lodo.sh <deck> lalog 0".
# Norne and SPE9 have no failing linear solve at Flow's default: they add only solves the model must not end.
# Single-threaded BLAS, so that a rerun gives the same models (md5 in ../../neural_models/lodo/linabort).
# Writes $OUT/models/linabort/lin_lodo_<set>_s<i>.model (+ .meta) and $OUT/logs/train_linabort_<set>.log;
# OUT defaults to this folder.  No Flow run; about a minute per set.
set -euo pipefail
W=${WORK:?set WORK to the folder that holds the residual logs listed above (training_data/ in the repository)}
L=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUT=${OUT:-$L}
LA=$(cd "$L/../paper_decks_20261203/linabort_20261204" && pwd)
P=$W/5release/cprepo/tmp/paper_decks_20261203/runs
LR=$W/5release/cprepo/tmp/lodo_20261204/runs
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1

ROTATION=(norne="$LR/norne_lalog" spe9="$LR/spe9_lalog"
          spe11a="$P/spe11a_linlog_s0" spe11a_pair="$P/spe11a_pair_lalog_s0"
          spe11b="$P/spe11b_linlog_s0" spe11b_pair="$P/spe11b_pair_lalog_s0"
          smeaheia="$P/smeaheia_linlog_s0")
TEST_ONLY=(norne_msw="$P/norne_msw_linlog_s0" spe10mod02="$P/spe10mod02_linlog_s0")
for a in "${ROTATION[@]}" "${TEST_ONLY[@]}"; do
    d=${a#*=}
    [[ -d "$d" && "$(cat "$d/exit_code" 2>/dev/null)" == 0 ]] || { echo "missing or failed log run: $d" >&2; exit 1; }
done

mkdir -p "$OUT/models/linabort" "$OUT/logs"
declare -A HELD=([all5]="" [noNORNE]=norne [noSPE9]=spe9 [noSPE11A]=spe11a,spe11a_pair
                 [noSPE11B]=spe11b,spe11b_pair [noSMEAHEIA]=smeaheia)
for set in all5 noNORNE noSPE9 noSPE11A noSPE11B noSMEAHEIA; do
    excl=norne_msw,spe10mod02${HELD[$set]:+,${HELD[$set]}}
    echo "$(date '+%F %T') $set (left out: $excl)"
    (cd "$LA" && python3 train_linabort.py --out "$OUT/models/linabort/lin_lodo_$set" --exclude "$excl" \
        "${ROTATION[@]}" "${TEST_ONLY[@]}") >"$OUT/logs/train_linabort_$set.log" 2>&1
    head -2 "$OUT/logs/train_linabort_$set.log"
done
(cd "$OUT/models/linabort" && md5sum lin_lodo_*.model lin_lodo_*.meta > md5.txt)
echo "$(date '+%F %T') done"
