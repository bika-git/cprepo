#!/usr/bin/env bash
# train.sh: trains the 18 neural AMG models and the 18 neural abort models from the recorded Flow runs.
# train_neural_cpr.sh (repository root) calls it; no Flow run is made.
#
#   Training decks (each held out once): Norne, SPE9, SPE11A, SPE11B, Smeaheia.
#   Model sets: all5 = all five decks; noX = all but deck X (X = NORNE, SPE9, SPE11A, SPE11B, SMEAHEIA).
#   neural AMG model (picks the AMG prolongation damping and coarsening target at each AMG rebuild),
#     five inputs 25,1,21,24,4, programs/train_cpr_amg_policy.py --relative --newton-cost --standardise
#     --sample-every 0, packs p1-p3 = seeds 42/100/200, 300/400/500, 600/700/800
#     -> OUT/models/amg/5in_lodo_<set>_p{1,2,3}.model
#   neural abort model (decides when to give up on a time-step attempt early),
#     programs/train_abort_policy.py --residual cnv --hidden 16 --epochs 60 --flow-guards, seeds 0, 1, 2
#     -> OUT/models/abort/cnv_lodo_<set>_s{0,1,2}.model
# Data per deck (README.md here says how each part was recorded):
#   Norne, SPE9: AMG sweeps of 1 Dec (9 settings x passes a, b, c); the abort model also gets their 24
#     Flow-default label runs each (12 Nov).
#   SPE11A, SPE11B: AMG sweeps of 30 Nov (9 x 3).
#   Smeaheia: AMG sweep of 4 Dec (9 x 3); pd1.6 ct1200 and ct600 crash in all three passes (Flow exception
#     in the well code at report step 51), so 7 settings x 3 are used.
# Abort-model test DBGs (printed evaluation only, not used in training): the SPE11A and SPE11B default
# runs of the list file, plus for a hold-out set the held-out deck's three Flow's-default-setting sweep runs.
# Single-threaded BLAS (a rerun gives the same files).  One set at a time, six processes each.
# Environment: WORK (required: the unpacked data/training_data.tar.xz, i.e. the folder that holds
# 5release/, 4masterremove/ and 2remove/, the workspace folders of the machine of the paper), OUT (lists/,
# models/, logs/ are written there; required), NC (folder of the training programs, default programs/ here).
set -u
W=${WORK:?set WORK to the folder of the unpacked training data (train_neural_cpr.sh does it)}
C=$W/5release/cprepo
L=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUT=${OUT:?set OUT to the folder for lists/, models/ and logs/}
S=$C/tmp/sweeps_spe11_rel_20261130
R=$C/tmp/sweeps_rel_spe9_norne_drogon_20261201
P=$C/tmp/retrain_rel2_20261201
M=$W/4masterremove/cprepo
T=$M/tmp/sweeps_conv_20261126
NC=${NC:-$L/programs}
[ -f $NC/train_cpr_amg_policy.py ] && [ -f $NC/train_abort_policy.py ] || { echo "no training programs in $NC (set NC)" >&2; exit 1; }
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1
log() { echo "$(date '+%F %T') $*"; }
# the list files of the 1 Dec retrain hold paths relative to WORK: make them WORK paths
wpath() { sed -E "s|^([^/])|$W/\1|"; }
mkdir -p $OUT && cd $OUT || exit 1
mkdir -p lists models/amg models/abort logs
DECKS="NORNE SPE9 SPE11A SPE11B SMEAHEIA"
SETS="all5 noNORNE noSPE9 noSPE11A noSPE11B noSMEAHEIA"
for s in $SETS; do
  for f in models/amg/5in_lodo_${s}_p{1,2,3}.model models/abort/cnv_lodo_${s}_s{0,1,2}.model; do
    [ -e $f ] && { log "STOP: $f exists"; exit 1; }
  done
done

# ---- per-deck lists: sweep dir pattern, deck stem as the sweep names it
sweep_dirs() {
  case $1 in
    NORNE)    echo $R/sweep_amg_norne_atw2013_rel_{a,b,c} ;;
    SPE9)     echo $R/sweep_amg_spe9_rel_{a,b,c} ;;
    SPE11A)   echo $S/sweep_amg_spe11a_rel_{a,b,c} ;;
    SPE11B)   echo $S/sweep_amg_spe11b_rel_{a,b,c} ;;
    SMEAHEIA) echo $C/tmp/lodo_20261204/sweep_amg_gassnova_simulation_model_ff_smeaheia_21_rel_{a,b,c} ;;
  esac
}
stem() {
  case $1 in
    NORNE) echo NORNE_ATW2013 ;; SPE9) echo SPE9 ;; SPE11A) echo SPE11A ;; SPE11B) echo SPE11B ;;
    SMEAHEIA) echo Gassnova_simulation_model_FF_SMEAHEIA_21 ;;
  esac
}
for d in $DECKS; do
  st=$(stem $d); : > lists/csv_$d.txt; : > lists/dbg_$d.txt; : > lists/test_$d.txt
  for sw in $(sweep_dirs $d); do
    for pd in 1.0 1.3 1.6; do
      for ct in 1200 600 300; do
        csv=$sw/${st}_pd${pd}_ct${ct}.csv
        # a sweep run that crashed (driver.py renames its CSV <name>.failed-exit<code>.csv) is left out,
        # CSV and DBG (Smeaheia pd1.6 ct1200/ct600: Flow exception in the well code at report step 51);
        # the default setting must be there (--relative needs it)
        if [ ! -e $csv ] && ls $sw/${st}_pd${pd}_ct${ct}.failed-*.csv >/dev/null 2>&1 \
           && ! { [ $pd = 1.0 ] && [ $ct = 1200 ]; }; then
          log "deck $d: $(basename $sw) pd${pd}_ct${ct} crashed in the sweep, left out"; continue
        fi
        [ -s $csv ] || { log "STOP: missing $csv"; exit 1; }
        echo $csv >> lists/csv_$d.txt
        dbgs=( $sw/$st/pd${pd}_ct${ct}/*.DBG )
        [ ${#dbgs[@]} -eq 1 ] && [ -s "${dbgs[0]}" ] || { log "STOP: not one DBG in $sw/$st/pd${pd}_ct${ct}"; exit 1; }
        echo ${dbgs[0]} >> lists/dbg_$d.txt
        [ $pd = 1.0 ] && [ $ct = 1200 ] && echo ${dbgs[0]} >> lists/test_$d.txt
      done
    done
  done
done
# the 24 Flow-default label runs of Norne and SPE9 (old release), taken from the main models' list
grep -E '/sweep_default_20261112/NORNE_ATW2013/' $P/dbgs_train6rel2.txt | wpath >> lists/dbg_NORNE.txt
grep -E '/sweep_default_20261112/SPE9/' $P/dbgs_train6rel2.txt | wpath >> lists/dbg_SPE9.txt
wpath < $P/dbgs_test.txt > lists/test_base.txt
for d in $DECKS; do log "deck $d: $(wc -l < lists/csv_$d.txt) CSVs, $(wc -l < lists/dbg_$d.txt) abort DBGs"; done
[ $(wc -l < lists/dbg_NORNE.txt) -eq 51 ] && [ $(wc -l < lists/dbg_SPE9.txt) -eq 51 ] || { log "STOP: Norne/SPE9 label runs not found"; exit 1; }
for s in $SETS; do
  : > lists/csvs_$s.txt; : > lists/dbgs_$s.txt; cp lists/test_base.txt lists/test_$s.txt
  for d in $DECKS; do
    if [ $s = no$d ]; then cat lists/test_$d.txt >> lists/test_$s.txt; continue; fi
    cat lists/csv_$d.txt >> lists/csvs_$s.txt; cat lists/dbg_$d.txt >> lists/dbgs_$s.txt
  done
  log "set $s: $(wc -l < lists/csvs_$s.txt) CSVs, $(wc -l < lists/dbgs_$s.txt) abort DBGs, $(wc -l < lists/test_$s.txt) test DBGs"
done
for f in $(cat lists/csvs_*.txt lists/dbgs_*.txt lists/test_*.txt | sort -u); do
  [ -s $f ] || { log "STOP: missing $f"; exit 1; }
done

# ---- training: one set at a time, six single-threaded processes each
cd $NC || exit 1
for s in $SETS; do
  i=0
  for seeds in "42 100 200" "300 400 500" "600 700 800"; do
    i=$((i+1))
    python3 train_cpr_amg_policy.py --csvs $(cat $OUT/lists/csvs_$s.txt) --features 25,1,21,24,4 --relative \
      --newton-cost --standardise --seeds $seeds --sample-every 0 --out $OUT/models/amg/5in_lodo_${s}_p$i.model \
      > $OUT/logs/5in_lodo_${s}_p$i.log 2>&1 &
  done
  for k in 0 1 2; do
    python3 train_abort_policy.py --train $(cat $OUT/lists/dbgs_$s.txt) --test $(cat $OUT/lists/test_$s.txt) \
      --flow-guards --csv-dir $M/tmp/abort_cnv_20261127/csv_conv --csv-dir $T --hidden 16 --epochs 60 \
      --seed $k --residual cnv --out $OUT/models/abort/cnv_lodo_${s}_s$k.model > $OUT/logs/cnv_lodo_${s}_s$k.log 2>&1 &
  done
  wait
  log "set $s trained"
done
cd $OUT
ok=1
for s in $SETS; do
  for f in models/amg/5in_lodo_${s}_p{1,2,3}.model models/abort/cnv_lodo_${s}_s{0,1,2}.model; do
    [ -s $f ] && [ -s $f.meta ] || { log "FAILED: $f (see logs/)"; ok=0; }
  done
done
log "training done (all models written: $ok)"
[ $ok = 1 ]
