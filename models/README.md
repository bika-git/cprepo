# The neural models of the table

56 model files, each with a `.meta` file beside it that tells Flow the model's inputs. `md5.txt` lists the
checksum of all 112 files; `python3 train/check_models.py models` checks them.

## Model sets

Five training decks: Norne, SPE9, SPE11A, SPE11B, Smeaheia.

| Set | Trained on |
|---|---|
| `all5` | all five training decks |
| `noNORNE`, `noSPE9`, `noSPE11A`, `noSPE11B`, `noSMEAHEIA` | four of them: the named deck is left out |

A training deck is run twice: with `all5` (the deck is **seen**) and with its own `no<DECK>` set (the deck is
**unseen**). SPE10 MOD01-01, Norne MSW and Sleipner are in no training set, and so is any deck of your own:
with `all5` they are unseen decks.

## The files

| File | What it is | Count |
|---|---|---|
| `amg/5in_lodo_<set>_p1.model`, `_p2`, `_p3` | **neural AMG model**: at each rebuild of the CPR preconditioner it picks the prolongation damping (1.0, 1.3 or 1.6) and the coarsening target (1200, 600 or 300) of the pressure AMG. Five inputs. `p1`, `p2`, `p3` are the table's seeds 0, 1, 2; each file holds the networks of three training seeds (42/100/200, 300/400/500, 600/700/800) and returns the mean of their outputs. | 6 sets x 3 = 18 |
| `abort/cnv_lodo_<set>_s0.model`, `_s1`, `_s2` | **neural abort model**: during a time-step attempt it says how likely the attempt is to be cut; above 0.95 Flow gives up at once and cuts the time step. 14 inputs. Seeds 0, 1, 2. | 6 sets x 3 = 18 |
| `abort/cnv_lodo_<set>_unanimous.model` | **three-of-three neural abort model**: the three abort seed models of the set in one file, which returns the lowest of their three outputs, so Flow gives up only when all three agree. Nothing is trained: the seeds' weights are copied. | 6 |
| `amg/learned_reliability_<set>.model` | **neural AMG model with a learned fallback** ("Neural choice" in the table): the Seed 0 neural AMG model of the set, weights unchanged, with three more inputs that say whether the linear system looks like one of the training decks. On a familiar system it answers as the Seed 0 model; on an unfamiliar one it picks between a fixed setting (damping 1.3, target 1200) and Flow's default setting. Sets `all5`, `noSPE11A`, `noSPE11B` only. | 3 |
| `amg/learned_reliability_default_fallback_<set>.model` | **neural AMG model with the fallback to Flow default only** ("Neural choice (Fallback to Flow default only)" in the table): `learned_reliability_<set>` with the fixed setting taken out of its last layer. On a familiar system it answers as the Seed 0 model, as `learned_reliability_<set>` does; on an unfamiliar one it always takes Flow's default setting. Nothing is trained. Sets `all5`, `noSPE11A`, `noSPE11B` only. | 3 |
| `abort/cnv_lodo_<set>_majority.model` | **two-of-three neural abort model** (SPE11 tables): the three abort seed models of the set in one file, which returns the median of their three outputs, so Flow gives up when at least two agree. Nothing is trained. | 6 |
| `amg/fixed_pd1.3_ct1200.model`, `amg/fixed_pd1.6_ct600.model` | **fixed AMG setting as a model file** (SPE11 tables): recommends damping 1.3 / target 1200 (the fixed setting of Neural choice's fallback) or 1.6 / 600 at every rebuild, whatever the solver's state; Flow takes its default setting after a failed linear solve, as with the neural AMG models. Nothing is trained. | 2 |

## The arms of the table

| Arm (`bench/run_one.sh`) | Column | Neural AMG model | Neural abort model |
|---|---|---|---|
| `default` | Flow's default | none: the neural code is switched off | none |
| `amg <set> <seed>` | AMG alone | `amg/5in_lodo_<set>_p<seed + 1>` | none |
| `abort <set> <seed>` | abort alone | none | `abort/cnv_lodo_<set>_s<seed>` |
| `pure_neural <set>` | Pure neural | `amg/5in_lodo_<set>_p1` | `abort/cnv_lodo_<set>_unanimous` |
| `neural_choice <set>` | Neural choice | `amg/learned_reliability_<set>` | `abort/cnv_lodo_<set>_unanimous` |
| `neural_choice_default_fallback <set>` | Neural choice (Fallback to Flow default only) | `amg/learned_reliability_default_fallback_<set>` | `abort/cnv_lodo_<set>_unanimous` |

Every model acts from the first time step. Flow's settings for each arm are listed at the top of
`bench/run_one.sh`.

The SPE11A and SPE11B tables (`bench_spe11_tables.sh`) run these arms and eight more:

| Arm (`bench/run_one.sh`) | Row | Neural AMG model | Neural abort model |
|---|---|---|---|
| `amg_after_failure <set> <seed>` | AMG seed, waits for the first linear-solver failure | `amg/5in_lodo_<set>_p<seed + 1>` | none |
| `abort_after_failure <set> <seed>` | Abort seed, waits for the first linear-solver failure | none | `abort/cnv_lodo_<set>_s<seed>` |
| `abort_unanimous <set>` | Abort 3/3 | none | `abort/cnv_lodo_<set>_unanimous` |
| `abort_unanimous_after_failure <set>` | Abort 3/3, waits for the first linear-solver failure | none | `abort/cnv_lodo_<set>_unanimous` |
| `abort_majority <set>` | Abort 2 of 3 | none | `abort/cnv_lodo_<set>_majority` |
| `fixed_abort <setting> <set>` | Fixed 1.3/1200 or 1.6/600 + 3/3 abort | `amg/fixed_<setting>` | `abort/cnv_lodo_<set>_unanimous` |
| `fixed <setting>` | 1.3/1200 at every rebuild, through a model file | `amg/fixed_<setting>` | none |
| `plain <setting>` | Plain Flow, one AMG setting (`bench/linear_solver/<setting>.json`) | none: the neural code is switched off | none |

"Waits for the first linear-solver failure": the model acts only from the first failed linear solve of the
run on. `<setting>`: `pd<damping>_ct<target>`, e.g. `pd1.6_ct600`.

## Where they come from

`./tools/train_neural_cpr.sh` retrains all 56 from the recorded Flow runs in `train/data/` and compares the result
with `md5.txt`; `train/README.md` describes the data and the recipes. The models need Flow built from the
opm-simulators commit that `setup_bench_env.sh` pins (the neural code is part of that branch, not of
upstream OPM).
