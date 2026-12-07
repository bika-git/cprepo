# Paper campaigns

Scripts, tables and decks of the runs behind the paper's results, one folder per campaign. The folders keep
the names they were run under, so the scripts find each other (`../paper_decks_20261203`, ...).

## Setup

`setup_bench_env.sh` (repository root) builds `build/opm-simulators/bin/flow` from the pinned
opm-simulators commit and checks out the decks into `decks/`. The scripts use that binary and those decks;
`FLOW=<binary>` and `DECKS=<folder>` override them. Runs go to `runs/` inside each campaign folder (not kept in
git). All runs: 32 MPI ranks x 2 threads, `mpirun --bind-to none`, Flow's default solver settings unless an arm
says otherwise. Each run waits until no other Flow process runs; the chain scripts also hold the lock file
`FLOW_LOCK` (default `flow.lock` in the campaign folder), so that several queues on one machine take turns.

## Campaigns

| Folder | What | Run | Tables |
|---|---|---|---|
| `paper_decks_20261203/` | the paper's decks: Flow's default, neural AMG model, neural abort model and the pair, seen and unseen (hold-out models), repeats; also the static test arms | `run_models.sh <deck> <arm> <seed> [unseen]`; `queue.sh` runs `jobs.txt`; `chain.sh` runs its arguments | `TALLY.md` (`live_tally.py`, rewritten at every run), `compact_tally.py`, `wall_tables.py`, `accuracy.py`, `ref_compare.py` |
| `paper_decks_20261203/linabort_20261204/` | neural abort inside the linear solve (arms `laoff`, `lalog`, `la`, `pair_la`, ... of `run_models.sh`) | `la_chain.sh`; training `train_linabort.py` on `lalog` runs | `SUMMARY.md`, `summarize_la.py`, `compare_la.py`, `direct_saving.py` |
| `paper_decks_20261203/abort_newton/` | recipe of the ten-deck abort models (arms `abort10`, `abort9`) | `train.sh` (commands) | |
| `lodo_20261204/` | leave-one-deck-out: pairs trained on four of Norne, SPE9, SPE11A, SPE11B, Smeaheia and tested on the fifth and on Norne MSW, SPE10 and Sleipner | `run_lodo.sh <deck> <arm> <seed> [<set>]` (nine arms); `run_queue.sh` runs `jobs.txt`; `run_lodo_five.sh` / `run_lodo_seven.sh` = the five- / seven-arm benchmark on any machine; training `train.sh`, `train_linabort.sh` (need the training data, `WORK=`) | `TALLY.md` (`live_tally.py`), `summary.txt` |
| `spe11c_window_20261206/` | SPE11C injection years 45 to 75 as a restart window: Flow's default and the pair | `chain.sh` (first the prefix run that writes the restart, then the window) | `check_window.py`, `compare_window.py` |

## Decks outside the decks repository

- `paper_decks_20261203/decks/spe11a_r1_5h/`: SPE11A r1 (`benchmark/spe11a/r1_Cart_1cm` of `spe11_decks`) cut at
  5 h, the end of injection.
- `paper_decks_20261203/decks/spe11b_fullcp3_50y/`: SPE11B full_cp3 (`convergence/full_cp3-z5mish-x5m`) cut at
  year 50, the end of injection.
- `paper_decks_20261203/decks/statoil_sector/`: the gzipped Statoil sector deck of the decks repository,
  unpacked by `unpack.sh` before its first run (`run_models.sh` does this).
- `spe11c_window_20261206/deck/`: the window decks. `SPE11C_W45.DATA` restarts from `../runs/prefix` (made by
  `chain.sh`) and sets the year-45 temperature field (`TEMPI_Y45.INC`): Flow 2026.10 overwrites the
  temperature of a CO2STORE restart with TEMPI.

Their include files are links to the original decks in `decks/`, unchanged.

## Models

`../neural_models/INDEX.md` (section "Paper campaigns") and `../models/README.md` (main set).

## Binaries of the recorded runs

| Binary | Code | Used for |
|---|---|---|
| `flow_rel_20261203` | opm-simulators ce00bf81e | all runs except those below |
| `flow_linabort_20261204` | the code of dfe494fdd (pinned) | `la*`, `pair_la*` arms; with the switches unset it repeats ce00bf81e exactly |
| `flow_rel_20261130` | release branch of 30 Nov | Smeaheia AMG sweep of `lodo_20261204/driver.py` |
| `flow_keep_20261203`, `flow_retry_20261203`, `flow_extrap*_20261204` | switches that were tried and dropped; not in the repository | arms `keep*`, `rd*`, `extrap*` only |

The pinned commit (dfe494fdd) repeats `flow_rel_20261203` exactly while its new switches are unset, so one
build serves every arm except the dropped ones.
