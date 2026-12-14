#!/usr/bin/env bash
# train_neural_cpr.sh: retrains every model of the table from the recorded Flow runs and compares the
# result with the models of the repository.  No Flow build and no Flow run is needed.
#
#   ./tools/train_neural_cpr.sh                 a few minutes on six cores
#   OUT=/path/to/folder ./tools/train_neural_cpr.sh
#
# Steps:
#   1. train/unpack_data.py: unpacks train/data/training_data.tar.xz (14 MB; 570 MB unpacked: the recorded
#      Flow output of the training runs) into OUT/data and checks every file against
#      train/data/MANIFEST.sha256
#   2. train/train.sh: the 18 neural AMG models and the 18 neural abort models (six model sets x three
#      seeds), with the training programs in train/programs/
#   3. train/build_unanimous_abort.py and train/build_majority_abort.py: the six three-of-three and the six
#      two-of-three neural abort models, from the abort models of step 2 (nothing is trained: the three
#      seeds' weights in one file); train/build_fixed_amg.py: the two fixed AMG settings of the SPE11 tables
#      as model files (nothing is trained)
#   4. train/train_reliability_selector.py: the six neural AMG models with a tuned fallback ("Neural,
#      tuned fallback", one per model set), from the Seed 0 AMG models of step 2, train/states/ and
#      train/training_windows.csv, and the six with a default fallback ("Neural, default fallback": the
#      same models, the fixed tuned setting taken out)
#   5. train/check_models.py: compares the 62 new models and their .meta files with models/md5.txt
# train/README.md says where each part of the data comes from.
#
# Output: OUT (default tmp/train_neural_cpr): models/ (the new models), logs/ (one training log per model),
# lists/ (the files each model set was trained on), training.json (fitted values of step 4), versions.txt,
# data/ (the unpacked training data; kept for a rerun).
# The table with the new models: MODELS=OUT/models ./bench_neural_cpr_table.sh
#
# Needs bash and python3 (3.8 or later) with numpy and scipy.  With numpy 1.26.4 and scipy 1.11.4
# (train/requirements.txt) the 62 models come out byte for byte as in models/.  With another numpy or BLAS
# library the neural AMG models can come out with other weights (train/README.md); step 5 then names the
# files and the size of the difference, and the exit code is 2.
# Exit code: 0 = every model identical, 2 = trained, but some files differ, 1 = a step failed.
set -u
R=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$R/train
OUT=${OUT:-$R/tmp/train_neural_cpr}
die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "$(date '+%F %T') $*"; }

case "$R$OUT" in *[[:space:]]*) die "the training scripts do not take paths with spaces: $R, $OUT" ;; esac
command -v python3 >/dev/null 2>&1 || die "python3 not found"
python3 -c 'import numpy, scipy' 2>/dev/null || die "python3 needs numpy and scipy (pip install numpy scipy)"
mkdir -p "$OUT" || die "cannot create $OUT"
OUT=$(cd "$OUT" && pwd)
if compgen -G "$OUT/models/*/*.model" >/dev/null; then
    die "$OUT holds models already: remove $OUT/models, $OUT/lists and $OUT/logs, or set OUT to another folder"
fi
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
python3 -c 'import sys, platform, numpy, scipy
print("Python", platform.python_version(), "numpy", numpy.__version__, "scipy", scipy.__version__, platform.platform())' | tee "$OUT/versions.txt"

log "step 1 of 5: the training data"
python3 "$T/unpack_data.py" "$T/data/training_data.tar.xz" "$T/data/MANIFEST.sha256" "$OUT/data" || die "step 1 failed"

log "step 2 of 5: 18 neural AMG models and 18 neural abort models (train/train.sh)"
WORK=$OUT/data OUT=$OUT "$T/train.sh" || die "step 2 failed: see the messages above and $OUT/logs/"

log "step 3 of 5: six three-of-three and six two-of-three neural abort models, two fixed AMG settings"
python3 "$T/build_unanimous_abort.py" "$OUT/models/abort" || die "step 3 failed"
python3 "$T/build_majority_abort.py" "$OUT/models/abort" || die "step 3 failed"
python3 "$T/build_fixed_amg.py" "$OUT/models/amg" || die "step 3 failed"

log "step 4 of 5: twelve neural AMG models with a fallback (six with the tuned fallback, six with the default fallback)"
python3 "$T/train_reliability_selector.py" "$OUT/models/amg" "$OUT/training.json" || die "step 4 failed"

log "step 5 of 5: the new models against models/md5.txt"
if python3 "$T/check_models.py" "$OUT/models" "$R/models/md5.txt"; then
    log "done: every model in $OUT/models is identical to the one in models/"
    exit 0
fi
log "done: the models in $OUT/models are trained, but not all are identical to models/ (see above; library versions in $OUT/versions.txt)"
exit 2
