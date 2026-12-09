# Neural AMG model with a learned fallback + three-of-three neural abort model (9 Dec)

Two further leave-one-deck-out models, used as a pair, and what is needed to rebuild them byte for byte.

| Model | Files in `neural_models/lodo/` | Sets |
|---|---|---|
| neural AMG model with a learned fallback ("learned reliability selector") | `amg/learned_reliability_<set>.model` + `.meta` | `all5`, `noSPE11A`, `noSPE11B` |
| three-of-three ("unanimous") neural abort model | `abort/cnv_lodo_<set>_unanimous.model` + `.meta` | `all5`, `noNORNE`, `noSPE9`, `noSPE11A`, `noSPE11B`, `noSMEAHEIA` |

Sets as elsewhere in this campaign: `all5` = trained on Norne, SPE9, SPE11A, SPE11B and Smeaheia, `no<DECK>` =
the same without that deck. A deck is unseen only with its own `no<DECK>` set, for both models of the pair.

## What the models are

**Neural AMG model with a learned fallback.** One Flow model file that holds the Seed 0 neural AMG model of
the same set (`amg/5in_lodo_<set>_p1`, inputs 25 1 21 24 4), weights unchanged, and three more inputs that
say whether the linear system looks like one of the training decks: slot 5 (nonzeros per matrix row),
slot 11 (block size) and slot 14 (number of phases).

- Familiar system: the file returns the Seed 0 model's scores, so Flow picks the AMG setting as with the
  Seed 0 model.
- Unfamiliar system: it picks between the tuned setting (prolongation damping 1.3, coarsen target 1200) and
  Flow's default setting, from the gain of tuned over default measured on the training decks.

On the recorded states (`training.json`) every training deck takes the Seed 0 branch; the left-out deck
takes the tuned setting on all its states (`noSPE11A` on SPE11A, `noSPE11B` on SPE11B).

**Three-of-three neural abort model.** One Flow model file that returns the lowest output of the three
seed models `abort/cnv_lodo_<set>_s0..2`. At threshold 0.95 Flow gives up a Newton attempt only when all
three seed models are above 0.95. Nothing is trained; the seeds' weights are copied.

## Files here

| File | Content |
|---|---|
| `train_reliability_selector.py` | fits the familiarity measure and the fallback and writes the three AMG model files |
| `states/<deck>/<first>-<end>.csv` | training input: solver state before each linear solve of a window of report steps (Flow's sweep log, `OPM_CPR_SWEEP_LOG`), 13 windows on the five rotation decks |
| `training_windows.csv` | training input: wall time of each window with the Seed 0 neural AMG model, the tuned setting and Flow's default setting (`stock`), per set |
| `training.json` | fitted values of the three sets and, per deck, the number of recorded states on each branch |
| `build_unanimous_abort.py` | writes the six three-of-three abort model files from the seed models |
| `md5.txt` | checksums of the model files of both kinds |

The window timings are sums of Flow's report-step times ("Time step took") in runs of the window alone
(`--end-step=<end>`, no ECL output; a window that does not begin at step 0 starts from a saved state,
`--save-step` / `--load-step`), the three AMG arms each with the three-of-three abort model of the set, at
32 ranks x 2 threads pinned, on cno-0008 on 9 Dec with opm-simulators dfe494fdd. The trainer uses the
`stock` and `tuned` columns only.

## Rebuild and check

Needs numpy and scipy and, for the AMG model, the training programs of opm-simulators
(`opm-simulators/doc/neural_cpr`, there after `setup_bench_env.sh`; `NC=` names another folder).

```bash
cd paper/lodo_20261204/selector
python3 train_reliability_selector.py /path/to/out      # a few seconds
python3 build_unanimous_abort.py /path/to/out
(cd /path/to/out && md5sum -c --quiet $OLDPWD/md5.txt) && echo identical
```

Both give the committed files byte for byte on cno-0008 (Python 3.12.3, numpy 1.26.4, scipy 1.11.4;
checked with one BLAS thread and with the default). The abort models involve no fitting. The AMG model's
familiarity measure is fitted with scipy's L-BFGS-B, so other library versions can differ in the last
digits.

## Flow settings of the pair

```bash
export OPM_NEURAL_CPR_WEIGHTS=$R/neural_models/lodo/amg/learned_reliability_<set>.model
export OPM_NEURAL_CPR_ACTIONS=amg
export OPM_NEURAL_CPR_MIN_GAIN=0.05
export OPM_CPR_ABORT_MODEL=$R/neural_models/lodo/abort/cnv_lodo_<set>_unanimous.model
export OPM_CPR_ABORT_THRESHOLD=0.95
```

with `R` the checkout, the same `<set>` for both, and the pinned launch of this campaign (`../README.md`).
The abort model alone: `OPM_NEURAL_CPR_DISABLE=1` in place of the first three lines.
