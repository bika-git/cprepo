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
