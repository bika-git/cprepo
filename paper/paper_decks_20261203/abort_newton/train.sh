# 2026-12-03 ~23:55, option 1 (user: "start now 2 then 1"): neural abort model trained with the four
# paper-deck logging runs (Flow's default + OPM_CPR_SWEEP_LOG) added to the six-deck release list.
# Same recipe as models/abort/cnv_6deck_rel2_s0 (train_abort_policy.py --residual cnv --hidden 16
# --epochs 60 --flow-guards, seed 0).  cnv_10deck_s0 = all four added (seen);
# cnv_9deck_no<deck>_s0 = the deck left out (held out).
run cnv_10deck_s0 $(cat log_dbgs.txt)
run cnv_9deck_nonorne_msw_s0 $(grep -v /norne_msw_log_s0/ log_dbgs.txt)
run cnv_9deck_nosmeaheia_s0 $(grep -v /smeaheia_log_s0/ log_dbgs.txt)
run cnv_9deck_nosleipner_s0 $(grep -v /sleipner_log_s0/ log_dbgs.txt)
run cnv_9deck_nostatoil_sector_s0 $(grep -v /statoil_sector_log_s0/ log_dbgs.txt)
# seeds 1 and 2 of cnv_10deck and of the hold-outs of smeaheia and norne_msw (same commands, --seed 1 / 2)
