# Wall-time tally, updated 2026-12-05 10:14:26

**Running:** nothing at the moment of this update.
**On hold** (file `STOP`; the user said "stop SPE11C" on 2026-12-04 05:45): `spe11c pair_sw 0`, `spe11c pair 0`, `spe11c pair_sw 1`, `spe11c pair 1`, `spe11c pair_sw 2`, `spe11c pair 2`.

**Memory fix, 2026-12-03 20:40:** before it, the machine's memory was full of file cache and half of each Flow rank's memory sat next to another CPU; big decks ran slower and slower through the day (Sleipner's default: 735.0 s at 12:46, 612.5 s after the fix, same iterations). Every run now starts with free memory on all four memory banks. Where a deck has a default run from after the fix, the changes below are against it. Iteration counts are not affected. † = model run from before the fix (3 Dec 04:58-12:36; all SPE11A rows, SPE11B's abort-alone rows, the SPE11B r2 / r3 and Statoil pair rows). Identical work ran slower then from about 10:00: SPE11A's default 189.0 s at 10:13 (185.8 s after), SPE11A pair seed 0 126.7 s at 10:22 (121.0 and 119.8 s after), SPE11B's default 197.1 s at 11:22 (185.1 s after); the default runs before 06:00 (SPE11B r2, r3, Statoil) and at 09:58 (Norne MSW) match their later repeats within 1.2 %. Where a seed was repeated after the fix, the repeat is used.

The file is rewritten when a run starts and when it ends. Wall = setup + simulation. Changes are against Flow's default of the same deck in this campaign.
"AMG + abort" = neural AMG model (acts after the run's first linear-solver failure) + neural abort model. "Waits" = the abort model also waits for that failure; "from start" = it may give up from the first step.

## Overview: mean wall over the finished seeds

| Deck | Models | Flow's default | AMG + abort, waits | AMG + abort, from start |
|---|---|---|---|---|
| SPE11A | main, SEEN | 185.8 s (2 runs) | **118.7 s, −36.1 % †** | 122.2 s, −34.2 % † |
| SPE11A | hold-out (no SPE11A), **UNSEEN** | 185.8 s (2 runs) | **155.7 s, −16.2 % †** | 158.9 s, −14.5 % † |
| SPE11B | main, SEEN | 185.1 s (2 runs) | 184.6 s, −0.3 % | **175.4 s, −5.2 %** |
| SPE11B | hold-out (no SPE11B), **UNSEEN** | 185.1 s (2 runs) | **174.6 s, −5.7 %** | 181.7 s, −1.8 % |
| Smeaheia | main, SEEN | 65.1 s (2 runs) | **62.0 s, −4.8 %** | 64.0 s, −1.7 % |
| SPE11A coarse grid (55x1x74 example deck, 5 h) | main (SPE11A in training), new grid | 23.4 s (2 runs) | **16.8 s, −28.3 %** | 31.8 s, +35.6 % |
| SPE11A coarse grid (55x1x74 example deck, 5 h) | hold-out (no SPE11A), **UNSEEN** | 23.4 s (2 runs) | **14.2 s, −39.2 %** | 14.7 s, −37.2 % |
| SPE11A r1, 5 h (Cartesian 1 cm, uncapped capillary pressure) | main (SPE11A in training), new grid | 175.0 s (2 runs) | **148.2 s, −15.3 % (2 seeds)** | 150.3 s, −14.1 % |
| SPE11A r1, 5 h (Cartesian 1 cm, uncapped capillary pressure) | hold-out (no SPE11A), **UNSEEN** | 175.0 s (2 runs) | 149.6 s, −14.5 % | **148.5 s, −15.1 %** |
| SPE11A Cartesian 1 cm, 5 h (training deck's tables) | main (SPE11A in training), new grid | 165.2 s (2 runs) | 131.5 s, −20.4 % | **129.4 s, −21.7 %** |
| SPE11A Cartesian 1 cm, 5 h (training deck's tables) | hold-out (no SPE11A), **UNSEEN** | 165.2 s (2 runs) | 141.3 s, −14.5 % | **140.6 s, −14.9 %** |
| SPE11B r2 | main (SPE11B in training), new grid | 448.0 s (2 runs) | **416.1 s, −7.1 % †** | 421.4 s, −5.9 % † |
| SPE11B r2 | hold-out (no SPE11B), **UNSEEN** | 448.0 s (2 runs) | **426.3 s, −4.8 % †** | 434.2 s, −3.1 % † |
| SPE11B r3 (convective) | main (SPE11B in training), new grid | **391.0 s (2 runs)** | 410.4 s, +5.0 % † | 409.2 s, +4.7 % † |
| SPE11B r3 (convective) | hold-out (no SPE11B), **UNSEEN** | **391.0 s (2 runs)** | 404.4 s, +3.4 % † | 403.4 s, +3.2 % † |
| SPE11B full_cp3 (5 m grid, 376,768 cells), cut at year 50 = end of injection | main (SPE11B in training), new grid | 1319.0 s | no run yet | **1208.6 s, −8.4 % (1 seed)** |
| SPE11B full_cp3 (5 m grid, 376,768 cells), cut at year 50 = end of injection | hold-out (no SPE11B), **UNSEEN** | 1319.0 s | no run yet | **1277.2 s, −3.2 % (1 seed)** |
| Norne MSW | main, **UNSEEN** deck | 57.2 s (2 runs) | 56.5 s, −1.1 % | **52.6 s, −8.0 %** |
| Statoil sector model | main, **UNSEEN** deck | 1008.4 s | **1000.7 s, −0.8 % †** | 1076.8 s, +6.8 % † |
| Sleipner | main, **UNSEEN** deck | 590.9 s (2 runs) | 561.9 s, −4.9 % (1 seed) | **561.3 s, −5.0 %** |
| SPE11C | main, **UNSEEN** deck | **7886.3 s** | no run yet | no run yet |

## Neural linear-solve abort (2026-12-04/05; uncommitted binary)

A small neural network (13 inputs from the residual history of the solve in progress, one hidden layer of 16) ends a linear solve it expects to fail before the 20-iteration cap; Flow then cuts the time step as it does at the cap. Cap, tolerances and step control unchanged; threshold 0.9. Binary `flow_linabort_20261204` (switches `OPM_CPR_LINABORT_*`); with them unset or log only it repeats Flow's default and the pair exactly (checks table below). Main models = trained on the residual logs of SPE11A, SPE11B (default and pair runs), SPE10 MOD02, Norne MSW and Smeaheia; hold-out = the same without SPE11A or without SPE11B. All its runs are from after the memory fix. The ended solves themselves save 1-3 % of the wall; the rest of each change comes from a different time-step path (consistent on SPE11A, about ±5 % either way on the SPE11B decks). `linabort_20261204/SUMMARY.md` also counts the log-only run of the new binary as a default run (SPE11A 187.0 s, SPE11B 184.4 s), so its SPE11A changes read 0.6 points larger and its SPE11B changes 0.3-0.4 points smaller than here.

| Deck | Models | Flow's default | Linear-solve abort alone (seed range) | Linear its | AMG + abort, from start | AMG + abort + linear-solve abort, seed 0 | Against the pair's seed 0 |
|---|---|---|---|---|---|---|---|
| SPE11A | main, SEEN | 185.8 s | **176.0 s, −5.3 %** (174.0-177.5) | −7.7 % | 122.2 s, −34.2 % † | 119.4 s, −35.7 % | −0.8 % (pair 120.4 s, 2 runs) |
| SPE11A | hold-out (no SPE11A), **UNSEEN** | 185.8 s | **174.7 s, −6.0 %** (173.4-177.0) | −8.9 % | 158.9 s, −14.5 % † | 159.8 s, −14.0 % | −4.9 % (pair 168.1 s †) |
| SPE11B | main, SEEN | 185.1 s | **180.3 s, −2.6 %** (177.9-182.2) | −8.4 % | 175.4 s, −5.2 % | 181.6 s, −1.9 % | +3.1 % (pair 176.2 s, 2 runs) |
| SPE11B | hold-out (no SPE11B), **UNSEEN** | 185.1 s | **177.8 s, −3.9 %** (174.1-180.5) | −8.2 % | 181.7 s, −1.8 % | 174.4 s, −5.8 % | −2.2 % (pair 178.3 s, 1 run) |
| SPE11B r2 | main (SPE11B in training), new grid | 448.0 s | **433.7 s, −3.2 %** (414.9-453.5) | −3.8 % | 421.4 s, −5.9 % † | 421.7 s, −5.9 % | −0.0 % (pair 421.9 s †) |
| SPE11B r2 | hold-out (no SPE11B), **UNSEEN** | 448.0 s | **419.6 s, −6.3 %** (414.2-425.2) | −4.0 % | 434.2 s, −3.1 % † | 416.6 s, −7.0 % | −5.3 % (pair 439.8 s †) |
| SPE11B r3 (convective) | main (SPE11B in training), new grid | 391.0 s | **410.2 s, +4.9 %** (1 seed) | +0.5 % | 409.2 s, +4.7 % † | – | – |
| SPE11B r3 (convective) | hold-out (no SPE11B), **UNSEEN** | 391.0 s | **406.0 s, +3.8 %** (1 seed) | +1.0 % | 403.4 s, +3.2 % † | – | – |

## Tests with Flow's own settings (no neural model)

Flow's default with `--linear-solver=ilu0` or `dilu` (capped at about twice the deck's default wall; exit 124 = hit that cap, exit 1 = stopped by hand), or with `--cpr-reuse-setup=3`. The "kept" rows use a new, uncommitted switch (`OPM_CPR_KEEP_PRECOND`): a solve may use the preconditioner of an earlier solve instead of updating it; tolerances are unchanged. Setup = time Flow spent setting up the linear solver's preconditioner.

| Deck | Run | Wall | Newton | Linear | Setup | State |
|---|---|---|---|---|---|---|
| Smeaheia | plain ILU0, no CPR | – | – | – | – | did not finish (exit 1; reached day 26,663 of 66,109) |
| Smeaheia | plain DILU, no CPR | – | – | – | – | did not finish (exit 124; reached day 25,202 of 66,109) |
| Smeaheia | CPR, AMG hierarchy never rebuilt | 58.1 s, −10.7 % | 1319, −0.8 % | 1191 | 10.0 s | finished |
| Smeaheia | new binary, switch off (must equal the default) | 71.2 s, +9.5 % | 1329, +0.0 % | 1057 | 13.7 s | finished |
| Smeaheia | preconditioner kept inside a time step | – | – | – | – | did not finish (exit 1; reached day 21,001 of 66,109) |
| Smeaheia | preconditioner kept until a solve needs more than 2 iterations | 314.8 s, +383.8 % | 6187, +365.5 % | 21089 | 22.2 s | finished |
| Smeaheia | kept inside a time step, limits 5 iterations / 100 solves | – | – | – | – | did not finish (exit 1; reached day 24,107 of 66,109) |
| Smeaheia | Flow's default solver read from a JSON file (must equal the default) | 61.0 s, −6.2 % | 1329, +0.0 % | 1057 | 12.1 s | finished |
| Smeaheia | CPR with DILU instead of ILU0 as the fine-level smoother | 69.2 s, +6.4 % | 1306, −1.7 % | 1075 | 14.1 s | finished |
| Smeaheia | CPR with quasi-IMPES instead of true-IMPES pressure weights | – | – | – | – | did not finish (exit 124; reached day 17,532 of 66,109) |
| Smeaheia | Flow's default (CPR) | 65.1 s | 1329 | 1057 | 12.3 s | finished |
| Sleipner | plain ILU0, no CPR | – | – | – | – | did not finish (exit 1; reached day 30 of 5,204) |
| Sleipner | CPR, AMG hierarchy never rebuilt | 765.6 s, +29.6 % | 2249, +5.4 % | 635 | 242.2 s | finished |
| Sleipner | preconditioner kept inside a time step | – | – | – | – | did not finish (exit 124; reached day 303 of 5,204) |
| Sleipner | Flow's default (CPR) | 590.9 s | 2133 | 619 | 240.5 s | finished |

## Newton damping sweep (fixed settings, no neural model)

Flow's default with one Newton damping setting changed. Newton and failure counts are exact; wall differs by up to about 10 % between identical runs, so one run per setting. Capped at about twice the deck's default wall.

| Deck | Setting | Wall | Newton | Failed attempts: Newton / linear | State |
|---|---|---|---|---|---|
| SPE11A | Flow's default | 185.8 s | 10463 | 30 / 231 | finished |
| SPE11A | saturation change per Newton update at most 0.1 (default 0.2) | 161.0 s, −13.4 % (before the memory fix: wall not comparable) | 9169, −12.4 % | 20 / 112 | finished |
| SPE11A | **damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1 | 173.8 s, −6.5 % | 9902, −5.4 % | 20 / 180 | finished |
| SPE11A | **damped retry**: step cut as usual, the retry runs with ds-max 0.1 | 185.0 s, −0.4 % | 10404, −0.6 % | 27 / 205 | finished |
| SPE11B | Flow's default | 185.1 s | 3686 | 0 / 129 | finished |
| SPE11B | saturation change per Newton update at most 0.1 (default 0.2) | 209.0 s, +12.9 % (before the memory fix: wall not comparable) | 3860, +4.7 % | 3 / 67 | finished |
| SPE11B | **damped retry**: step cut as usual, the retry runs with ds-max 0.1 | 181.0 s, −2.2 % | 3686, +0.0 % | 0 / 129 | finished |
| Smeaheia | Flow's default | 65.1 s | 1329 | 10 / 0 | finished |
| Smeaheia | saturation change per Newton update at most 0.05 (default 0.2) | 66.4 s, +2.1 % (before the memory fix: wall not comparable) | 1409, +6.0 % | 12 / 0 | finished |
| Smeaheia | saturation change per Newton update at most 0.1 (default 0.2) | 61.0 s, −6.3 % (before the memory fix: wall not comparable) | 1292, −2.8 % | 11 / 0 | finished |
| Smeaheia | saturation change per Newton update at most 0.4 (default 0.2) | 71.2 s, +9.4 % (before the memory fix: wall not comparable) | 1587, +19.4 % | 15 / 0 | finished |
| Smeaheia | relative pressure change per Newton update at most 0.15 (default 0.3) | 69.7 s, +7.1 % (before the memory fix: wall not comparable) | 1355, +2.0 % | 11 / 0 | finished |
| Smeaheia | relative pressure change per Newton update at most 0.6 (default 0.3) | 65.4 s, +0.5 % (before the memory fix: wall not comparable) | 1536, +15.6 % | 18 / 0 | finished |
| Smeaheia | damping on oscillation down to 0.1 (default 0.5) | 64.5 s, −1.0 % (before the memory fix: wall not comparable) | 1329, +0.0 % | 10 / 0 | finished |
| Smeaheia | damping on oscillation down to 0.3 (default 0.5) | 63.2 s, −2.8 % (before the memory fix: wall not comparable) | 1329, +0.0 % | 10 / 0 | finished |
| Smeaheia | SOR relaxation on oscillation instead of damping | 77.3 s, +18.8 % (before the memory fix: wall not comparable) | 1676, +26.1 % | 23 / 0 | finished |
| Smeaheia | saturations projected after each Newton update | 63.6 s, −2.2 % (before the memory fix: wall not comparable) | 1302, −2.0 % | 7 / 0 | finished |
| Smeaheia | new binary, retry switch off (must equal the default) | 66.4 s, +2.1 % | 1329, +0.0 % | 10 / 0 | finished |
| Smeaheia | **damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1 | 59.3 s, −8.9 % | 1269, −4.5 % | 7 / 0 | finished |
| Smeaheia | **damped retry**: step cut as usual, the retry runs with ds-max 0.1 | 67.8 s, +4.2 % | 1492, +12.3 % | 16 / 1 | finished |
| Norne MSW | Flow's default | 57.2 s | 1545 | 7 / 1 | finished |
| Norne MSW | saturation change per Newton update at most 0.05 (default 0.2) | 52.9 s, −7.5 % (before the memory fix: wall not comparable) | 1283, −17.0 % | 6 / 0 | finished |
| Norne MSW | saturation change per Newton update at most 0.1 (default 0.2) | 49.0 s, −14.4 % (before the memory fix: wall not comparable) | 1276, −17.4 % | 6 / 0 | finished |
| Norne MSW | saturation change per Newton update at most 0.4 (default 0.2) | 58.1 s, +1.5 % (before the memory fix: wall not comparable) | 1527, −1.2 % | 7 / 1 | finished |
| Norne MSW | relative pressure change per Newton update at most 0.15 (default 0.3) | 60.5 s, +5.7 % (before the memory fix: wall not comparable) | 1516, −1.9 % | 11 / 4 | finished |
| Norne MSW | relative pressure change per Newton update at most 0.6 (default 0.3) | 58.1 s, +1.5 % (before the memory fix: wall not comparable) | 1509, −2.3 % | 9 / 2 | finished |
| Norne MSW | damping on oscillation down to 0.1 (default 0.5) | 56.3 s, −1.6 % (before the memory fix: wall not comparable) | 1428, −7.6 % | 6 / 0 | finished |
| Norne MSW | damping on oscillation down to 0.3 (default 0.5) | 59.6 s, +4.2 % (before the memory fix: wall not comparable) | 1633, +5.7 % | 11 / 1 | finished |
| Norne MSW | SOR relaxation on oscillation instead of damping | 73.3 s, +28.1 % (before the memory fix: wall not comparable) | 1987, +28.6 % | 26 / 1 | finished |
| Norne MSW | saturations projected after each Newton update | 54.0 s, −5.5 % (before the memory fix: wall not comparable) | 1388, −10.2 % | 10 / 1 | finished |
| Norne MSW | new binary, retry switch off (must equal the default) | 57.0 s, −0.3 % | 1545, +0.0 % | 7 / 1 | finished |
| Norne MSW | **damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1 | 60.7 s, +6.2 % | 1680, +8.7 % | 17 / 1 | finished |
| Norne MSW | **damped retry**: step cut as usual, the retry runs with ds-max 0.1 | 44.1 s, −22.9 % | 1168, −24.4 % | 5 / 2 | finished |
| Statoil sector model | Flow's default | 1008.4 s | 3668 | 25 / 1 | finished |
| Statoil sector model | saturation change per Newton update at most 0.1 (default 0.2) | 834.4 s, −17.3 % | 3118, −15.0 % | 19 / 0 | finished |
| Statoil sector model | **damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1 | 1167.2 s, +15.7 % | 4375, +19.3 % | 55 / 5 | finished |
| Sleipner | Flow's default | 590.9 s | 2133 | 21 / 0 | finished |
| Sleipner | saturation change per Newton update at most 0.05 (default 0.2) | 1103.8 s, +86.8 % (before the memory fix: wall not comparable) | 2124, −0.4 % | 14 / 0 | finished |
| Sleipner | saturation change per Newton update at most 0.1 (default 0.2) | 530.5 s, −10.2 % | 1906, −10.6 % | 13 / 0 | finished |
| Sleipner | damping on oscillation down to 0.1 (default 0.5) | 602.1 s, +1.9 % | 2133, +0.0 % | 21 / 0 | finished |
| Sleipner | saturations projected after each Newton update | 972.2 s, +64.5 % (before the memory fix: wall not comparable) | 2035, −4.6 % | 19 / 0 | finished |
| Sleipner | **damped retry**: step that fails at 20 Newton iterations retried at the same length with ds-max 0.1 | 576.7 s, −2.4 % | 2229, +4.5 % | 28 / 0 | finished |
| Sleipner | **damped retry**: step cut as usual, the retry runs with ds-max 0.1 | 553.0 s, −6.4 % | 2041, −4.3 % | 22 / 0 | finished |

## Local nonlinear solves (Flow's NLDD, fixed rule, no neural model)

Flow's default with `--nonlinear-solver=nldd`: after the first N Newton iterations of a step, the subdomains (about 1000 cells each) that are not converged are solved locally before each further global iteration. Newton = global iterations only; the local solves cost extra time. One run per setting. Results differ from Flow's default about as much as with the saturation limit 0.1 (Sleipner: plume size up to 6.6 % in the first ten restart steps, 0.07 % median; the neural pair: 0.4 % and 0.01 %).

| Deck | Setting | Wall | Newton | Failed attempts: Newton / linear | State |
|---|---|---|---|---|---|
| Smeaheia | Flow's default | 65.1 s | 1329 | 10 / 0 | finished |
| Smeaheia | local-solve mode on, local solves never start (must equal the default) | 65.1 s, −0.0 % | 1329, +0.0 % | 10 / 0 | finished |
| Smeaheia | local solves after the first 3 Newton iterations of a step | 73.0 s, +12.2 % | 955, −28.1 % | 9 / 0 | finished |
| Sleipner | Flow's default | 590.9 s | 2133 | 21 / 0 | finished |
| Sleipner | local solves after the first 3 Newton iterations of a step | 483.7 s, −18.1 % | 1209, −43.3 % | 17 / 0 | finished |

## Start-guess extrapolation (fixed rule, no neural model)

2026-12-04 early morning, uncommitted binaries `flow_extrap_20261204` / `flow_extrap2_20261204`: the first Newton iteration of each time step starts from a state extrapolated from the last accepted steps instead of the last accepted state. One run per setting.

| Deck | Setting | Wall | Newton | Failed attempts: Newton / linear | State |
|---|---|---|---|---|---|
| SPE11A | Flow's default | 185.8 s | 10463 | 30 / 231 | finished |
| SPE11A | the same for pressure only, never more than the last step's change | 172.4 s, −7.2 % | 9722, −7.1 % | 27 / 166 | finished |
| Smeaheia | Flow's default | 65.1 s | 1329 | 10 / 0 | finished |
| Smeaheia | extrapolation binary, switch off (must equal the default) | 64.2 s, −1.3 % | 1329, +0.0 % | 10 / 0 | finished |
| Smeaheia | each step starts from the state extrapolated from the last two accepted steps | 71.5 s, +9.9 % | 1631, +22.7 % | 16 / 0 | finished |
| Smeaheia | the same for pressure only, never more than the last step's change | 69.8 s, +7.3 % | 1492, +12.3 % | 14 / 0 | finished |
| Smeaheia | the same for all variables, never more than the last step's change | 74.3 s, +14.2 % | 1672, +25.8 % | 21 / 0 | finished |
| Norne MSW | Flow's default | 57.2 s | 1545 | 7 / 1 | finished |
| Norne MSW | each step starts from the state extrapolated from the last two accepted steps | 58.7 s, +2.6 % | 1551, +0.4 % | 6 / 1 | finished |
| Norne MSW | the same for pressure only, never more than the last step's change | 53.7 s, −6.0 % | 1406, −9.0 % | 6 / 0 | finished |
| Norne MSW | the same for all variables, never more than the last step's change | 67.0 s, +17.2 % | 1654, +7.1 % | 14 / 1 | finished |

## Checks: runs that must repeat the work of Flow's default or of the pair exactly

Same Newton and linear iteration counts as the reference = the same work; their walls show the noise of identical work and the cost of the logging. Wall change against Flow's default (the mean above) or against the pair's seed 0 run.

| Deck | Run | Wall | Newton | Linear | Linear failures | Same counts as the reference |
|---|---|---|---|---|---|---|
| SPE11A | Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration) | 201.9 s, +8.6 % | 10463 | 60418 | 231 | yes |
| SPE11A | linear-abort binary, residual log only | 189.2 s, +1.8 % | 10463 | 60418 | 231 | yes |
| SPE11A | AMG + abort, from start, seed 0, repeated after the memory fix | 121.0 s, −4.5 % (seed 0 itself: 126.7 s †) | 7672 | 40276 | 12 | yes |
| SPE11A | AMG + abort, from start, seed 0, linear-abort binary + residual log | 119.8 s, −5.5 % (seed 0 itself: 126.7 s †) | 7672 | 40276 | 12 | yes |
| SPE11B | Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration) | 189.7 s, +2.5 % | 3686 | 23577 | 129 | yes |
| SPE11B | linear-abort binary, residual log only | 183.1 s, −1.1 % | 3686 | 23577 | 129 | yes |
| SPE11B | AMG + abort, from start, seed 0, linear-abort binary + residual log | 177.1 s, +1.0 % | 3640 | 22066 | 48 | yes |
| Smeaheia | Flow's default + feature log (abort-model training data) | 65.3 s, +0.4 % | 1329 | 1057 | 0 | yes |
| Smeaheia | Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration) | 89.3 s, +37.2 % | 1329 | 1057 | 0 | yes |
| Norne MSW | Flow's default + feature log (abort-model training data) | 58.4 s, +2.2 % | 1545 | 5008 | 1 | yes |
| Norne MSW | Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration) | 61.8 s, +8.1 % | 1545 | 5008 | 1 | yes |
| Statoil sector model | Flow's default + feature log (abort-model training data) | 1021.1 s, +1.3 % | 3668 | 6465 | 1 | yes |
| Sleipner | Flow's default + feature log (abort-model training data) | 576.2 s, −2.5 % | 2133 | 619 | 0 | yes |
| SPE10 MOD02 | Flow's default + `--linear-solver-verbosity=2` (prints every linear iteration) | 196.3 s | 313 | 2038 | 9 | no default run of this deck in the campaign |

## Per deck: wall of every seed

### SPE11A: training deck

Flow's default: 185.8 s (mean of 2 runs, 185.4 to 186.3 s), Newton 10463, 231 linear-solver failures. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | main, SEEN | 121.3† | 115.8† | 118.8† | 118.7 s, −36.1 % | −29.8 % |
| AMG + abort, from start, + **linear-solve abort** | main, SEEN | 119.4 | – | – | 119.4 s, −35.7 % | −26.7 % |
| AMG + abort, from start | main, SEEN | 121.0 | 126.6† | 119.0† | 122.2 s, −34.2 % | −27.2 % |
| AMG + abort, waits | hold-out (no SPE11A), **UNSEEN** | 162.6† | 143.3† | 161.3† | 155.7 s, −16.2 % | −8.9 % |
| AMG + abort, from start | hold-out (no SPE11A), **UNSEEN** | 168.1† | 146.9† | 161.8† | 158.9 s, −14.5 % | −8.3 % |
| AMG + abort, from start, + **linear-solve abort** | hold-out (no SPE11A), **UNSEEN** | 159.8 | – | – | 159.8 s, −14.0 % | −7.9 % |
| abort alone, from start | main, SEEN | 160.0† | 164.9† | 156.7† | 160.5 s, −13.6 % | −11.7 % |
| abort alone, waits | main, SEEN | 154.6† | 166.6† | 167.8† | 163.0 s, −12.3 % | −11.5 % |
| abort alone, waits | hold-out (no SPE11A), **UNSEEN** | 163.7† | 167.8† | 164.7† | 165.4 s, −11.0 % | −10.4 % |
| abort alone, from start | hold-out (no SPE11A), **UNSEEN** | 171.8† | 177.0† | 168.2† | 172.3 s, −7.3 % | −9.0 % |
| **linear-solve abort** alone | hold-out (no SPE11A), **UNSEEN** | 173.6 | 177.0 | 173.4 | 174.7 s, −6.0 % | −5.1 % |
| **linear-solve abort** alone | main, SEEN | 174.0 | 177.5 | 176.6 | 176.0 s, −5.3 % | −4.4 % |
| Flow's default (its runs) | – | 185.4 | 186.3 | – | 185.8 s | 10463 |

### SPE11B: training deck

Flow's default: 185.1 s (mean of 2 runs, 183.6 to 186.6 s), Newton 3686, 129 linear-solver failures. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, from start, + **linear-solve abort** | hold-out (no SPE11B), **UNSEEN** | 174.4 | – | – | 174.4 s, −5.8 % | −2.8 % |
| AMG + abort, waits | hold-out (no SPE11B), **UNSEEN** | 176.3 | 174.2 | 173.4 | 174.6 s, −5.7 % | −2.5 % |
| AMG + abort, from start | main, SEEN | 175.4 | 173.8 | 177.1 | 175.4 s, −5.2 % | −2.1 % |
| **linear-solve abort** alone | hold-out (no SPE11B), **UNSEEN** | 180.5 | 178.7 | 174.1 | 177.8 s, −3.9 % | −1.6 % |
| **linear-solve abort** alone | main, SEEN | 182.2 | 177.9 | 180.8 | 180.3 s, −2.6 % | −0.7 % |
| AMG + abort, from start, + **linear-solve abort** | main, SEEN | 181.6 | – | – | 181.6 s, −1.9 % | −1.7 % |
| AMG + abort, from start | hold-out (no SPE11B), **UNSEEN** | 178.3 | 177.3 | 189.4 | 181.7 s, −1.8 % | −2.5 % |
| abort alone, waits | hold-out (no SPE11B), **UNSEEN** | 186.1† | 183.6† | 179.5† | 183.1 s, −1.1 % | −2.4 % |
| AMG + abort, waits | main, SEEN | 178.2 | 181.6 | 193.9 | 184.6 s, −0.3 % | −0.2 % |
| Flow's default (its runs) | – | 183.6 | 186.6 | – | 185.1 s | 3686 |
| abort alone, waits | main, SEEN | 191.3† | 177.9† | 188.6† | 185.9 s, +0.5 % | −1.4 % |
| abort alone, from start | hold-out (no SPE11B), **UNSEEN** | 176.0† | 192.0† | 193.4† | 187.1 s, +1.1 % | −2.4 % |
| abort alone, from start | main, SEEN | 190.8† | 184.6† | 186.0† | 187.1 s, +1.1 % | −0.3 % |

### Smeaheia: training deck

Flow's default: 65.1 s (mean of 2 runs, 63.2 to 66.9 s), Newton 1329, 0 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | main, SEEN | 61.4 | 63.9 | 60.6 | 62.0 s, −4.8 % | +0.0 % |
| abort alone, from start, 9-deck model | 9-deck abort model without Smeaheia's log run (its older sweep is in), SEEN | 66.7 | 63.9 | 60.1 | 63.6 s, −2.3 % | +1.4 % |
| AMG + abort, from start | main, SEEN | 63.6 | 65.8 | 62.4 | 64.0 s, −1.7 % | +4.5 % |
| Flow's default (its runs) | – | 66.9 | 63.2 | – | 65.1 s | 1329 |
| abort alone, from start, 10-deck model | 10-deck abort model, this deck SEEN | 68.6 | 66.9 | 63.5 | 66.3 s, +2.0 % | +1.1 % |
| abort alone, from start | main, SEEN | 63.1 | 68.5 | 68.7 | 66.7 s, +2.6 % | +4.5 % |

### SPE11A coarse grid (55x1x74 example deck, 5 h): new grid of a training case

Flow's default: 23.4 s (mean of 2 runs, 23.2 to 23.6 s), Newton 2858, 33 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | hold-out (no SPE11A), **UNSEEN** | 17.1 | 12.1 | 13.5 | 14.2 s, −39.2 % | −28.6 % |
| AMG + abort, from start | hold-out (no SPE11A), **UNSEEN** | 13.2 | 14.6 | 16.3 | 14.7 s, −37.2 % | −24.3 % |
| AMG + abort, waits | main (SPE11A in training), new grid | 15.7 | 13.9 | 20.8 | 16.8 s, −28.3 % | −20.3 % |
| Flow's default (its runs) | – | 23.6 | 23.2 | – | 23.4 s | 2858 |
| AMG + abort, from start | main (SPE11A in training), new grid | 16.4 | 45.5 | 33.4 | 31.8 s, +35.6 % | +28.0 % |

### SPE11A r1, 5 h (Cartesian 1 cm, uncapped capillary pressure): new grid of a training case

Flow's default: 175.0 s (mean of 2 runs, 173.7 to 176.3 s), Newton 14248, 493 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | main (SPE11A in training), new grid | 141.4 | exit 1 | 155.0 | 148.2 s, −15.3 % | −8.1 % |
| AMG + abort, from start | hold-out (no SPE11A), **UNSEEN** | 149.7 | 143.6 | 152.3 | 148.5 s, −15.1 % | −9.8 % |
| AMG + abort, waits | hold-out (no SPE11A), **UNSEEN** | 152.2 | 149.3 | 147.2 | 149.6 s, −14.5 % | −9.1 % |
| AMG + abort, from start | main (SPE11A in training), new grid | 139.2 | 143.1 | 168.5 | 150.3 s, −14.1 % | −8.7 % |
| Flow's default (its runs) | – | 173.7 | 176.3 | – | 175.0 s | 14248 |

### SPE11A Cartesian 1 cm, 5 h (training deck's tables): new grid of a training case

Flow's default: 165.2 s (mean of 2 runs, 162.1 to 168.4 s), Newton 13677, 336 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, from start | main (SPE11A in training), new grid | 126.7 | 124.0 | 137.4 | 129.4 s, −21.7 % | −13.4 % |
| AMG + abort, waits | main (SPE11A in training), new grid | 134.8 | 130.1 | 129.7 | 131.5 s, −20.4 % | −13.9 % |
| AMG + abort, from start | hold-out (no SPE11A), **UNSEEN** | 144.4 | 141.5 | 135.9 | 140.6 s, −14.9 % | −9.6 % |
| AMG + abort, waits | hold-out (no SPE11A), **UNSEEN** | 146.1 | 137.7 | 140.1 | 141.3 s, −14.5 % | −9.6 % |
| Flow's default (its runs) | – | 162.1 | 168.4 | – | 165.2 s | 13677 |

### SPE11B r2: new grid of a training case

Flow's default: 448.0 s (mean of 2 runs, 447.1 to 449.0 s), Newton 6638, 280 linear-solver failures. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | main (SPE11B in training), new grid | 407.0† | 424.5† | 416.7† | 416.1 s, −7.1 % | +0.3 % |
| AMG + abort, from start, + **linear-solve abort** | hold-out (no SPE11B), **UNSEEN** | 416.6 | – | – | 416.6 s, −7.0 % | −0.3 % |
| **linear-solve abort** alone | hold-out (no SPE11B), **UNSEEN** | 425.2 | 419.5 | 414.2 | 419.6 s, −6.3 % | +0.9 % |
| AMG + abort, from start | main (SPE11B in training), new grid | 421.9† | 426.6† | 415.6† | 421.4 s, −5.9 % | +0.1 % |
| AMG + abort, from start, + **linear-solve abort** | main (SPE11B in training), new grid | 421.7 | – | – | 421.7 s, −5.9 % | +1.9 % |
| AMG + abort, waits | hold-out (no SPE11B), **UNSEEN** | 429.9† | 438.3† | 410.7† | 426.3 s, −4.8 % | +0.2 % |
| **linear-solve abort** alone | main (SPE11B in training), new grid | 414.9 | 453.5 | 432.7 | 433.7 s, −3.2 % | +1.6 % |
| AMG + abort, from start | hold-out (no SPE11B), **UNSEEN** | 439.8† | 425.6† | 437.1† | 434.2 s, −3.1 % | +0.1 % |
| Flow's default (its runs) | – | 449.0 | 447.1 | – | 448.0 s | 6638 |

### SPE11B r3 (convective): new grid of a training case

Flow's default: 391.0 s (mean of 2 runs, 389.3 to 392.6 s), Newton 5191, 28 linear-solver failures. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| Flow's default (its runs) | – | 392.6 | 389.3 | – | 391.0 s | 5191 |
| AMG + abort, from start | hold-out (no SPE11B), **UNSEEN** | 400.9† | 406.3† | 403.2† | 403.4 s, +3.2 % | +1.2 % |
| AMG + abort, waits | hold-out (no SPE11B), **UNSEEN** | 416.3† | 402.6† | 394.2† | 404.4 s, +3.4 % | +2.1 % |
| **linear-solve abort** alone | hold-out (no SPE11B), **UNSEEN** | 406.0 | – | – | 406.0 s, +3.8 % | +2.2 % |
| AMG + abort, from start | main (SPE11B in training), new grid | 417.1† | 399.7† | 410.9† | 409.2 s, +4.7 % | +2.1 % |
| **linear-solve abort** alone | main (SPE11B in training), new grid | 410.2 | – | – | 410.2 s, +4.9 % | +1.7 % |
| AMG + abort, waits | main (SPE11B in training), new grid | 412.2† | 400.5† | 418.3† | 410.4 s, +5.0 % | +2.0 % |

### SPE11B full_cp3 (5 m grid, 376,768 cells), cut at year 50 = end of injection: new grid of a training case

Flow's default: 1319.0 s (one run), Newton 6528, 427 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, from start | main (SPE11B in training), new grid | 1208.6 | – | – | 1208.6 s, −8.4 % | −2.5 % |
| AMG alone | main (SPE11B in training), new grid | 1222.1 | – | – | 1222.1 s, −7.3 % | −4.5 % |
| AMG alone | hold-out (no SPE11B), **UNSEEN** | 1229.8 | – | – | 1229.8 s, −6.8 % | −5.0 % |
| abort alone, from start | hold-out (no SPE11B), **UNSEEN** | 1272.9 | – | – | 1272.9 s, −3.5 % | −0.4 % |
| AMG + abort, from start | hold-out (no SPE11B), **UNSEEN** | 1277.2 | – | – | 1277.2 s, −3.2 % | −1.1 % |
| abort alone, from start | main (SPE11B in training), new grid | 1294.6 | – | – | 1294.6 s, −1.8 % | +3.3 % |
| Flow's default (its runs) | – | 1319.0 | – | – | 1319.0 s | 6528 |

### Norne MSW: deck in no training set

Flow's default: 57.2 s (mean of 2 runs, 56.3 to 58.1 s), Newton 1545, 1 linear-solver failure. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, from start | main, **UNSEEN** deck | 59.9 | 51.3 | 46.7 | 52.6 s, −8.0 % | −6.9 % |
| abort alone, from start | main, **UNSEEN** deck | 59.6† | 51.9† | 47.9† | 53.1 s, −7.1 % | −6.9 % |
| abort alone, from start, 9-deck model | 9-deck abort model, this deck left out, **UNSEEN** | 60.2 | 46.5 | 56.5 | 54.4 s, −4.9 % | −6.5 % |
| abort alone, from start, 10-deck model | 10-deck abort model, this deck SEEN | 61.8 | 53.7 | 52.7 | 56.1 s, −2.0 % | −4.6 % |
| AMG + abort, waits | main, **UNSEEN** deck | 58.3 | 55.8 | 55.5 | 56.5 s, −1.1 % | +2.8 % |
| Flow's default (its runs) | – | 56.3 | 58.1 | – | 57.2 s | 1545 |
| abort alone, waits | main, **UNSEEN** deck | 57.6† | 65.0† | 60.4† | 61.0 s, +6.6 % | +4.8 % |

### Statoil sector model: deck in no training set

Flow's default: 1008.4 s (one run), Newton 3668, 1 linear-solver failure. Rows ranked by mean wall; † = run before the memory fix.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, waits | main, **UNSEEN** deck | 1012.1† | 999.1† | 990.8† | 1000.7 s, −0.8 % | −0.0 % |
| Flow's default (its runs) | – | 1008.4 | – | – | 1008.4 s | 3668 |
| AMG + abort, from start | main, **UNSEEN** deck | 1075.0† | 1051.7† | 1103.7† | 1076.8 s, +6.8 % | +8.0 % |

### Sleipner: deck in no training set

Flow's default: 590.9 s (mean of 2 runs, 569.2 to 612.5 s), Newton 2133, 0 linear-solver failures. Rows ranked by mean wall.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Newton |
|---|---|---|---|---|---|---|
| AMG + abort, from start | main, **UNSEEN** deck | 563.3 | 560.8 | 559.7 | 561.3 s, −5.0 % | −2.3 % |
| AMG + abort, waits | main, **UNSEEN** deck | 561.9 | – | – | 561.9 s, −4.9 % | +0.0 % |
| Flow's default (its runs) | – | 612.5 | 569.2 | – | 590.9 s | 2133 |

## Runs set aside (not in the tables)

- `sleipner_extrap_p_s0_STOPPED`: stopped by hand 2026-12-04 (user: "no stop")
- `sleipner_ref3_s0`: accuracy reference (Flow's default with time steps of at most 3 days and no relaxed acceptance), stopped by hand at report step 43 of 171 as planned; only its restart steps 1-40 are used (reference_sleipner_20261204.txt)
