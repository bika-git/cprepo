# Leave-one-deck-out campaign, 2026-12-04

Neural AMG model (five inputs) + neural abort model, trained with one deck left out and run on that deck.

## Design

| Role | Decks |
|---|---|
| Rotation: trained on, and held out once each (5 folds) | Norne, SPE9, SPE11A, SPE11B, Smeaheia |
| Test-only: in no training set | Norne MSW, SPE10 MOD01-01, SPE10 MOD02-01, Sleipner |
| Not used | Drogon |

- Model sets (`train.sh`): `all5` = trained on the five rotation decks; `noX` = trained on four, deck X
  held out. Same recipes and seeds as the main models (`models/README.md`): three AMG packs p1-p3, three
  abort seeds s0-s2, pair i = AMG p(i+1) + abort s(i).
- Training data: the release AMG sweeps (9 settings x 3 passes) of Norne, SPE9 (1 Dec), SPE11A, SPE11B
  (30 Nov), and a new release sweep of Smeaheia made here (`driver.py`, binary `flow_rel_20261130`,
  replacing the old 6-setting sweep; its runs with damping 1.6 and coarsening target 1200 or 600
  crash in all three passes, see below, so Smeaheia gives 7 settings x 3). The abort model also gets the 24 Flow-default label runs each of
  Norne and SPE9, as the main models do.
- Flow runs (`run_lodo.sh`, `jobs.txt`; binary `flow_rel_20261203`, 32 ranks x 2 threads, the paper
  campaign's command line):
  - rotation deck: Flow's default, the fold that held it out (unseen) and `all5` (seen), three seeds each;
  - test-only deck: Flow's default and `all5` (unseen), three seeds;
  - arms `pair` (abort model from the first step) and `pair_sw` (abort model also waits for the first
    linear-solver failure); `pair_sw` only on SPE11A, SPE11B, SPE10 MOD02-01 and Norne MSW, where Flow's
    default has linear-solver failures. On the other decks it repeats Flow's default by construction;
  - quickest decks first, Sleipner last (three `pair` runs; its default runs are in the paper campaign).

## Queue

Unit `lodo-20261204` runs `run_queue.sh` (log `queue.log`):

1. Waits until the paper campaign's queue (`tmp/paper_decks_20261203`) stops at the STOP file placed for
   this campaign (after its SPE11C default run), and no Flow runs.
2. Smeaheia sweep, passes a, b, c.
3. Training (`train.log`, models in `models/`, logs in `logs/`).
4. The 68 runs of `jobs.txt` (runs in `runs/`, done list `jobs_done.txt`).
5. Writes `summary.txt`, removes the paper campaign's STOP file and restarts its queue as unit
   `paper-queue-20261204` (its six SPE11C model runs), appending to its `queue3.log`.

2026-12-04 05:45, the user: "stop SPE11C". The paper queue's SPE11C default r1 run was stopped
(SIGTERM, incomplete) and its STOP file now says the six SPE11C model runs are on hold. It no longer
names this campaign, so step 5 leaves the paper queue stopped. The campaign started at 05:46.

06:21 the queue stopped at the training step: the Smeaheia sweep runs with damping 1.6 and coarsening
target 1200 or 600 crashed in all three passes (exit 1 after ~41 s; Flow exception on rank 12 in the
well code, `updateWellControlsAndNetworkIteration() failed: ... Canonical phase 0 is not active`, at
report step 51/114, 1 Jan 2035), and `train.sh` required all nine settings. The driver had renamed
their CSVs `*.failed-exit1.csv`. 13:12 `train.sh` leaves crashed settings out (not the default one),
as the main models did with Smeaheia's old 6-setting sweep (no damping 1.6 at all), and the queue was
restarted (sweep done, so it starts with training).

- Progress: `tail queue.log`; table of runs so far: `./run_lodo.sh summary`. Wall-time tally: `TALLY.md`
  (`live_tally.py`, rewritten by `run_lodo.sh` when a run starts and ends; added 13:15).
- A file `STOP` here ends the queue before the next sweep pass or job. `systemctl --user stop
  lodo-20261204` stops it at once. In both cases the paper queue is not restarted: remove
  `tmp/paper_decks_20261203/STOP` and start its `queue.sh` by hand.
- A rerun of `run_queue.sh` skips what is done.

## Results

All 68 runs done 2026-12-04 16:13: `TALLY.md` (wall-time tally, `live_tally.py`), `summary.txt`. Flow's
default of SPE11B and SPE10 MOD02-01 ran with other (unidentified, not this campaign's) Flow processes
alongside; `TALLY.md` flags them and lists the paper campaign's clean default runs as a reference where
they exist.

## Nine arms, and the five-arm rerun on another machine (added 2026-12-07)

`run_lodo.sh` now runs nine arms (the arms of `bench_neural_cpr.sh`, under the campaign's names):

| run_lodo.sh | bench_neural_cpr.sh | What runs |
|---|---|---|
| `amg` | neural-amg | neural AMG model alone, with its after-failure rule |
| `amg_norule` | neural-amg-norule | neural AMG model alone, without the rule |
| `abort` | neural-abort | neural abort model alone, from the first step |
| `abort_sw` | neural-abort-waits | abort model alone, waits for the run's first linear-solver failure |
| `pair` | neural-amg+abort | AMG + abort from the first step (run on 4 Dec) |
| `pair_sw` | neural-amg+abort-waits | AMG + abort that waits (run on 4 Dec) |
| `pair_norule` | neural-amg-norule+abort | AMG without the rule + abort from the first step |
| `la` | neural-linsolve-abort | neural linear-solve abort model alone (threshold 0.9) |
| `pair_la` | neural-amg+abort+linsolve-abort | `pair` + linear-solve abort model |

Models, all committed in `neural_models/lodo/`: `amg/5in_lodo_<set>_p1..3`, `abort/cnv_lodo_<set>_s0..2`
(`train.sh`), `linabort/lin_lodo_<set>_s0..2` (`train_linabort.sh`). The linear-solve abort models follow
the paper campaign's recipe on the rotation decks only (Norne MSW and SPE10 MOD02-01 stay test-only), from
the paper campaign's residual logs plus two log runs of Norne and SPE9 (`run_lodo.sh <deck> lalog 0`, both
identical to Flow's default). Both training scripts use single-threaded BLAS: a rerun gives bit-identical
models (`md5.txt` in each model folder). Training needs the training data (`training_data/`, see "Training
data" below); a benchmark rerun does not.

### `run_lodo_five.sh` / `run_lodo_seven.sh`: the five- and seven-arm benchmarks on any machine

Arms `amg`, `abort`, `abort_sw`, `pair`, `pair_sw`, three seeds, on the nine decks (rotation decks with
their hold-out set and `all5`, test-only decks with `all5`). Arms that would repeat another run exactly are
left out: on a deck whose Flow default has no linear-solver failure, `amg`, `abort_sw` and `pair_sw` equal
the default, and `abort` equals `pair` unless that `pair` run had a linear-solver failure (checked after
each `pair` run). With the default's failures as on the paper's machine: 27 default runs (three per deck)
+ 114 model runs, about 5 1/2 h at 32 ranks x 2 threads, Sleipner last (about 1 h).

`run_lodo_seven.sh` adds `amg_norule` and `pair_norule` (the AMG model acting from the first step, alone
and with the abort model; they show what the AMG model's after-failure rule is for). They act from the
first step, so they run on every deck: 84 more runs (27 default + 198 model runs in all), about 3 h more. Both
scripts use the same output folder, so a seven-arm run after a five-arm run adds only the no-rule runs.

**Launch (8 Dec): pinned.** Both scripts pin every MPI rank to cores of its own, NUMA-locally, with its
OpenMP threads on those cores: `mpirun --map-by ppr:<NPROCS/NUMA nodes>:numa:PE=<THREADS> --bind-to core`,
`OMP_PLACES=cores`, `OMP_PROC_BIND=close` (32 x 2 on a 4-node machine: 8 ranks x 2 cores per node; the
layout is taken from `lscpu`, and a layout that does not fit stops the script). Pinned runs do the same
iterations as unpinned ones but are 6-23 % faster, depending on the deck, and repeat to about 1 % (cno-0009
A/B test, 8 Dec; the 5 Dec probe on cno-0008: Smeaheia -8 %, SPE11B -12.6 %). The pinned seven-arm run on
cno-0008 (8 Dec) took 9 h; all 207 runs that the unpinned run of 7 Dec also made have the same iteration
counts and are 8.7 % faster (geometric mean). Pinning speeds up Flow's
default as much as the models, so only changes against a pinned default count, and pinned and unpinned
walls are never mixed: the launch is written to `OUT/launch.txt`, and a folder is not continued with another
launch. `PIN=0` gives the old `--bind-to none` (every run before 8 Dec); `MPI_ARGS` replaces both. Pinning
needs the machine to itself: another job on the same cores slows a pinned run more than an unpinned one.

```
./setup_bench_env.sh                         # repository root: builds flow at the pinned dfe494fdd, decks
cd paper/lodo_20261204
DRY_RUN=1 ./run_lodo_five.sh                 # the plan only
nohup ./run_lodo_five.sh > five.out 2>&1 &   # all decks; DECK_LIST="spe9 spe11a" for some
nohup ./run_lodo_seven.sh > seven.out 2>&1 & # seven arms (after or instead of five)
```

Settings by environment: `FLOW`, `DECKS`, `NPROCS` (32), `THREADS` (2), `PIN` (1 = pinned, 0 =
`--bind-to none`), `MPI_ARGS` (replaces the launch `PIN` chooses), `SEEDS` (`0 1 2`), `ARMS` (any of the
nine; all nine = 27 default + 282 model runs), `DEFAULT_RUNS` (3), `OUT` (default `runs_lodo_pinned_<host>/`
here; unpinned: `runs_lodo_<host>/`, or `runs_five_<host>/` where a run before 7 Dec 21:30 made only that
one; git-ignored), `FLOW_LOCK` (a lock file held during each run, to share the machine with other queues). In
`OUT`: `runs/`, `TALLY.md` (wall-time tally, rewritten after every run), `summary.txt`, `jobs.txt`,
`jobs_done.txt`, `queue.log`. A rerun skips finished runs; a file `STOP` in `OUT` ends it before the next run.

`run_lodo.sh` reads the same variables (`FLOW_LA` = binary for `la`, `pair_la`, `lalog`, default `FLOW`;
`RUNS_DIR`; `PIN` defaults to 0 there, so a single run is pinned only with `PIN=1`). Each run records its
launch in `run_info.txt` and `env.txt`, and a pinned run's `flow.log` starts with mpirun's binding report. `live_tally.py` takes Flow's default of a deck from the runs in `RUNS_DIR` (mean of the
default runs at this rank count); only Sleipner falls back to the paper campaign's default runs when there
is none. `jobs.txt` in this folder stays the record of the 4 Dec runs.

Checked 7 Dec on the paper's machine (binary `flow_linabortA_20261207` = dfe494fdd): on SPE9 (three seeds,
both sets) and Norne MSW (seed 0) Flow's default, `pair` and `pair_sw` give the 4 Dec iteration counts, and
`train_linabort.sh` rebuilds the 36 linear-solve abort models bit for bit; `run_lodo_seven.sh` on SPE9
(seed 0) adds only the four no-rule runs, and the held-out ones match the campaign's runs of 7 Dec.

### Results of 7-8 Dec on cno-0008 and how to reproduce them (`records_cno-0008/`)

Two seven-arm runs on cno-0008 (4 sockets x 18 cores, one NUMA node per socket; details in
`records_cno-0008/MACHINE_AND_BUILD.md`), both with the binary `flow_linabortA_20261207` (md5
21a89837..., opm-simulators dfe494fdd on Dune 2.11.0, opm-common f1caa59f, opm-grid c948fced, OpenBLAS; the
commits `setup_bench_env.sh` pins), the decks at 4c41a05 and the models in `neural_models/lodo/`:

| Folder | Launch | Default runs per deck | Runs | Time | Scripts |
|---|---|---|---|---|---|
| `records_cno-0008/unpinned_20261207/` | `mpirun --bind-to none` | 1 | 207 | 7 Dec 20:56 - 8 Dec 05:39 | 4587a31 (same launch and runs as this commit with `PIN=0 DEFAULT_RUNS=1`) |
| `records_cno-0008/pinned_20261208/` | `--map-by ppr:8:numa:PE=2 --bind-to core`, `OMP_PLACES=cores OMP_PROC_BIND=close` | 3 | 225 | 8 Dec 05:40 - 14:43 | this commit |

Each folder holds what the run left in its `OUT` (`TALLY.md`, `summary.txt`, `jobs.txt`, `jobs_done.txt`,
`queue.log`, `launch.txt`), the runner's log (`campaign_*.out`) and per run `run_info.txt` (deck, binary
and md5, launch, models), `env.txt` (every `OPM_`/`OMP_` setting), `exit_code`, `max_flow_procs` and, pinned,
`bindings.txt` (mpirun's binding report). The Flow output itself (210 GB) is not in git. All 432 runs
exited 0; the 207 runs in both folders have the same iteration counts.

To repeat them (`FLOW_LOCK` was only used to share the machine with another queue):

```
./setup_bench_env.sh                                    # repository root, this branch
cd paper/lodo_20261204
nohup ./run_lodo_seven.sh > seven_pinned.out 2>&1 &     # pinned, 3 defaults -> runs_lodo_pinned_<host>
PIN=0 DEFAULT_RUNS=1 nohup ./run_lodo_seven.sh > seven.out 2>&1 &   # unpinned set-up of 7 Dec -> runs_lodo_<host>
records_cno-0008/compare_counts.sh records_cno-0008/pinned_20261208/summary.txt runs_lodo_pinned_$(hostname -s)/summary.txt
```

The two runs need the machine to themselves and one after the other (about 9 h each). Iteration counts
(Newton, linear, give-ups, failed attempts, AMG picks changed, solves ended) are what must repeat:
`compare_counts.sh` lists every run whose counts differ. They depend on the build, not on the launch: the
BLAS changes them (ATLAS instead of OpenBLAS: SPE10 MOD02-01's default takes 319 Newton iterations, not
313), so `setup_bench_env.sh` links OpenBLAS where the generic BLAS is OpenBLAS and names the BLAS in
`build/BUILD_COMMITS.txt`; another compiler can change them too. Wall times belong to the machine: compare
changes against a default of the same machine and launch, never pinned with unpinned walls.

### Training data (`training_data/`)

`lodo_training_data_20261204.tar.zst` (45 MB; 671 MB, 531 files unpacked; `MANIFEST.sha256` = sha256 of
every file) holds everything `train.sh` and `train_linabort.sh` read, under the paths they had on the
machine of the paper, relative to its workspace folder (`5release/`, `4masterremove/`, `2remove/`):

- neural AMG model: the release AMG sweeps (CSV per setting) of Norne and SPE9 (1 Dec), SPE11A and SPE11B
  (30 Nov) and Smeaheia (4 Dec, with the two crashed settings' renamed CSVs);
- neural abort model: the DBG file of every sweep run, the 48 Flow-default label runs of Norne and SPE9
  (12 Nov), the augmented CSVs it reads through `--csv-dir`, and the test DBGs it only prints an evaluation
  for; one test run of a deck outside this campaign is left out (`train_abort_policy.py` scores test runs
  after the model is trained and looks up CSVs per run, so the models do not change);
- neural linear-solve abort model: per log run `exit_code`, the DBG file and the residual log
  (`linabort.log`, or `flow.log` with `--linear-solver-verbosity=2`).

The two list files of the 1 Dec retrain that `train.sh` reads hold paths relative to the workspace;
`train.sh` makes them `WORK` paths (as it does with the machine's own absolute paths).

```
mkdir -p /path/to/work
tar -I zstd -xf training_data/lodo_training_data_20261204.tar.zst -C /path/to/work
(cd /path/to/work && sha256sum -c --quiet $OLDPWD/training_data/MANIFEST.sha256)
WORK=/path/to/work OUT=/path/to/out ./train.sh            # 18 AMG + 18 abort models, NC = training programs
WORK=/path/to/work OUT=/path/to/out ./train_linabort.sh   # 18 linear-solve abort models
```

`train.sh` takes the training programs from `opm-simulators/doc/neural_cpr` of this repository (dfe494fdd
after `setup_bench_env.sh`; unchanged since 024ee3d3b of 30 Nov, with which the models were trained); `NC=`
names another folder. Check the new models against the committed ones (model and `.meta` files):

```
for d in amg abort linabort; do (cd /path/to/out/models/$d && md5sum -c --quiet $OLDPWD/../../neural_models/lodo/$d/md5.txt) && echo "$d: identical"; done
```

Checked 8 Dec on cno-0008: the archive unpacked into an empty folder, the training programs taken from
dfe494fdd (`git archive`), `train.sh` (3 min) and `train_linabort.sh` (5 min) rebuilt all 54 models of
`neural_models/lodo/` byte for byte (model and `.meta` files; numpy 1.26.4, Python 3.12.3); their file
lists matched the 4 Dec training's except for the one left-out test run.

### Single-model arms and the selector table of 9 Dec (`run_lodo_selector.sh`, `run_revised_selector.sh`, `selector/`)

`run_lodo_selector.sh` = `run_lodo_seven.sh` plus three arms that have one AMG model file per set and no
seeds, each with the three-of-three neural abort model (`abort/cnv_lodo_<set>_unanimous`: gives up only
when all three seed models agree): `tuned_3of3` (the tuned AMG setting, damping 1.3 and coarsen target
1200), `guard_3of3` (grid-size guard, `amg/guarded_seed0_<set>`) and `sel_3of3` (neural AMG model with a
learned fallback, the "revised selector", `amg/learned_reliability_<set>`). Same output folder as the five-
and seven-arm scripts: 36 more runs, about 1 h 25 min. `TALLY.md` gets three more columns and
`SELECTOR_TABLE.md` holds the selector table (Flow's default, the three arms, the quickest seed of the pair
arms; per deck, seen and unseen). `selector/README.md` has the recorded table of 9 Dec, the models, and the
scripts that rebuild the model files byte for byte with their inputs and checksums. These model files are
not in the model folders' `md5.txt`, which list what `train.sh` builds.

`seed0_3of3` ("pure neural": the Seed 0 AMG model `amg/5in_lodo_<set>_p1` at every rebuild from the first
step, no rule, no fallback, + the three-of-three abort model; every set) is a fourth single-model arm (10
Dec). `bench_neural_cpr_table.sh` (repository root) runs the four-arm table: Flow's default, AMG
(`amg_norule`) and abort (`abort`, here on every deck) over three seeds, pure neural (`seed0_3of3`) and
Neural choice (`sel_3of3`: the first-rebuild network of 9 Dec kept the revised selector's own first setting
on every deck); eight decks (SPE10 MOD02-01 left out, Sleipner last), 125 runs, about 4 1/2 h, table in
`TABLE.md` of its output folder (`bench_table.py`). Its default launch is the pinned 32 ranks x 2 threads; on a machine
where that does not fit it picks one that does (32 ranks unpinned, fewer ranks, or one serial process
without mpirun), says so and records it in `nprocs.txt`; `NPROCS`, `THREADS`, `PIN` and `MPI_ARGS` override it.
Iteration counts match the recorded runs only at 32 ranks. Linux and macOS (10 Dec): the run scripts
need bash 3.2 or later and Python 3.8 or later; without `lscpu` (macOS) the launch is unpinned, and `timeout`,
`md5sum`, `flock` and `/proc` are used only where they exist.

`run_revised_selector.sh` runs `sel_3of3` alone (11 runs, about 26 min, output folder
`runs_revised_selector_<host>`) and writes the selector table with that column from the new runs and the
other columns as recorded on cno-0008 (`selector/recorded_cno-0008_20261209.csv`).

From the repository root, run the benchmark or print the recorded table:

```bash
cd paper/lodo_20261204
./run_revised_selector.sh            # Run Revised + 3/3 and write SELECTOR_TABLE.md
./run_lodo_selector.sh               # Run all arms and write TALLY.md and SELECTOR_TABLE.md
python3 selector/table.py --recorded # Print the saved selector table
```

Prefix either shell runner with `DRY_RUN=1` to print its run plan. See the
[selector setup instructions](selector/README.md) for the Flow build, decks,
and launch settings.

### Neural choice startup experiment

From `paper/lodo_20261204`, regenerate `full_deck_choices.csv` using the saved
decisions and full deck timings:

```bash
python3 neural_choice/reproduce.py --score /tmp/neural-choice
```

For a fresh checkout, install NumPy 1.26.4 and SciPy 1.11.4 in a Python 3.12
environment. To refit the model from the archived timings, run:

```bash
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 neural_choice/reproduce.py /tmp/neural-choice
```

Both commands use archived data and require only Python and its dependencies.
The [Neural choice README](neural_choice/README.md) documents the saved weights
and the inputs used to reproduce the tally.
