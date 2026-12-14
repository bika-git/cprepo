# Neural CPR models for OPM Flow: the table, the models, the training

Two small neural models steer parts of OPM Flow's solver while a simulation runs:

- the **neural AMG model** picks, at each rebuild of the CPR preconditioner, the prolongation damping and
  the coarsening target of the pressure AMG;
- the **neural abort model** gives up early on a time-step attempt that is likely to be cut anyway.

This branch holds what is needed to

1. run the table that compares Flow's default with five ways of using the models, on eight decks
   (`bench_neural_cpr_table.sh`), and the two tables of SPE11A and SPE11B with every model variant and
   fixed AMG setting (`bench_spe11_tables.sh`);
2. try the models on a deck of your own (`tools/compare_neural_cpr.sh`, `tools/run_neural_cpr.sh`);
3. retrain every model from the recorded Flow runs (`tools/train_neural_cpr.sh`).

`docs/models.md` explains how the two models work (when they are asked, what they see, what they were
trained on); `docs/results_analysis.md` what the table shows and why (where the models gain, where they
lose, seen against unseen decks).

Nothing else is needed from other branches of this repository. Convergence tests, tolerances and
time-step control are Flow's own in every run: the models only choose AMG settings and end time-step
attempts early (Flow then cuts the time step, as after any failed attempt).

## Quick start

```bash
git clone -b neural-cpr-paper-v1 https://github.com/bika-git/cprepo.git
cd cprepo
./setup_bench_env.sh                     # once: builds Flow with the neural CPR code, fetches the decks
DRY_RUN=1 ./bench_neural_cpr_table.sh    # checks Flow, decks, models and the launch; prints the plan
DEFAULT_RUNS=1 SEEDS=0 nohup ./bench_neural_cpr_table.sh > table.out 2>&1 &    # quick table, about 2 1/2 h
```

The quick table runs everything once: one Flow default run per deck, seed 0 of the AMG and abort models,
73 runs, about 2 1/2 h at 32 ranks x 2 threads (Sleipner, about 1 h, runs last). Run to run, the wall time
of the same run varies by 1-5 %, so with one run per arm smaller differences cannot be told from noise.
The full table of the paper, three default runs per deck and three seeds (141 runs, about 5 h, Sleipner
about 2 h, about 75 GB of Flow output):

```bash
nohup ./bench_neural_cpr_table.sh > table.out 2>&1 &
```

Both write `tmp/neural_cpr_table_<host>/TABLE.md`, rewritten when a run starts and when it ends, and printed
at the end. The full table can follow the quick one in the same folder: the runs that are done are not
repeated. A file `STOP` in the output folder ends the queue before the next run.

A one-minute check before the long run, on the smallest deck:

```bash
DECK_LIST=spe9 SEEDS=0 DEFAULT_RUNS=1 OUT=tmp/check ./bench_neural_cpr_table.sh
```

At 32 ranks, with Flow built by `setup_bench_env.sh` on a machine whose BLAS is OpenBLAS, its eleven runs
take these iterations (the "Every run" part of `tmp/check/TABLE.md`):

| Run | Newton | Linear |
|---|---:|---:|
| `spe9_default`, `spe9_abort_all5_s0`, `spe9_abort_noSPE9_s0`, `spe9_amg_noSPE9_s0`, `spe9_pure_neural_noSPE9`, `spe9_neural_choice_noSPE9`, `spe9_neural_choice_default_fallback_noSPE9` | 234 | 432 |
| `spe9_amg_all5_s0`, `spe9_pure_neural_all5`, `spe9_neural_choice_all5`, `spe9_neural_choice_default_fallback_all5` | 234 | 418 |

`setup_bench_env.sh` needs git, cmake, make, MPI (Open MPI or MPICH), Python 3 and the libraries an OPM
build needs, Zoltan among them (Ubuntu: `libtrilinos-zoltan-dev`; macOS: `brew install trilinos`). It pins
every module to an exact commit and writes what it built to `build/BUILD_COMMITS.txt`. The run scripts
need bash and python3 (3.8 or later, standard library only).

## What the table compares

Per deck: Flow's default (the neural code switched off; three runs) and five arms.

| Column | What runs | Runs |
|---|---|---|
| Flow's default | Flow as it is | 3 |
| AMG alone | neural AMG model alone | 3 seeds |
| abort alone | neural abort model alone | 3 seeds |
| Pure neural | the Seed 0 neural AMG model + the three-of-three neural abort model (gives up only when all three abort seed models agree) | 1 |
| Neural, tuned fallback | neural AMG model with a tuned fallback (the Seed 0 model where the linear system looks like a training deck, else a fixed tuned setting or Flow's default) + the three-of-three neural abort model | 1 |
| Neural, default fallback | the same, except that where the linear system does not look like a training deck it always takes Flow's default setting, never the fixed tuned setting (damping 1.3, coarsening target 1200) + the three-of-three neural abort model; elsewhere it repeats Neural, tuned fallback | 1 |

A cell is the change of the wall time, with the change of the Newton iterations in brackets, against
Flow's default on the same machine with the same launch, in per cent. Wall time = Flow's setup time +
simulation time.

The models were trained on five decks, and once more with each of the five left out:

| Deck | In the table as | Models used |
|---|---|---|
| Norne, SPE9, SPE11A, SPE11B, Smeaheia | Training decks: a **seen** and an **unseen** row | seen: `all5`, trained on all five. unseen: the set trained without the deck (`noNORNE`, ...). |
| SPE10 MOD01-01, Norne MSW, Sleipner | Test decks: one **unseen** row | `all5`; the deck is in no training set |

Every model set has its two fallback models, so both fallback columns have a cell in every row. In
all: 24 default runs, 39 AMG, 39 abort, 13 pure neural, 13 with the tuned fallback, 13 with the default
fallback.
`models/README.md` lists the model files; the top of `bench/run_one.sh` lists Flow's settings for each arm.

## The SPE11A and SPE11B tables

```bash
DRY_RUN=1 ./bench_spe11_tables.sh                       # checks everything, prints the plan
nohup ./bench_spe11_tables.sh > spe11.out 2>&1 &        # 98 runs, about 4 1/2 h at 32 ranks x 2 threads
```

One table per deck, seen (`all5`) and unseen (`noSPE11A`, `noSPE11B`) side by side, each cell the wall time
with its change against Flow's default and the Newton and linear iterations, failed attempts and give-ups:

| Section | Rows |
|---|---|
| Flow default | three runs |
| Neural with fallback | Neural, tuned fallback; Neural, default fallback |
| Pure neural | the Seed 0 neural AMG model + the three-of-three neural abort model |
| Abort alone | three-of-three; two-of-three; each seed; each seed and the three-of-three model waiting for the first linear-solver failure |
| AMG alone | each seed from the first time step; each seed waiting for the first linear-solver failure |
| Fixed AMG + abort | damping 1.3 / target 1200 and 1.6 / 600 at every rebuild + the three-of-three neural abort model |
| Fixed AMG, no model | 1.3 / 1200 through a model file; plain Flow with one AMG setting for the whole run (five settings per deck) |

The output folder `tmp/spe11_tables_<host>` holds `TABLE_SPE11A.md` and `TABLE_SPE11B.md` (the best values
in red; also as `.html`, and as `_chat.md` with a red dot instead of colour), `table_spe11a.csv`,
`table_spe11b.csv` and `TABLE.md` (both tables and every run). `DECK_LIST=spe11a` runs one deck;
`DEFAULT_RUNS=1 SEEDS=0` is the quick version (62 runs, about 2 3/4 h). Launch and settings as for
`bench_neural_cpr_table.sh`.

## A deck of your own

Any deck of your own is in no training set: the models (`all5`) are used on it as on an unseen deck.

```bash
./tools/compare_neural_cpr.sh --deck /path/to/CASE.DATA          # Flow's default and the five arms: 6 runs
./tools/compare_neural_cpr.sh --deck /path/to/CASE.DATA --seeds "0 1 2" --default-runs 3    # as the table
./tools/run_neural_cpr.sh --deck /path/to/CASE.DATA              # one run: Neural, tuned fallback
./tools/run_neural_cpr.sh --deck /path/to/CASE.DATA --arm pure_neural
```

`tools/compare_neural_cpr.sh` prints the deck's table row and every run with its wall time, iterations, failed
attempts, give-ups and AMG picks. `--help` lists the options of both (`--np`, `--threads`, `--mpi-args`,
`--out`, Flow options after `--`). Compare wall times only between runs on an otherwise idle machine.

## Retrain the models

```bash
./tools/train_neural_cpr.sh        # about 3 minutes on six cores; needs python3 with numpy and scipy, no Flow
```

It unpacks the recorded Flow output of the training runs (`train/data/`, 14 MB), checks every file against
its checksum, trains the 18 neural AMG models and the 18 neural abort models, builds the six three-of-three
and the six two-of-three abort models, the two fixed AMG settings of the SPE11 tables and the twelve AMG models
with a fallback (six for each fallback column), and compares all 62 with `models/`.
With numpy 1.26.4 and scipy 1.11.4 (`train/requirements.txt`) they come out byte for byte. With another
numpy or BLAS library the abort models still do, but the AMG models can come out with other weights; the
script names the files that differ and by how much. The new models are in `tmp/train_neural_cpr/models`;
`MODELS=tmp/train_neural_cpr/models ./bench_neural_cpr_table.sh` runs the table with them.

`train/README.md` says which Flow runs the data comes from and what each training step does. Recording
new training data (new Flow sweeps) is not part of this branch.

## Launch, and other machines

The runs of the paper use 32 MPI ranks x 2 threads, pinned: every rank on cores of its own, the same number
of ranks on every NUMA node (Open MPI `--map-by ppr:<n>:numa:PE=2 --bind-to core`). That is the default
where it fits. On another machine the scripts pick a launch that fits and say so before the first run:
32 ranks unpinned, fewer ranks, or one serial process if there is no mpirun. `NPROCS`, `THREADS`, `PIN` and
`MPI_ARGS` (or `--np`, `--threads`, `--mpi-args`) override the choice; `bench/launch.sh` has the rules.

- Every arm is compared with Flow's default of the same folder, so a table holds on any machine.
- Iteration counts depend on the number of ranks (the grid is split differently) and on the BLAS that Flow
  links (`build/BUILD_COMMITS.txt` names it), not on pinning. They match the runs of the paper at 32 ranks
  with OpenBLAS.
- The models were trained on runs at 32 ranks. At another rank count they see other input values and can
  decide differently: on SPE9 at 4 ranks, the arm with the tuned fallback takes its fallback (Flow's
  default setting), where at 32 ranks it uses the Seed 0 model.
- Wall times belong to the machine and the launch. An output folder holds one launch only.
- A pinned run needs the machine to itself. By default a run waits until no other Flow process runs on the
  machine (`WAIT_QUIET=0` switches that off), and a run that had company is flagged in `TABLE.md` and left
  out of the means.
- Linux and macOS. On macOS the launch is unpinned (Open MPI cannot bind there).

## The files

```
setup_bench_env.sh          builds Flow with the neural CPR code, fetches the decks
bench_neural_cpr_table.sh   the table: 141 Flow runs on eight decks
bench_spe11_tables.sh       the SPE11A and SPE11B tables: 98 Flow runs
tools/
  compare_neural_cpr.sh     Flow's default against the models on a deck of your own
  run_neural_cpr.sh         one Flow run with the models on a deck of your own
  train_neural_cpr.sh       retrains every model and compares it with models/
bench/
  decks.txt                 the decks of the table
  run_all.sh                the queue: plans the runs and runs them one after the other
  run_one.sh                one Flow run: the arms, their model files, Flow's settings
  launch.sh                 how Flow is launched (ranks, threads, pinning), fitted to the machine
  own_deck.sh               what the two own-deck scripts share
  table.py                  writes TABLE.md from the runs
  spe11_tables.py           writes the SPE11A and SPE11B tables from the runs of bench_spe11_tables.sh
  linear_solver/            the linear-solver files of the plain-Flow rows (one AMG setting each)
  evict_cache.py            drops the page cache of earlier output before a run (Linux)
docs/
  models.md                 how the two models work
  results_analysis.md       what the table shows, and why
models/
  README.md  md5.txt        what the models are; their checksums
  amg/                      30 neural AMG models and 2 fixed AMG settings as model files
  abort/                    30 neural abort models
train/
  README.md                 the training data and the recipes
  data/                     training_data.tar.xz (recorded Flow output), MANIFEST.sha256
  requirements.txt          the numpy and scipy versions that give the models of models/ byte for byte
  train.sh                  trains the neural AMG and abort models
  build_unanimous_abort.py  builds the three-of-three abort models
  build_majority_abort.py   builds the two-of-three abort models
  build_fixed_amg.py        builds the fixed AMG settings as model files
  train_reliability_selector.py   trains the AMG models with a fallback
  states/  training_windows.csv   its inputs
  training.json             its fitted values for the models in models/
  unpack_data.py  check_models.py
  programs/                 the training programs, from opm-simulators
```

Flow itself is built from `github.com/bika-git/opm-simulators`, branch `neural-cpr-paper-v1` (named like
this branch), at the commit `setup_bench_env.sh` pins (OPM 2026.10 release plus the neural CPR code); the
decks come from `github.com/bika-git/decks`.

## What is on other branches

Branch `lodo-7arms` of this repository has the rest of the work behind the table: the run records and
tallies of the machine of the paper, the other arms that were tried (the AMG model with an after-failure
rule, AMG + abort pairs per seed, abort models that wait for the first failure, a linear-solve abort model,
fixed and guarded AMG settings), their models and benchmark scripts, and the older model generations.
