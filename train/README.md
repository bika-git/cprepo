# Retraining the models

Everything needed to train the 62 models of `models/` again is in this folder: the recorded Flow runs they
were trained on, the training programs and the scripts that call them. No Flow build and no Flow run is
needed, only bash and Python 3 (3.8 or later) with numpy and scipy (which versions: "Same models on
another machine?" below).

```bash
./tools/train_neural_cpr.sh                      # from the repository root; about 3 minutes on six cores
OUT=/path/to/folder ./tools/train_neural_cpr.sh  # another output folder (default tmp/train_neural_cpr)
```

The script ends with a comparison of the new models with `models/md5.txt`:

- exit code 0: all 124 files (62 models and their `.meta` files) are byte for byte those of `models/`;
- exit code 2: the models are trained, but some files differ; the script names them and the largest
  difference between the numbers in them;
- exit code 1: a step failed.

Run the table with the new models: `MODELS=/path/to/folder/models ./bench_neural_cpr_table.sh`.

What this folder does not do is record the Flow runs again. That takes the sweep driver of opm-simulators
(`doc/neural_cpr/driver.py`) and several hours of Flow runs per deck; see "Recording new data" below.

## The five steps

| Step | Program | Makes | From |
|---|---|---|---|
| 1 | `unpack_data.py` | `OUT/data/`: the recorded runs, each file checked against `data/MANIFEST.sha256` | `data/training_data.tar.xz` |
| 2 | `train.sh` | 18 neural AMG models `amg/5in_lodo_<set>_p{1,2,3}` and 18 neural abort models `abort/cnv_lodo_<set>_s{0,1,2}` | the recorded runs |
| 3 | `build_unanimous_abort.py`, `build_majority_abort.py`, `build_fixed_amg.py` | 6 three-of-three neural abort models `abort/cnv_lodo_<set>_unanimous`, 6 two-of-three `abort/cnv_lodo_<set>_majority`, 2 fixed AMG settings `amg/fixed_<setting>` | the abort models of step 2; nothing is trained |
| 4 | `train_reliability_selector.py` | 6 neural AMG models with a learned fallback `amg/learned_reliability_<set>` and 6 with the fallback to Flow default only `amg/learned_reliability_default_fallback_<set>` | the Seed 0 AMG models of step 2, `states/`, `training_windows.csv` |
| 5 | `check_models.py` | the comparison with `models/md5.txt` | |

Steps 2 and 4 run the programs in `programs/`, which are copies from opm-simulators (`programs/README.md`).
In `OUT`: `models/`, `logs/` (one training log per model), `lists/` (the files each model set was trained
on), `training.json` (the fitted values of step 4), `versions.txt`, `data/`.

## Model sets

Five training decks: Norne, SPE9, SPE11A, SPE11B, Smeaheia. `all5` is trained on all five; `noNORNE`,
`noSPE9`, `noSPE11A`, `noSPE11B` and `noSMEAHEIA` on four, the named deck left out. No run of any other deck
is used in training: SPE10 MOD01-01, Norne MSW and Sleipner are unseen by every model, and so is a deck of
your own.

| Set | Sweep CSVs (AMG model) | DBG files (abort model) |
|---|---:|---:|
| `all5` | 129 | 177 |
| `noNORNE`, `noSPE9` | 102 | 126 |
| `noSPE11A`, `noSPE11B` | 102 | 150 |
| `noSMEAHEIA` | 108 | 156 |

## The recorded runs (`data/`)

`data/training_data.tar.xz` (14 MB) holds 362 files, 570 MB unpacked; `data/MANIFEST.sha256` lists the
sha256 of each. The folders inside (`5release/`, `4masterremove/`, `2remove/`) are the workspace folders of
the machine that recorded the runs. They are kept so that the training reads the files where it read them
when the models were made, and the files are kept byte for byte, so the Flow logs still name the folders
of that machine.

Every run was made with Flow at 32 MPI ranks x 2 threads, and no neural model acted in any of them (in a
sweep run the AMG setting is fixed for the whole run).

| Part | In the archive | Recorded | Read by |
|---|---|---|---|
| AMG sweeps of Norne and SPE9 | `5release/cprepo/tmp/sweeps_rel_spe9_norne_drogon_20261201/sweep_amg_<deck>_rel_{a,b,c}/` | 1 Dec 2026, Flow 2026.10 with the neural code | AMG and abort models |
| AMG sweeps of SPE11A and SPE11B | `5release/cprepo/tmp/sweeps_spe11_rel_20261130/sweep_amg_<deck>_rel_{a,b,c}/` | 30 Nov 2026, same Flow | AMG and abort models |
| AMG sweep of Smeaheia | `5release/cprepo/tmp/lodo_20261204/sweep_amg_gassnova_simulation_model_ff_smeaheia_21_rel_{a,b,c}/` | 4 Dec 2026, same Flow | AMG and abort models |
| Label runs of Norne and SPE9 | `2remove/cprepo/tmp/sweep_default_20261112/<DECK>/label_<00-23>/` | 12 Nov 2026, Flow 2026.10-pre with the neural code | abort model |
| Sweep CSVs of the label runs, with Flow's convergence values added | `4masterremove/cprepo/tmp/abort_cnv_20261127/csv_conv/sweep_default_20261112/` | columns added afterwards | abort model |
| Two list files of an earlier training | `5release/cprepo/tmp/retrain_rel2_20261201/` | 1 Dec 2026 | `train.sh` |

**AMG sweep.** One deck, run once with each of the nine settings of the pressure AMG: prolongation damping
1.0, 1.3 or 1.6 and coarsening target 1200, 600 or 300 (Flow's default is 1.0 and 1200). Three passes, `a`,
`b` and `c`, so 27 runs per deck. Each run leaves two files:

- `<DECK>_pd<damping>_ct<target>.csv`: one line per linear solve, with the solver's state before the solve
  and the time the solve took (Flow's sweep log, `OPM_CPR_SWEEP_LOG`);
- `<DECK>/pd<damping>_ct<target>/<DECK>.DBG`: Flow's debug log of the run, which says which time-step
  attempts were cut.

On Smeaheia the runs with damping 1.6 and coarsening target 1200 or 600 crash in all three passes (a Flow
exception in the well code at report step 51). The sweep driver named their CSVs `*.failed-exit1.csv`, and
`train.sh` leaves these two settings out: Smeaheia gives 7 settings x 3 passes.

**Label runs.** 24 runs each of Norne and SPE9 from an earlier sweep, each with a linear-solver file of its
own. Only the neural abort model uses them, as more examples of time-step attempts on these two decks. Their
sweep CSVs were recorded before Flow logged its convergence values (CNV); the copies under `csv_conv/` have
those columns added.

**Only what the training reads.** The archive holds the files that the training opens, the two list files
and the names of the crashed Smeaheia runs, and nothing else; which files those are was found by logging
every file the training programs open during a full training. The two folders that the abort trainer
searches for CSVs (`--csv-dir` in `train.sh`) held 142 more files on the machine of the paper: CSVs of
older sweeps, among them of decks that are in no training set. No training list names their runs, the
trainer never opens them, and they are left out here (one of the two folders is absent altogether). They
are in the archive on the branch `lodo-7arms`.

## The recipes

**Neural AMG model** (`programs/train_cpr_amg_policy.py`). Learns, from the sweep CSVs, what a stretch of
the run costs under each of the nine AMG settings, relative to Flow's default setting in the same stretch;
the cost counts the extra Newton iterations a setting causes (`--relative --newton-cost`). Five inputs
(`--features 25,1,21,24,4`): the time-step length, its change from the step before, Flow's CNV convergence
value, how fast the CNV falls, and the Newton iteration number. Inputs are standardised (`--standardise`).
One model file holds the networks of three training seeds and returns the mean of their outputs:
`p1` = seeds 42, 100, 200; `p2` = 300, 400, 500; `p3` = 600, 700, 800. The table calls `p1`, `p2`, `p3`
seeds 0, 1, 2.

**Neural abort model** (`programs/train_abort_policy.py`). Learns, from the DBG files and the sweep CSVs,
whether a time-step attempt ends cut, at each Newton iteration of the attempt. 14 inputs (the list is in
each `.meta` file), the residual inputs taken from Flow's CNV (`--residual cnv`); one hidden layer of 16
units, 60 epochs; seeds 0, 1, 2. The trainer also prints how the model would have done on a few test runs
(`OUT/lists/test_<set>.txt`); the test runs change nothing in the model.

**Three-of-three neural abort model** (`build_unanimous_abort.py`). The three abort seed models of a set in
one file that returns the lowest of their outputs. Nothing is trained.

**Two-of-three neural abort model** (`build_majority_abort.py`; the SPE11 tables). The same, returning the
median of the three outputs: Flow gives up when at least two seed models agree. Nothing is trained.

**Fixed AMG setting as a model file** (`build_fixed_amg.py`; the SPE11 tables). A model file whose answer
is one setting, damping 1.3 / target 1200 or 1.6 / 600, whatever the solver's state. Nothing is trained.

**Neural AMG model with a learned fallback** (`train_reliability_selector.py`; "Neural choice" in the
table). The Seed 0 neural AMG model of the set, weights unchanged, plus three inputs that say whether the
linear system looks like one of the training decks: nonzeros per matrix row, block size and number of
phases. Two things are fitted: how far a system is from each training deck, and, for a system that is far
from all of them, whether a fixed setting (damping 1.3, target 1200) or Flow's default is the better
fallback. Its inputs:

- `states/<deck>/<first>-<end>.csv`: the solver's state before each linear solve of a window of report
  steps, 13 windows on the five training decks;
- `training_windows.csv`: the wall time of each window with the Seed 0 model, with the fixed setting
  (`tuned`) and with Flow's default (`stock`), per model set. Recorded on 9 Dec 2026 with Flow built from
  the opm-simulators commit that `setup_bench_env.sh` pins, at 32 ranks x 2 threads, pinned. The trainer
  uses the `tuned` and `stock` columns.

**Neural AMG model with the fallback to Flow default only** (also `train_reliability_selector.py`; "Neural
choice (Fallback to Flow default only)" in the table). The model above with the fixed setting taken out of
its last layer: a familiar system gets the Seed 0 answer, an unfamiliar one always Flow's default setting.
Nothing more is fitted. The trainer checks both on the recorded states: on every state the model above
calls familiar, the two give the same setting, and on every other state the new one gives Flow's default.

For the hold-out sets nothing of the left-out deck enters the fit; its recorded states are read
afterwards, only to report which branch they take. `training_windows.csv` holds window times for
`all5`, `noSPE11A` and `noSPE11B`; `noSPE9`, `noNORNE` and `noSMEAHEIA` take the `all5` windows without
the left-out deck (the fit uses only the times of the tuned and the default setting, and these do not
depend on a model). `training.json` holds the fitted values of the models
in `models/`; a retrain writes its own to `OUT/training.json`.

## Same models on another machine?

The training uses one BLAS thread, and a rerun with the same installation gives the same files. Whether
another installation gives the same files depends on numpy and on the BLAS library behind it. Tried, all on
one x86-64 Linux machine:

| Installation | Result |
|---|---|
| Python 3.12.3, numpy 1.26.4, scipy 1.11.4 from Ubuntu 24.04 (OpenBLAS 0.3.26) | all 124 files byte for byte as in `models/` |
| the same numpy and scipy from PyPI, in a virtual environment (`requirements.txt`; numpy's own OpenBLAS) | all 124 files byte for byte |
| Python 3.10.9, numpy 1.23.5 with Intel MKL, scipy 1.10.0 (Anaconda) | the 30 abort models and the 2 fixed AMG settings byte for byte; 17 of the 18 neural AMG models, and the 12 models with a learned fallback built on them, come out with other weights |

So, to get the models of `models/`:

```bash
python3 -m venv venv                             # Python 3.9 to 3.12
venv/bin/pip install -r train/requirements.txt   # numpy 1.26.4, scipy 1.11.4
PATH=$PWD/venv/bin:$PATH ./tools/train_neural_cpr.sh
```

With another numpy or BLAS the neural AMG models are trained by the same recipe on the same data, but can
end at other weights (the differences are far larger than last digits; presumably rounding differences
between the libraries grow during the training). Step 5 names such files and the largest difference between
the numbers in them. The one Flow check made with such a set, SPE9 at 32 ranks, took the same iterations in
every run as with the models of `models/`; the other decks were not run with it. Not tried: another
processor type and macOS.

## Recording new data

To add a deck to the training, or to record the sweeps again, Flow has to run the deck with each of the
nine AMG settings. The sweep driver and its description are in `opm-simulators/doc/neural_cpr/`
(`./setup_bench_env.sh` checks opm-simulators out into the repository folder). The scripts and notes of
the runs behind this archive are on the branch `lodo-7arms` of this repository, under
`paper/lodo_20261204/`.
