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
models (`md5.txt` in each model folder). Training needs the data folders named in the scripts (`WORK=`); a
benchmark rerun does not.

### `run_lodo_five.sh` / `run_lodo_seven.sh`: the five- and seven-arm benchmarks on any machine

Arms `amg`, `abort`, `abort_sw`, `pair`, `pair_sw`, three seeds, on the nine decks (rotation decks with
their hold-out set and `all5`, test-only decks with `all5`). Arms that would repeat another run exactly are
left out: on a deck whose Flow default has no linear-solver failure, `amg`, `abort_sw` and `pair_sw` equal
the default, and `abort` equals `pair` unless that `pair` run had a linear-solver failure (checked after
each `pair` run). With the default's failures as on the paper's machine: 27 default runs + 114 model runs
a pass, about 6 h at 32 ranks x 2 threads, Sleipner last (about 1 1/2 h).

Stable wall times (since 2026-12-08). Iteration counts repeat exactly from run to run; wall times do not.
With the launch of the recorded runs (`mpirun --bind-to none`) identical runs differed by 3-5 % in wall
time within a night, and each deck had a single default run, whose error moved every arm of the deck. The
script therefore

1. launches pinned (`PIN=1`): every rank on `THREADS` cores of its own, the ranks spread evenly over the
   NUMA nodes (Open MPI `--map-by ppr:<ranks per node>:numa:pe=<THREADS> --bind-to core`, with
   `OMP_PLACES=cores OMP_PROC_BIND=close`). On cno-0009 repeated default runs then agree within about 1 %
   (2 % on SPE9), with the same iteration counts;
2. runs Flow's default `DEFAULT_RUNS` (3) times per deck and pass and takes their median;
3. runs the whole benchmark `PASSES` (2) times, one pass after the other, and writes `WALL.md`
   (`wall_passes.py`): every wall time as the mean of the passes, and next to each change by how much the
   passes differ, which is the timing error of the table;
4. requires a run to repeat its iteration counts in every pass; `WALL.md` lists a run that does not and
   leaves it out of the means.

Pinned runs are 6-23 % quicker than unpinned ones, by a different amount on each deck, so the two must not
be mixed: the script stops if `OUT` holds runs of another launch. The recorded runs of 4 and 7 Dec are
unpinned; `PIN=0 PASSES=1 DEFAULT_RUNS=1` repeats that set-up.

On cno-0008 the seven arms ran pinned on 8 Dec (05:40-14:43, 225 runs, one pass, `runs_lodo_pinned_cno-0008`,
with an earlier version of these scripts that wrote the same binding as `--map-by ppr:8:numa:PE=2 --bind-to
core --report-bindings, OMP_PLACES=cores OMP_PROC_BIND=close`; `run_lodo_five.sh` and `wall_passes.py` take
that for the launch they use, so a rerun there adds pass 2). Its 138 runs that the unpinned run of 7 Dec
also made have the same iteration counts and are 8.4 % quicker (geometric mean); its three default runs per
deck agree within 0.5 % except SPE10 MOD02-01, where runs of the default's exact iterations took 177-201 s.

`run_lodo_seven.sh` adds `amg_norule` and `pair_norule` (the AMG model acting from the first step, alone
and with the abort model; they show what the AMG model's after-failure rule is for). They act from the
first step, so they run on every deck: 84 more runs a pass (27 default + 198 model runs), about 3 h more a
pass. Both scripts use the same output folder, so a seven-arm run after a five-arm run adds only the
no-rule runs.

```
./setup_bench_env.sh                         # repository root: builds flow at the pinned dfe494fdd, decks
cd paper/lodo_20261204
DRY_RUN=1 ./run_lodo_five.sh                 # the plan only
nohup ./run_lodo_five.sh > five.out 2>&1 &   # all decks, two passes; DECK_LIST="spe9 spe11a" for some
nohup ./run_lodo_seven.sh > seven.out 2>&1 & # seven arms (after or instead of five)
PASSES=3 ./run_lodo_five.sh                  # later: add a third pass to the same OUT
python3 wall_passes.py OUT                   # rewrite OUT/WALL.md at any time
```

Settings by environment: `FLOW`, `DECKS`, `NPROCS` (32), `THREADS` (2), `PIN` (1; 0 = `mpirun --bind-to
none`), `MPI_ARGS` (mpirun flags given by hand; `PIN` is then ignored), `PASSES` (2), `DEFAULT_RUNS` (3),
`SEEDS` (`0 1 2`), `ARMS` (any of the nine; all nine = 27 default + 282 model runs a pass), `OUT` (default
`runs_lodo_pinned_<host>/` here; for an unpinned launch `runs_lodo_<host>/`, or `runs_five_<host>/` where a
run before 7 Dec 21:30 made only that one; git-ignored), `FLOW_LOCK` (a lock file held during each run, to
share the machine with other queues; a pinned run needs the machine to itself). Pass 1 is in `OUT`, pass
k > 1 in `OUT/pass<k>`, each with `runs/`, `TALLY.md` (wall-time tally of the pass, rewritten after every
run), `summary.txt`, `jobs.txt`, `jobs_done.txt`, `queue.log`; `OUT/WALL.md` covers all passes. A rerun
skips finished runs; a file `STOP` in `OUT` ends it before the next run.

`run_lodo.sh` reads the same variables (`FLOW_LA` = binary for `la`, `pair_la`, `lalog`, default `FLOW`;
`RUNS_DIR`), but launches unpinned unless `PIN=1` is set, as all its recorded runs did; `./run_lodo.sh
launch` prints the mpirun flags it would use. `live_tally.py` takes Flow's default of a deck from the runs in `RUNS_DIR` (mean of the
default runs at this rank count); only Sleipner falls back to the paper campaign's default runs when there
is none. `jobs.txt` in this folder stays the record of the 4 Dec runs.

Checked 7 Dec on the paper's machine (binary `flow_linabortA_20261207` = dfe494fdd): on SPE9 (three seeds,
both sets) and Norne MSW (seed 0) Flow's default, `pair` and `pair_sw` give the 4 Dec iteration counts, and
`train_linabort.sh` rebuilds the 36 linear-solve abort models bit for bit; `run_lodo_seven.sh` on SPE9
(seed 0) adds only the four no-rule runs, and the held-out ones match the campaign's runs of 7 Dec.
