# Selector table of 9 Dec: single-model AMG arms + three-of-three neural abort model

Three further arms of the leave-one-deck-out benchmark, their model files, the scripts that rebuild those
files byte for byte, and the table that compares them.

## Set up a machine (once)

Needs cmake, make, MPI (OpenMPI or MPICH), Python 3 and git (`setup_bench_env.sh` lists the rest).

```bash
git clone -b lodo-7arms https://github.com/bika-git/cprepo.git
cd cprepo
bash setup_bench_env.sh                # builds build/opm-simulators/bin/flow at the pinned commits, checks out
                                       # decks/ (unpacks Sleipner's grid); incremental on a rerun
cd paper/lodo_20261204
DRY_RUN=1 ./run_revised_selector.sh    # checks flow, decks, models and the launch; prints the 11 planned runs
```

The launch is pinned (`PIN=1`): 32 ranks x 2 threads, spread evenly over the NUMA nodes
(`--map-by ppr:<ranks per node>:numa:PE=2 --bind-to core`). If the ranks do not divide over the machine's
NUMA nodes, or do not fit their cores, the scripts stop with a message: set `NPROCS`, `THREADS`, `MPI_ARGS`,
or `PIN=0` (unpinned). Iteration counts depend on the build (the BLAS, the compiler), not on the launch;
`build/BUILD_COMMITS.txt` names the BLAS that was linked. A pinned run needs the machine to itself.

## Run it

```bash
cd paper/lodo_20261204
./run_revised_selector.sh              # only the Revised selector + 3/3 column; the other columns as recorded
./run_lodo_selector.sh                 # every column: seven arms + the three arms below
python3 selector/table.py --recorded   # the recorded table, no runs
```

`DRY_RUN=1` in front of either script prints its plan only.

`run_revised_selector.sh` runs the arm `sel_3of3` alone: 11 runs (the `all5` models on the nine decks, the
hold-out models on SPE11A and SPE11B), no other arm and no default run, about 26 min at 32 ranks x 2
threads. It writes and prints `SELECTOR_TABLE.md` in its output folder (`runs_revised_selector_<host>`):
the table below with the Revised selector + 3/3 column from the new runs and the other four columns as
recorded, then the new runs beside the recorded ones (wall, Newton iterations, linear iterations,
give-ups). The change of the new column is against the recorded Flow default, so it compares only with the
recorded launch on cno-0008 with no other load; the iteration counts compare anywhere.

`run_lodo_selector.sh` is `run_lodo_seven.sh` with three more arms (same settings, launch and output folder,
see the header of `run_lodo_five.sh`). In a folder that already holds a seven-arm run it adds 36 runs, about
1 h 25 min at 32 ranks x 2 threads; `ARMS="tuned_3of3 guard_3of3 sel_3of3" ./run_lodo_selector.sh` runs
only these and Flow's default. It writes

- `TALLY.md`: the wall-time tally with three more columns (`live_tally.py`), and
- `SELECTOR_TABLE.md`: the table below with every column from the folder's own runs
  (`selector/table.py <output folder>` rewrites it at any time), with a check of the Newton iterations,
  linear iterations and give-ups against the recorded runs (`recorded_cno-0008_20261209.csv`).

| Arm (`run_lodo.sh`) | Table column | AMG model file in `neural_models/lodo/amg/` | Sets |
|---|---|---|---|
| `tuned_3of3` | Tuned + 3/3 | `tuned_damping13_target1200.model` | every set (one file) |
| `guard_3of3` | Grid-size guard + 3/3 | `guarded_seed0_<set>.model` | `all5`, `noSPE11A`, `noSPE11B` |
| `sel_3of3` | Revised selector + 3/3 | `learned_reliability_<set>.model` | `all5`, `noSPE11A`, `noSPE11B` |

Each arm has one AMG model file per set and no seeds, acts from the first step, and runs with the
three-of-three neural abort model of the same set, `abort/cnv_lodo_<set>_unanimous.model` (six sets),
threshold 0.95, from the first step. Sets as elsewhere in this campaign: `all5` = trained on Norne, SPE9,
SPE11A, SPE11B and Smeaheia, `no<DECK>` = the same without that deck. A rotation deck runs seen (`all5`)
and unseen (its `no<DECK>` set), a test-only deck with `all5`. The grid-size guard and the revised selector
have hold-out models for SPE11A and SPE11B only: on Norne, SPE9 and Smeaheia they have no unseen run.

The last column of the table, "Fastest pinned seed", is the quickest of the `pair`, `pair_sw` and
`pair_norule` runs of each seed, then the quickest seed, from the same folder.

## Recorded table (cno-0008, 9 Dec)

Pinned launch (`--map-by ppr:8:numa:PE=2 --bind-to core`, 32 ranks x 2 threads), opm-simulators dfe494fdd,
wall = setup + simulation. Single runs, except SPE11A and SPE11B: Flow's default and Tuned + 3/3 are means
of two. Fastest pinned seed: from `../records_cno-0008/pinned_20261208/`.

| Deck | Training | Flow default | Tuned + 3/3 | Grid-size guard + 3/3 | Revised selector + 3/3 | Fastest pinned seed |
|---|---|---:|---:|---:|---:|---:|
| SPE10MOD01 | Test-only | 13.49 s | 13.10 s (−2.89%) | 13.18 s (−2.30%) | **13.21 s (−2.08%)** | 11.88 s (−11.93%), seed 2 |
| SPE9 | Seen | 3.07 s | 3.10 s (+0.98%) | 2.70 s (−12.05%) | **2.71 s (−11.73%)** | 2.71 s (−11.73%), seed 1 |
| SPE9 | Unseen | 3.07 s | 3.10 s (+0.98%) | — | — | 2.95 s (−3.91%), seed 0 |
| Norne | Seen | 59.53 s | 62.01 s (+4.17%) | 56.09 s (−5.78%) | **55.90 s (−6.10%)** | 55.61 s (−6.58%), seed 1 |
| Norne | Unseen | 59.53 s | 61.46 s (+3.24%) | — | — | 58.36 s (−1.97%), seed 0 |
| Norne MSW | Test-only | 54.79 s | 53.61 s (−2.15%) | 44.43 s (−18.91%) | **44.50 s (−18.78%)** | 37.27 s (−31.98%), seed 1 |
| SPE11A | Seen | 171.00 s | 118.70 s (−30.59%) | 102.14 s (−40.27%) | **102.26 s (−40.20%)** | 101.15 s (−40.85%), seed 0 |
| SPE11A | Unseen | 171.00 s | 124.48 s (−27.20%) | 125.26 s (−26.75%) | **125.30 s (−26.73%)** | 121.12 s (−29.17%), seed 1 |
| SPE11B | Seen | 164.10 s | 152.67 s (−6.97%) | 141.71 s (−13.64%) | **141.99 s (−13.47%)** | 144.49 s (−11.95%), seed 0 |
| SPE11B | Unseen | 164.10 s | 149.63 s (−8.82%) | 147.13 s (−10.34%) | **147.60 s (−10.05%)** | 150.20 s (−8.47%), seed 2 |
| Smeaheia | Seen | 57.24 s | 69.48 s (+21.38%) | 59.85 s (+4.56%) | **59.85 s (+4.56%)** | 56.95 s (−0.51%), seed 1 |
| Smeaheia | Unseen | 57.24 s | 69.82 s (+21.98%) | — | — | 57.55 s (+0.54%), seed 2 |
| SPE10MOD02 | Test-only | 178.39 s | 139.49 s (−21.81%) | 138.08 s (−22.60%) | **176.91 s (−0.83%)** | 177.36 s (−0.58%), seed 0 |
| Sleipner | Test-only | 547.86 s | 772.93 s (+41.08%) | 764.54 s (+39.55%) | **566.67 s (+3.43%)** | 513.55 s (−6.26%), seed 0 |

`table.py --recorded` prints this table from `recorded_cno-0008_20261209.csv`, which holds wall, Newton
iterations, linear iterations and give-ups of the 45 runs of the first four columns and of the 14 runs of
the last. A rerun gives the same iteration counts; walls swing by a few per cent. With
`run_lodo_selector.sh` the changes are against the mean of the folder's own default runs, so the
percentages move a little.

## What the models are

**Tuned setting** (`tuned_damping13_target1200`). The tuned AMG setting as a model file: one layer whose
output does not depend on its input and always scores AMG setting 3 of the nine (prolongation damping 1.3,
coarsen target 1200) highest.

**Grid-size guard** (`guarded_seed0_<set>`). The Seed 0 neural AMG model of the set
(`amg/5in_lodo_<set>_p1`, inputs 25 1 21 24 4), weights unchanged, with one more input, slot 27 (log10 of
the number of owned cells). Within 1 % of the grid size of a training deck it returns the Seed 0 model's
scores; more than 2 % away from all of them it picks the tuned setting.

**Neural AMG model with a learned fallback** ("revised selector", "learned reliability selector",
`learned_reliability_<set>`). The Seed 0 neural AMG model of the set, weights unchanged, and three more
inputs that say whether the linear system looks like one of the training decks: slot 5 (nonzeros per matrix
row), slot 11 (block size) and slot 14 (number of phases).

- Familiar system: the file returns the Seed 0 model's scores, so Flow picks the AMG setting as with the
  Seed 0 model.
- Unfamiliar system: it picks between the tuned setting and Flow's default setting, from the gain of tuned
  over default measured on the training decks.

On the recorded states (`training.json`) every training deck takes the Seed 0 branch; the left-out deck
takes the tuned setting on all its states (`noSPE11A` on SPE11A, `noSPE11B` on SPE11B).

**Three-of-three neural abort model** (`cnv_lodo_<set>_unanimous`). One Flow model file that returns the
lowest output of the three seed models `abort/cnv_lodo_<set>_s0..2`. At threshold 0.95 Flow gives up a
Newton attempt only when all three seed models are above 0.95. Nothing is trained; the seeds' weights are
copied.

## Files here

| File | Content |
|---|---|
| `table.py` | the selector table: from a benchmark output folder, from the recorded runs (`--recorded`), or the Revised selector + 3/3 column from a folder and the rest as recorded (`--keep-recorded`) |
| `recorded_cno-0008_20261209.csv` | wall, Newton iterations, linear iterations and give-ups of the recorded runs (`runs` = 2: wall = unrounded mean of two runs, which have the same iteration counts) |
| `train_reliability_selector.py` | fits the familiarity measure and the fallback and writes the three `learned_reliability` files |
| `states/<deck>/<first>-<end>.csv` | training input: solver state before each linear solve of a window of report steps (Flow's sweep log, `OPM_CPR_SWEEP_LOG`), 13 windows on the five rotation decks |
| `training_windows.csv` | training input: wall time of each window with the Seed 0 neural AMG model, the tuned setting and Flow's default setting (`stock`), per set |
| `training.json` | fitted values of the three sets and, per deck, the number of recorded states on each branch |
| `build_guard_and_tuned.py` | writes the tuned-setting file and the three grid-size guard files (grid sizes from `states/`) |
| `build_unanimous_abort.py` | writes the six three-of-three abort model files from the seed models |
| `md5.txt` | checksums of all these model files |

The window timings are sums of Flow's report-step times ("Time step took") in runs of the window alone
(`--end-step=<end>`, no ECL output; a window that does not begin at step 0 starts from a saved state,
`--save-step` / `--load-step`), the three AMG arms each with the three-of-three abort model of the set, at
32 ranks x 2 threads pinned, on cno-0008 on 9 Dec with opm-simulators dfe494fdd. The trainer uses the
`stock` and `tuned` columns only.

## Rebuild the model files and check them

Needs numpy and scipy and, for the AMG models, the training programs of opm-simulators
(`opm-simulators/doc/neural_cpr`, there after `setup_bench_env.sh`; `NC=` names another folder).

```bash
cd paper/lodo_20261204/selector
python3 train_reliability_selector.py /path/to/out      # a few seconds
python3 build_guard_and_tuned.py /path/to/out
python3 build_unanimous_abort.py /path/to/out
(cd /path/to/out && md5sum -c --quiet $OLDPWD/md5.txt) && echo identical
```

All three give the committed files byte for byte on cno-0008 (Python 3.12.3, numpy 1.26.4, scipy 1.11.4;
checked with one BLAS thread and with the default). Only the familiarity measure of the revised selector is
fitted (scipy's L-BFGS-B), so other library versions can differ in its last digits.

## Flow settings of a single run

`../run_lodo.sh <deck> sel_3of3 0 <set>` (or `tuned_3of3`, `guard_3of3`) runs one; by hand:

```bash
export OPM_NEURAL_CPR_WEIGHTS=$R/neural_models/lodo/amg/learned_reliability_<set>.model
export OPM_NEURAL_CPR_ACTIONS=amg
export OPM_NEURAL_CPR_MIN_GAIN=0.05
export OPM_CPR_ABORT_MODEL=$R/neural_models/lodo/abort/cnv_lodo_<set>_unanimous.model
export OPM_CPR_ABORT_THRESHOLD=0.95
```

with `R` the checkout, the same `<set>` for both, and the pinned launch of this campaign (`../README.md`).
The abort model alone: `OPM_NEURAL_CPR_DISABLE=1` in place of the first three lines.
