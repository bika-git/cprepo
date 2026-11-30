# Neural CPR models

The models in use, collected 2026-11-30. Each `.model` has its `.model.meta` (input layout; for abort models the residual) beside it; always copy the two together. Point `OPM_NEURAL_CPR_WEIGHTS` / `OPM_CPR_ABORT_MODEL` / `OPM_TIMESTEP_MODEL` at the `.model` file. New models go here.

Training runs: *old release* = 2remove sweeps of 12-15 Nov (OPM release base 06490c0b7); *master* = 4masterremove sweeps/runs of 23-27 Nov. Neither is the OPM 2026.10 final release.

## Main models (the recommended set, as of 2026-11-30)

| Use | Files | Flow settings |
|---|---|---|
| neural AMG model (picks AMG damping and coarsening target at each AMG rebuild) | `amg/arm1_6deck_p1.model`, `_p2`, `_p3` | `OPM_NEURAL_CPR_WEIGHTS=<file> OPM_NEURAL_CPR_ACTIONS=amg OPM_NEURAL_CPR_MIN_GAIN=0.05 OPM_NEURAL_CPR_AMG_AFTER_FAILURE=1` |
| neural abort model (decides when to give up on a time-step attempt early) | `abort/cnv_6deck_s0.model`, `_s1`, `_s2` | `OPM_CPR_ABORT_MODEL=<file> OPM_CPR_ABORT_THRESHOLD=0.95` |

Why these: arm 1 beat the five-input layout on SPE11A (release, no overlap of the three packs); the six-deck abort model beat the three-deck one on the unseen decks tested; the rule keeps the AMG gains on SPE11A/SPE11B and removes its losses on decks without linear-solver failures. Run three models of each and report all three. SPE11B in their training data comes from OPM master runs; a release retrain may replace them.

Everything else below is kept for reference and reproduction (three-deck, five-input, hold-out, committed and time-step models).

## All models

| File | Model | Inputs (feature slots) | Residual | Trained on | Recipe / notes | md5 |
|---|---|---|---|---|---|---|
| `amg/arm1_6deck_p1.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 1 | `7e8fa88f0129` |
| `amg/arm1_6deck_p2.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 2 | `7a10ca876ee1` |
| `amg/arm1_6deck_p3.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 3 | `bbdc18230448` |
| `amg/5in_6deck_p1.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 1 | `5134f670febb` |
| `amg/5in_6deck_p2.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 2 | `44955348615b` |
| `amg/5in_6deck_p3.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 3 | `01a787067b28` |
| `amg/arm1_3deck_p1.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9 (old release) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 1 (arms pack_s0 / arm1_p2 / arm1_p3) | `ca50d9d91a06` |
| `amg/arm1_3deck_p2.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9 (old release) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 2 (arms pack_s0 / arm1_p2 / arm1_p3) | `9bda97600d5b` |
| `amg/arm1_3deck_p3.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE11A, SPE9 (old release) | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 3 (arms pack_s0 / arm1_p2 / arm1_p3) | `3270a39d9b83` |
| `amg/holdout/arm1_5deck_noSPE11A_p1.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 1 | `192daf15ae14` |
| `amg/holdout/arm1_5deck_noSPE11A_p2.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 2 | `ce0c0ca36b58` |
| `amg/holdout/arm1_5deck_noSPE11A_p3.model` | neural AMG model, arm 1 | 25 1 21 24 4 19 7 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 3 | `dc132db9bdba` |
| `amg/holdout/5in_5deck_noSPE11A_p1.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 1 | `dcb1ac7edddd` |
| `amg/holdout/5in_5deck_noSPE11A_p2.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 2 | `f6daa2e6afe5` |
| `amg/holdout/5in_5deck_noSPE11A_p3.model` | neural AMG model, five inputs | 25 1 21 24 4 |  | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_cpr_amg_policy.py --relative --newton-cost --standardise --sample-every 0, hidden 32, depth 2, 5 members x 3 seeds; pack 3 | `77f30c268ae9` |
| `amg/committed_7in_4d2e7cb4c.model` | neural AMG model, committed 7 inputs | (by input count) |  | Norne, SPE11A, SPE9 (old release) | the model committed in 4d2e7cb4c; no .meta (layout by input count 0,1,20,3,4,19,7) | `a85457580837` |
| `abort/cnv_6deck_s0.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 0 | `615e49deeb9a` |
| `abort/cnv_6deck_s1.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 1 | `c149ec45fda6` |
| `abort/cnv_6deck_s2.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9, Drogon, Smeaheia (old release) + SPE11B (master) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 2 | `04f0de63ac3b` |
| `abort/cnv_3deck_s0.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9 (old release) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 0 (arm abort_cnv_s0) | `789b831cf250` |
| `abort/cnv_3deck_s1.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9 (old release) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 1 (arm abort_cnv_s1) | `ab99693c1c2b` |
| `abort/cnv_3deck_s2.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE11A, SPE9 (old release) | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 2 | `8e0cfff2fea4` |
| `abort/holdout/cnv_5deck_noSPE11A_s0.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 0 | `e536a2bcd32c` |
| `abort/holdout/cnv_5deck_noSPE11A_s1.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 1 | `fd20100f8759` |
| `abort/holdout/cnv_5deck_noSPE11A_s2.model` | neural abort model, CNV | 0 1 2 3 4 5 6 7 8 9 10 11 12 13 | cnv | Norne, SPE9, Drogon, Smeaheia (old release) + SPE11B (master); SPE11A held out | train_abort_policy.py --residual cnv, 14 inputs, hidden 16, 60 epochs; seed 2 | `0cb928583ad8` |
| `abort/committed_l2.model` | neural abort model, 2-norm | (by input count) |  | Norne, SPE11A, SPE9 (old release) | the abort model of the 23 Nov benchmarks; no .meta (2-norm residual, all 14 inputs) | `ed80d8498a77` |
| `timestep/old3_spe11a.model` | neural time-step policy, 3 inputs | (by input count) |  | SPE11A (old release sweeps) | train_timestep_policy.py; arm ts_old | `c621d0b10722` |
| `timestep/cnv5_spe11ab_master_ens8.model` | neural time-step policy, CNV inputs | (by input count) |  | SPE11A, SPE11B (master runs) | train_timestep_policy.py, 8-member ensemble; arm ts_new | `f01e0e6657d6` |
