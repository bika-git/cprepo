#!/usr/bin/env bash
# 2026-12-04 leave-one-deck-out campaign: training of the neural models.
#   Rotation decks (each held out once): Norne, SPE9, SPE11A, SPE11B, Smeaheia.  Drogon is not used.
#   Test-only decks (in no training set): Norne MSW, SPE10 MOD01-01, SPE10 MOD02-01, Sleipner.
# Model sets: all5 = all five rotation decks; noX = all but deck X (X = NORNE, SPE9, SPE11A, SPE11B,
# SMEAHEIA).  Same recipes and seeds as the main models (models/README.md):
#   neural AMG model (picks the AMG prolongation damping and coarsening target at each AMG rebuild),
#     five inputs 25,1,21,24,4, train_cpr_amg_policy.py --relative --newton-cost --standardise
#     --sample-every 0, packs p1-p3 = seeds 42/100/200, 300/400/500, 600/700/800
#     -> models/amg/5in_lodo_<set>_p{1,2,3}.model
#   neural abort model (decides when to give up on a time-step attempt early),
#     train_abort_policy.py --residual cnv --hidden 16 --epochs 60 --flow-guards, seeds 0, 1, 2
#     -> models/abort/cnv_lodo_<set>_s{0,1,2}.model
# Data per deck:
#   Norne, SPE9: release AMG sweeps of 1 Dec (9 settings x passes a, b, c); the abort model also gets
#     their 24 Flow-default label runs (old release, 12 Nov), as the main models do.
#   SPE11A, SPE11B: release AMG sweeps of 30 Nov (9 x 3).
#   Smeaheia: this campaign's release sweep (driver.py, 9 x 3), in place of the old 6-setting sweep;
#     pd1.6 ct1200 and ct600 crash in all three passes (Flow exception in the well code at report
#     step 51), so 7 settings x 3 are used.
# Abort-model test DBGs (printed evaluation only, not used in training): the main models' list, plus
# for a fold the held-out deck's three Flow's-default-setting sweep runs.
# Single-threaded BLAS (deterministic).  No Flow run.
# Training data: training_data/lodo_training_data_20261204.tar.zst (README "Training data"); unpacked, it is
# WORK.  WORK = the folder that holds 5release/, 4masterremove/ and 2remove/ as on the machine of the paper.
# Environment: WORK (required), NC (folder of the training programs, default opm-simulators/doc/neural_cpr
# of this repository, i.e. dfe494fdd after setup_bench_env.sh), OUT (lists/, models/, logs/; default this
# folder).
set -u
W=${WORK:?set WORK to the folder that holds the training data listed above (training_data/ in the repository)}
C=$W/5release/cprepo
L=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$L/../.." && pwd)
OUT=${OUT:-$L}
S=$C/tmp/sweeps_spe11_rel_20261130
R=$C/tmp/sweeps_rel_spe9_norne_drogon_20261201
P=$C/tmp/retrain_rel2_20261201
M=$W/4masterremove/cprepo
T=$M/tmp/sweeps_conv_20261126
NC=${NC:-$REPO/opm-simulators/doc/neural_cpr}
[ -f $NC/train_cpr_amg_policy.py ] && [ -f $NC/train_abort_policy.py ] || { echo "no training programs in $NC (set NC)" >&2; exit 1; }
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1
log() { echo "$(date '+%F %T') $*"; }
# the lists of the 1 Dec retrain hold paths under the machine's workspace or relative to WORK: make them WORK paths
wpath() { sed -E "s|^/home/AD.NORCERESEARCH.NO/bika/workstation/||; s|^([^/])|$W/\1|"; }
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
md5sum models/amg/*.model* models/abort/*.model* > models/md5.txt 2>/dev/null
log "training done (all models written: $ok)"
[ $ok = 1 ]
