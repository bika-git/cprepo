# Main neural CPR models (OPM 2026.10 final)

These are the models to use, chosen on 2026-12-02 after the benchmark campaigns on the OPM 2026.10 final
release: the **neural AMG model with five inputs** together with the **neural abort model**. There are
three trained copies of each (different random seeds). Run all three and report all three.

All other models (older training sets, the seven-input layout, earlier hold-outs, the time-step policy)
stay in `../neural_models/`, described in its `INDEX.md`. The files here are byte-identical copies of the
files there with the same names.

In the repository this folder also holds earlier models (`amg_policy/`, `cost_policy/`, `abort_policy/`,
`cpr_policy_retrained.model`). They predate this set and are kept for reference; `amg_policy/README.md`
and `cost_policy/README.md` describe them.

## Files

| Folder | Files | Model |
|---|---|---|
| `amg/` | `5in_6deck_rel2_p1.model`, `_p2`, `_p3` | neural AMG model: picks the AMG prolongation damping (1.0, 1.3, 1.6) and coarsening target (1200, 600, 300) at each AMG rebuild |
| `abort/` | `cnv_6deck_rel2_s0.model`, `_s1`, `_s2` | neural abort model: decides when to give up on a time-step attempt early |
| `holdout/amg/`, `holdout/abort/` | `*_5deck_noSPE11A_rel2_*`, `*_5deck_noSPE11B_rel2_*` | the same models trained without SPE11A, or without SPE11B; only for the unseen-deck results below |

Each `.model` has a `.model.meta` beside it that holds its input layout; always copy the two together.
`md5.txt` lists the checksums.

## Inputs

Neural AMG model, layout `25 1 21 24 4`, read at every AMG rebuild:

| Slot | Input | Definition |
|---|---|---|
| 25 | time-step size | log10 of the current time step in days |
| 1 | step ratio | current step / previous step (divided by 10, capped at 1) |
| 21 | CNV level | log10 of Flow's CNV value of the state about to be solved, divided by its strict tolerance (largest over the equations) |
| 24 | CNV contraction | log10 of the CNV level now / at the previous Newton iteration (1 at iteration 0) |
| 4 | Newton iteration | Newton iteration index (divided by 20, capped at 1) |

All five are dimensionless and do not depend on the number of MPI ranks. The network predicts the cost of
each of the 9 settings relative to Flow's default (damping 1.0, target 1200); Flow switches only when the
cheapest setting is predicted to be more than 5 % cheaper.

Neural abort model: 14 inputs (names and order in the `.meta` file): the Newton iteration, the time-step
cut history (`after_chop`, `chop_streak`, `dt_change`), the linear-solver history (`prev_iters`,
`last_lin_its`, `max_lin_its`, `setup_age`, `rebuilt_now`) and the history of Flow's CNV residual
(`log_res`, `res_vs_start`, `res_step`, `res_vs_best`, `res_frac_up`). It is consulted before each linear
solve and gives up on the time-step attempt when its predicted probability that the attempt fails is
above the threshold (0.95).

## Training

- Training runs: AMG sweeps (9 settings x 3 passes) made with the release binary, for SPE11A and SPE11B
  (2026-11-30) and Norne, SPE9 and Drogon (2026-12-01); Smeaheia from an older sweep (6 settings; no
  release sweep exists). The abort model also uses 24 Flow-default runs each of Norne and SPE9 from the
  older code base.
- Hold-outs: the same lists without every SPE11A run, or without every SPE11B run.
- The training scripts and their logs are kept with the benchmark campaigns under `tmp/`, which is not
  part of the repository: `tmp/retrain_rel2_20261201/train.sh` (main models),
  `tmp/retrain_rel2_noSPE11A_20261202/train.sh` and `tmp/retrain_rel2_noSPE11B_20261202/train.sh`
  (hold-outs). The commands they run are the two below.
- Neural AMG model: `train_cpr_amg_policy.py --features 25,1,21,24,4 --relative --newton-cost --standardise
  --sample-every 0`; each pack is 3 seeds x 5 networks (hidden 32, depth 2): pack 1 seeds 42, 100, 200;
  pack 2 seeds 300, 400, 500; pack 3 seeds 600, 700, 800.
- Neural abort model: `train_abort_policy.py --residual cnv --hidden 16 --epochs 60 --flow-guards`,
  seeds 0, 1, 2.
- Single-threaded BLAS; the training is deterministic.

## Running in Flow

Use a Flow built from `opm-simulators` branch `neural-cpr-cnv-2026.10` (OPM 2026.10 final plus the neural
CPR commits). All results below come from the frozen binary `build/opm-simulators/bin/flow_rel_20261130`
(md5 `976ce29a1f74a8ba7717cf834f318995`).

```bash
# pair i = AMG model p{i} with abort model s{i-1}
export OPM_NEURAL_CPR_WEIGHTS=models/amg/5in_6deck_rel2_p1.model
export OPM_NEURAL_CPR_ACTIONS=amg
export OPM_NEURAL_CPR_MIN_GAIN=0.05
export OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1
export OPM_CPR_ABORT_MODEL=models/abort/cnv_6deck_rel2_s0.model
export OPM_CPR_ABORT_THRESHOLD=0.95
export OMP_NUM_THREADS=2
mpirun -np 32 --bind-to none build/opm-simulators/bin/flow_rel_20261130 \
    --cpr-reuse-setup=4 --cpr-reuse-interval=30 --threads-per-process=2 --output-dir=OUT CASE.DATA
```

- The input layout is read from the `.meta` file.
- `OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1` keeps the AMG model at Flow's defaults until the run's first
  linear-solver failure (give-ups of the abort model do not count). Without it the AMG model acts from
  the first step and slows some decks without failures.
- For Flow's default, set `OPM_NEURAL_CPR_DISABLE=1`; with no weights set, Flow falls back to a
  rule-based policy, not to its default.

## Results

OPM 2026.10 final, 32 MPI ranks x 2 threads, `--bind-to none`, quiet machine. Wall = setup + simulation
time, mean over the three models (one or two runs each), against the mean of the quiet runs of Flow's
default on the same binary. Newton and linear = change in total iterations.

*Seen* = the deck was in the training data. *Unseen* = the hold-out models (SPE11A, SPE11B), or a deck
that is in no training set.

| Deck | Seen? | Flow's default | AMG + abort | AMG alone |
|---|---|---|---|---|
| SPE11A | seen | 191.4 s | 120.8 s (-36.9 %); Newton -27.2 %, linear -33.3 % | 135.7 s (-29.1 %) |
| SPE11A | unseen | 191.4 s | 155.6 s (-18.7 %); Newton -8.3 %, linear -9.3 % | 166.0 s (-13.2 %) |
| SPE11B | seen | 196.0 s | 179.3 s (-8.5 %); Newton -2.1 %, linear -8.0 % | 193.5 s (-1.2 %) |
| SPE11B | unseen | 196.0 s | 179.7 s (-8.3 %); Newton -2.5 %, linear -7.7 % | 184.6 s (-5.8 %) |
| Norne MSW | unseen | 60.2 s | 57.3 s (-4.8 %)* | 61.2 s (+1.7 %) |
| SPE10 model 1 | unseen | 17.6 s | same counts as default* | same as default |
| Sleipner | unseen | 848.9 s | Newton -2.3 %*; wall not measurable | same as default |
| Norne | seen | 66.6 s | same counts as default* | same as default |
| SPE9 | seen | 3.8 s | same counts as default* | same as default |
| Drogon | seen | 18.1 s | same counts as default* | same as default |
| Smeaheia | seen (older sweep) | 68.8 s | 75.0 s (+9.1 %); Newton +4.5 %* | same as default |

- \* Measured with the abort model alone. On these decks the pair runs exactly as the abort model alone:
  no linear-solver failure occurs in those runs, so the AMG model keeps Flow's defaults throughout.
- "Same as default": Flow's default run has no linear-solver failure on these decks, so the AMG model
  never acts (checked with the seven-input model on all of them).
- Sleipner: two runs doing identical work took 849 s and 1014 s, so its wall difference cannot be measured.
- Reference: the best fixed AMG setting in SPE11A's own sweep (damping 1.6, target 600) takes 129.0 s
  (-32.5 %). It needs a sweep of that deck, and the same setting costs +9 % on Norne and +12 % on Drogon.

Clear gains need a deck where the linear solver fails often (the SPE11 cases). On an unseen SPE11-type
deck the AMG model keeps less than half of its seen gain; the abort model carries over better.
