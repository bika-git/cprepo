Neural abort inside the linear solve (2026-12-04 night, user: "try 2").

Idea: a linear solve that misses Flow's relaxed tolerance (0.01) at the iteration cap (20) is a failure: Flow throws
"Convergence failure for linear solver" and cuts the time step.  Such a solve still runs all 20 iterations first.
A small neural model watches the residual of the solve after every convergence check of BiCGSTAB (two per
iteration) and ends a solve it expects to fail.  Flow then cuts the step exactly as at the cap.  The cap, the
tolerances and the step control are unchanged.  A rightly ended solve leaves the run's path unchanged (same cut,
same retry); only a wrongly ended solve (one that would have been accepted) changes it.

Binary: ../../../build/opm-simulators/bin/flow_linabort_20261204 (md5 bd768af3e99b0a1639f5faafb8152851), built from
the release tree with the uncommitted changes in opm-simulators_uncommitted_20261204.diff plus the two new headers
copied here (LinearSolveMonitor.hpp, NeuralLinearAbortPolicy.hpp).  Switches (all unset = Flow's default):
  OPM_CPR_LINABORT_MODEL=<file>      the model (and <file>.meta with the input layout)
  OPM_CPR_LINABORT_THRESHOLD=0.99    failure probability above which a solve is ended
  OPM_CPR_LINABORT_MIN_CHECK=2       first convergence check at which the model may act (2 = one iteration)
  OPM_CPR_LINABORT_LOG=<file>        residual of every convergence check of every solve (rank 0)
Hook: the outer BiCGSTAB of the full system gets a scalar product that reports its norms (dot products pass
through, so an unended solve is bit for bit the solve without it); to end a solve it reports a zero norm, the Krylov
solver takes its ordinary exit, and ISTLSolver reports the failure with the true reduction.

Runs (arms in ../run_models.sh, all 32 ranks x 2 threads):
  linlog      old binary, Flow's default with --linear-solver-verbosity=2 (residuals in flow.log)
  laoff       new binary, switches unset;  lalog = new binary, residual log only (both must repeat the default)
  la          Flow's default + the model;  pair_lalog / pair_la / pair_sw_la = neural AMG + abort pair + log / model
  models/<tag>_s<seed>.model: all = every logged deck, noSPE11A / noSPE11B = hold-outs ("unseen" arms)

Scripts:
  parse_linlog.py     first parser of linlog runs (counts only)
  linabort_lib.py     data (both log formats + DBG attempts), inputs (same as NeuralLinearAbortPolicy::features),
                      training, export, replay of a stopping rule on logged solves
  study_linabort.py   offline: plain rule against the neural model, deck unseen and seen, by threshold
  train_linabort.py   train and export models, replay on every run given
  linlog_chain.sh, la_chain.sh   run chains (each run under the other session's flow.lock)

Checks so far: spe11b linlog and lalog, spe11a linlog: Newton, linear iterations and failures identical to Flow's
default (3686 / 23577 / 129 on SPE11B; 10463 / 60418 on SPE11A).

Offline (strict labels: only solves that fail themselves are positives; 3 model seeds; threshold 0.99):
  SPE11B unseen: ends 349 of 387 failing solves, saves 36.9 % of their Krylov work (3.9 % of all), no wrong stop
  SPE11A unseen: ends 538 of 693, saves 26.5 % of their work (1.9 % of all), no wrong stop
  Seen: SPE11B 44.5 % (4.7 % of all), SPE11A 30.5 % (2.2 % of all).  Threshold 0.9: SPE11B unseen 55.5 %, 2 wrong
  stops over 3 seeds.  A plain rule (residual above 30x its start from the second check) saves 76.5 % on SPE11B
  with 3 wrong stops but 40 % on SPE11A with 38 wrong stops.
  Failing solves' Krylov work is about 5 % of SPE11B's simulation time, so the expected wall gain alone is about
  2-3 % on SPE11B and 1-2 % on SPE11A (below the wall noise of one run; the Krylov counts are exact).

Flow results (2026-12-05 00:45; threshold 0.9; wall = setup + simulation; reference = Flow's default runs r1, r2 and
lalog, which repeat the same work: SPE11A 187.0 s (185.4-189.2), SPE11B 184.4 s (183.1-186.6)):
  SPE11A  linear abort alone, seen    176.0 s (174.0-177.5), -5.9 %; Newton 10000 (-4.4 %), 165 solves ended per run
          linear abort alone, UNSEEN  174.7 s (173.4-177.0), -6.6 %; Newton 9930
          pair (3 seeds) seen -33.6 %, unseen -15.0 %; pair + linear abort seed 0: seen same path as the pair
          (6 solves ended, -50 linear iterations), unseen path differs only at attempt 1325 of 1332: no gain
  SPE11B  linear abort alone, seen    180.3 s (177.9-182.2), -2.2 %; linear iterations -7.8 to -8.8 %, ~103 ended
          linear abort alone, UNSEEN  177.8 s (174.1-180.5), -3.6 %; linear iterations -7.5 to -8.7 %
          pair (3 seeds) seen -4.9 %, unseen -1.5 %; pair + linear abort seed 0: +3.1 % / -2.2 % against the pair
          of the same seed (inside the pair's spread)
  Accuracy against Flow's default (../accuracy.py): within the pair's range (SPE11A totals <= 0.006 %, plume
  size 0.21-0.31 %; SPE11B totals <= 0.65 %, plume 0.41-0.62 %, largest cell pressure 1.1-2.7 %).
  The path leaves the default's where the model ends an accepted solve in an attempt that fails later anyway
  (SPE11A: day 0, after 7 rows instead of 21); the retry then starts with other stale dispersion velocities
  (../failure_anatomy_20261204, FLOW_DISPERSION_RETRY_DEFECT.md).  On SPE11A that early give-up is most of the gain.
  SPE11B r2 (new grid for every model; default 447.1 / 449.0 s, Newton 6638, linear 44563, 280 linear failures), seed 0:
          linear abort alone, SPE11B in training  414.9 s, -7.4 %; Krylov time -10.8 %, 185 solves ended
          linear abort alone, hold-out (no SPE11B) 425.2 s, -5.1 %; 247 ended
          pair (3 seeds) -5.9 % / -3.1 %; pair + linear abort 421.7 s (pair s0 421.9 s: no gain) / 416.6 s (pair s0
          unseen 439.8 s, the slowest of its three seeds 425.6-439.8)
          accuracy: totals <= 0.055 %, plume size 0.40-0.86 % (pair 0.034-0.063 %, 0.88 %); single-cell maxima higher
          in one run each: gas saturation 0.56 (seen; pair 0.35-0.39), pressure 4.5 % (hold-out; pair 2.3-2.5 %)

Final (2026-12-05 01:56), full tables in SUMMARY.md (summarize_la.py, direct_saving.py):
  linear abort alone, mean of 3 seeds:  SPE11A -5.9 % seen / -6.6 % unseen;  SPE11B -2.2 % / -3.6 %;
                                        SPE11B r2 -3.2 % (414.9-453.5 s) / -6.3 % (414.2-425.2 s);  r3 (1 seed) +4.9 % / +3.8 %
  pair (3 seeds) on the same decks:     -33.6 / -15.0;  -4.9 / -1.5;  -5.9 / -3.1;  +4.7 / +3.2
  pair + linear abort (1 seed):         no consistent gain over the pair of the same seed
  Split of each run's change: the ended solves save 1-3 % directly (SPE11A 0.9-1.3 %, SPE11B 1.9-2.8 %, r2 1.6-2.4 %,
  r3 0.4 %); the rest comes from the different path after the first early stop: consistent on SPE11A (-4 to -6 %, the
  early give-up of the 20-iteration attempt at day 0), a lottery on the SPE11B family (-6 to +5 %; r2 seed 1 had 320
  linear failures, seed 0 258, the default 280).  The model seeds take nearly the same paths (SPE11A seen: identical),
  so the seed spread understates that lottery; the pair's SPE11B-family numbers carry the same kind of noise.
