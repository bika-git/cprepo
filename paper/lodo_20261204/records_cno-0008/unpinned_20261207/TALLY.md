# Leave-one-deck-out campaign: wall-time tally, updated 2026-12-08 05:39:23

**Running:** no Flow run at the moment of this update; last queue line: `sleipner_pair_norule_s2_all5           exit 0   Newton   2161  linear    1039  setup  50.64  sim   536.13  give-ups   23  AMG changed   69/73    failed: linear    0 Newton    3    procs 32  solves ended 0`.
**Runs finished:** 207 of 207.

Neural models: AMG model (five inputs; with its rule it acts only after the run's first linear-solver failure), abort model, linear-solve abort model (threshold 0.9; added 7 Dec, `train_linabort.sh`). Model sets: `all5` = trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia; `noX` = the same without deck X. Norne MSW, both SPE10 decks and Sleipner are in no training set of any of the three models. Seed i = AMG pack p(i+1) + abort seed s(i) + linear-solve abort seed s(i).

Arms (the nine of `bench_neural_cpr.sh`): `amg` = AMG alone; `amg_norule` = AMG without the rule; `abort` = abort, from the first step; `abort_sw` = abort, waits for the 1st linear failure; `pair` = AMG + abort, abort from the first step; `pair_sw` = AMG + abort, abort waits for the 1st linear failure; `pair_norule` = AMG without the rule + abort from the first step; `la` = linear-solve abort; `pair_la` = AMG + abort (from the first step) + linear-solve abort. On decks whose Flow default has no linear-solver failure (SPE9, SPE10 MOD01-01, Norne, Smeaheia, Sleipner) `amg`, `abort_sw` and `pair_sw` repeat Flow's default by construction and `abort` repeats `pair`, so they are not run there.

Launch: mpirun --bind-to none (not pinned). Wall = setup + simulation, 32 ranks. Wall swings by a few per cent between identical runs (SPE11B: 4.8 s RMS); Newton and linear counts are exact. Changes are against Flow's default of the same deck (the mean of its default runs; Sleipner in the campaign of 4 Dec: the paper campaign's default runs).

## Overview: change of the mean wall over the finished seeds (of the Newton iterations)

"=" = same iterations as the default, the models never acted (wall difference = noise). "n/3" = seeds finished. Bold = the quickest of the row.

| Deck | Models | Flow's default | AMG alone | AMG no rule | abort alone, from start | abort alone, waits | AMG + abort, from start | AMG + abort, waits | AMG no rule + abort | linear-solve abort alone | AMG + abort + linear-solve abort |
|---|---|---|---|---|---|---|---|---|---|---|---|
| SPE9 | noSPE9: trained without SPE9: **UNSEEN** | 3.5 s, Newton 234 | = default by construction | −0.3 % (+0.1 %) | = AMG + abort, from start | = default by construction | = | = default by construction | **−7.9 % (+0.1 %)** | – | – |
| SPE9 | all5: trained with SPE9: SEEN | 3.5 s, Newton 234 | = default by construction | **−15.3 % (+0.0 %)** | = AMG + abort, from start | = default by construction | = | = default by construction | −11.9 % (+0.0 %) | – | – |
| SPE10 MOD01-01 | all5: deck in no training set: **UNSEEN** | 17.5 s, Newton 2,012 | = default by construction | −6.5 % (+1.6 %) | = AMG + abort, from start | = default by construction | = | = default by construction | **−9.6 % (+1.6 %)** | – | – |
| Norne MSW | all5: deck in no training set: **UNSEEN** | 57.8 s, Newton 1,545 | +1.4 % (+3.7 %) | −10.6 % (−5.3 %) | −15.6 % (−14.0 %) | +4.2 % (+4.8 %) | −13.5 % (−14.0 %) | +2.8 % (+2.7 %) | **−21.2 % (−18.3 %)** | – | – |
| Norne | noNORNE: trained without Norne: **UNSEEN** | **59.5 s, Newton 1,327** | = default by construction | +1.7 % (+7.5 %) | = AMG + abort, from start | = default by construction | = | = default by construction | +5.4 % (+7.5 %) | – | – |
| Norne | all5: trained with Norne: SEEN | 59.5 s, Newton 1,327 | = default by construction | −0.1 % (+5.1 %) | = AMG + abort, from start | = default by construction | = | = default by construction | **−3.0 % (+5.1 %)** | – | – |
| Smeaheia | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 67.4 s, Newton 1,329 | = default by construction | +3.2 % (+14.4 %) | = AMG + abort, from start | = default by construction | **−8.9 % (+0.9 %)** | = default by construction | +4.4 % (+13.1 %) | – | – |
| Smeaheia | all5: trained with Smeaheia: SEEN | 67.4 s, Newton 1,329 | = default by construction | **−6.1 % (+1.4 %)** | = AMG + abort, from start | = default by construction | −4.5 % (+2.4 %) | = default by construction | −4.0 % (+0.9 %) | – | – |
| SPE11A | noSPE11A: trained without SPE11A: **UNSEEN** | 186.0 s, Newton 10,463 | −13.4 % (−6.7 %) | −9.7 % (−3.1 %) | −13.6 % (−10.9 %) | −13.5 % (−10.2 %) | −16.8 % (−10.2 %) | **−17.1 % (−10.0 %)** | −16.9 % (−9.3 %) | – | – |
| SPE11A | all5: trained with SPE11A: SEEN | 186.0 s, Newton 10,463 | −29.8 % (−23.2 %) | −28.1 % (−21.6 %) | −16.7 % (−13.0 %) | −16.9 % (−13.4 %) | −36.5 % (−28.0 %) | **−38.0 % (−29.9 %)** | −36.6 % (−29.7 %) | – | – |
| SPE10 MOD02-01 | all5: deck in no training set: **UNSEEN** | 187.9 s, Newton 313 | **−2.6 % (+0.6 %)** | +1.9 % (+3.3 %) | −1.1 % (+0.3 %) | = | −0.1 % (+0.1 %) | +0.2 % (+0.6 %) | −2.0 % (+2.1 %) | – | – |
| SPE11B | noSPE11B: trained without SPE11B: **UNSEEN** | 182.5 s, Newton 3,686 | −1.6 % (+0.3 %) | −1.4 % (+0.4 %) | −4.4 % (−2.2 %) | **−4.9 % (−2.2 %)** | −1.4 % (−0.9 %) | −1.4 % (−0.9 %) | −3.1 % (−2.5 %) | – | – |
| SPE11B | all5: trained with SPE11B: SEEN | 182.5 s, Newton 3,686 | −2.6 % (−0.9 %) | −2.5 % (−0.2 %) | −0.0 % (+0.2 %) | −0.4 % (−0.5 %) | +1.0 % (+1.3 %) | +0.1 % (+0.4 %) | **−7.7 % (−0.4 %)** | – | – |
| Sleipner | all5: deck in no training set: **UNSEEN** | 571.2 s, Newton 2,133 | = default by construction | +10.3 % (+7.8 %) | = AMG + abort, from start | = default by construction | **−7.5 % (−5.5 %)** | = default by construction | −2.0 % (−1.4 %) | – | – |

## Per deck: every run

Cell = wall (Newton); "+1" = one extra short-lived flow process was seen during the run (not a second MPI run; the machine has 144 cores; kept in the mean); "overlap" = another Flow run ran alongside (not in the mean); "=" = the models never acted and the run took the default's Newton and linear iterations, so its wall differs from the default's by noise only. Failed attempts: linear / Newton, mean over seeds; give-ups = attempts the abort model ended early, mean over seeds; AMG picks changed = AMG decisions (all seeds) where the AMG model picked other than Flow's default; solves ended = linear solves the linear-solve abort model ended, mean over seeds (they count as linear failures).

### SPE9

Flow's default (this campaign, 1 run): 3.5 s, Newton 234, linear 432, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noSPE9: trained without SPE9: **UNSEEN** | 3.3 (234) | 3.9 (235) | 3.4 (234) | 3.5 s | −0.3 % (+0.1 %) | 0.0 / 0.0 | 0.0 | 23 of 24 | 0.0 |
| AMG + abort, abort from the first step | noSPE9: trained without SPE9: **UNSEEN** | 4.1 (234) = | 3.8 (234) = | 3.9 (234) = | 4.0 s | +11.9 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 | 0.0 |
| AMG without the rule + abort from the first step | noSPE9: trained without SPE9: **UNSEEN** | 3.2 (234) | 3.4 (235) | 3.2 (234) | 3.3 s | −7.9 % (+0.1 %) | 0.0 / 0.0 | 0.0 | 23 of 24 | 0.0 |
| AMG without the rule | all5: trained with SPE9: SEEN | 3.0 (234) | 3.0 (234) | 3.0 (234) | 3.0 s | −15.3 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 24 of 24 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE9: SEEN | 3.8 (234) = | 3.4 (234) = | 3.3 (234) = | 3.5 s | −0.1 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE9: SEEN | 3.2 (234) | 3.1 (234) | 3.0 (234) | 3.1 s | −11.9 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 24 of 24 | 0.0 |

### SPE10 MOD01-01 (in no training set)

Flow's default (this campaign, 1 run): 17.5 s, Newton 2,012, linear 5,209, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 17.1 (2,049) | 15.3 (2,030) | 16.8 (2,056) | 16.4 s | −6.5 % (+1.6 %) | 0.0 / 0.0 | 0.0 | 206 of 206 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 17.0 (2,012) = | 16.0 (2,012) = | 17.4 (2,012) = | 16.8 s | −4.3 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 204 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 15.6 (2,049) | 17.0 (2,030) | 14.9 (2,056) | 15.9 s | −9.6 % (+1.6 %) | 0.0 / 0.0 | 0.0 | 206 of 206 | 0.0 |

### Norne MSW (in no training set)

Flow's default (this campaign, 1 run): 57.8 s, Newton 1,545, linear 5,008, failed attempts 1 linear / 7 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | all5: deck in no training set: **UNSEEN** | 57.7 (1,576) | 57.5 (1,554) | 60.6 (1,676) | 58.6 s | +1.4 % (+3.7 %) | 1.3 / 9.7 | 0.0 | 23 of 161 | 0.0 |
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 52.8 (1,482) | 58.9 (1,604) | 43.4 (1,305) | 51.7 s | −10.6 % (−5.3 %) | 0.7 / 9.0 | 0.0 | 139 of 148 | 0.0 |
| abort, from the first step | all5: deck in no training set: **UNSEEN** | 46.6 (1,268) | 48.7 (1,280) | 51.0 (1,439) | 48.8 s | −15.6 % (−14.0 %) | 0.0 / 2.7 | 4.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 59.3 (1,619) | 60.2 (1,619) | 61.2 (1,619) | 60.3 s | +4.2 % (+4.8 %) | 2.0 / 9.0 | 1.0 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 50.4 (1,268) | 51.0 (1,280) | 48.7 (1,439) | 50.0 s | −13.5 % (−14.0 %) | 0.0 / 2.7 | 4.7 | 0 of 134 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 66.7 (1,607) | 54.4 (1,544) | 57.2 (1,608) | 59.4 s | +2.8 % (+2.7 %) | 1.0 / 8.3 | 1.7 | 26 of 160 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 51.1 (1,441) | 41.7 (1,128) | 43.9 (1,218) | 45.6 s | −21.2 % (−18.3 %) | 0.7 / 2.7 | 2.0 | 121 of 128 | 0.0 |

### Norne

Flow's default (this campaign, 1 run): 59.5 s, Newton 1,327, linear 3,062, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noNORNE: trained without Norne: **UNSEEN** | 59.7 (1,421) | 59.6 (1,403) | 62.1 (1,454) | 60.5 s | +1.7 % (+7.5 %) | 0.0 / 0.0 | 0.0 | 105 of 144 | 0.0 |
| AMG + abort, abort from the first step | noNORNE: trained without Norne: **UNSEEN** | 60.9 (1,327) = | 61.2 (1,327) = | 60.4 (1,327) = | 60.8 s | +2.3 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 | 0.0 |
| AMG without the rule + abort from the first step | noNORNE: trained without Norne: **UNSEEN** | 64.1 (1,421) | 62.0 (1,403) | 61.9 (1,454) | 62.7 s | +5.4 % (+7.5 %) | 0.0 / 0.0 | 0.0 | 105 of 144 | 0.0 |
| AMG without the rule | all5: trained with Norne: SEEN | 58.4 (1,405) | 58.9 (1,381) | 60.8 (1,400) | 59.4 s | −0.1 % (+5.1 %) | 0.0 / 0.0 | 0.0 | 140 of 141 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with Norne: SEEN | 60.8 (1,327) = | 61.5 (1,327) = | 61.3 (1,327) = | 61.2 s | +2.9 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with Norne: SEEN | 58.1 (1,405) | 55.1 (1,381) | 59.9 (1,400) | 57.7 s | −3.0 % (+5.1 %) | 0.0 / 0.0 | 0.0 | 140 of 141 | 0.0 |

### Smeaheia

Flow's default (this campaign, 1 run): 67.4 s, Newton 1,329, linear 1,057, failed attempts 0 linear / 10 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 69.2 (1,535) | 71.5 (1,620) | 67.8 (1,408) | 69.5 s | +3.2 % (+14.4 %) | 0.0 / 13.7 | 0.0 | 145 of 153 | 0.0 |
| AMG + abort, abort from the first step | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 63.7 (1,357) | 60.1 (1,361) | 60.2 (1,305) | 61.3 s | −8.9 % (+0.9 %) | 0.0 / 7.0 | 4.0 | 0 of 136 | 0.0 |
| AMG without the rule + abort from the first step | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 72.7 (1,585) | 67.9 (1,460) | 70.3 (1,465) | 70.3 s | +4.4 % (+13.1 %) | 0.0 / 7.7 | 5.7 | 141 of 151 | 0.0 |
| AMG without the rule | all5: trained with Smeaheia: SEEN | 67.5 (1,404) | 60.7 (1,300) | 61.5 (1,339) | 63.2 s | −6.1 % (+1.4 %) | 0.0 / 8.3 | 0.0 | 109 of 136 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with Smeaheia: SEEN | 64.8 (1,387) | 61.3 (1,302) | 66.9 (1,395) | 64.4 s | −4.5 % (+2.4 %) | 0.0 / 0.3 | 11.7 | 0 of 138 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with Smeaheia: SEEN | 63.4 (1,328) | 62.8 (1,351) | 67.7 (1,345) | 64.7 s | −4.0 % (+0.9 %) | 0.0 / 0.7 | 11.7 | 108 of 136 | 0.0 |

### SPE11A

Flow's default (this campaign, 1 run): 186.0 s, Newton 10,463, linear 60,418, failed attempts 231 linear / 30 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | noSPE11A: trained without SPE11A: **UNSEEN** | 161.3 (9,918) | 146.0 (8,946) | 176.1 (10,424) | 161.1 s | −13.4 % (−6.7 %) | 187.0 / 29.7 | 0.0 | 961 of 978 | 0.0 |
| AMG without the rule | noSPE11A: trained without SPE11A: **UNSEEN** | 175.8 (10,427) | 147.1 (9,390) | 180.9 (10,613) | 167.9 s | −9.7 % (−3.1 %) | 232.7 / 24.7 | 0.0 | 995 of 1015 | 0.0 |
| abort, from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 160.1 (9,325) | 164.3 (9,419) | 157.4 (9,223) | 160.6 s | −13.6 % (−10.9 %) | 36.7 / 11.7 | 168.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | noSPE11A: trained without SPE11A: **UNSEEN** | 155.4 (9,268) | 158.8 (9,330) | 168.4 (9,581) | 160.9 s | −13.5 % (−10.2 %) | 37.0 / 10.0 | 160.7 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 163.1 (9,704) | 138.2 (8,754) | 162.7 (9,738) | 154.7 s | −16.8 % (−10.2 %) | 49.7 / 12.3 | 196.3 | 869 of 941 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | noSPE11A: trained without SPE11A: **UNSEEN** | 156.9 (9,644) | 132.9 (8,543) | 172.4 (10,074) | 154.1 s | −17.1 % (−10.0 %) | 58.7 / 10.7 | 197.3 | 922 of 943 | 0.0 |
| AMG without the rule + abort from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 164.6 (10,121) | 135.2 (8,598) | 163.6 (9,750) | 154.5 s | −16.9 % (−9.3 %) | 63.3 / 11.7 | 202.7 | 931 of 950 | 0.0 |
| AMG alone | all5: trained with SPE11A: SEEN | 132.5 (7,925) | 135.6 (8,401) | 123.7 (7,767) | 130.6 s | −29.8 % (−23.2 %) | 135.0 / 28.3 | 0.0 | 788 of 805 | 0.0 |
| AMG without the rule | all5: trained with SPE11A: SEEN | 134.5 (8,332) | 134.3 (8,270) | 132.3 (8,009) | 133.7 s | −28.1 % (−21.6 %) | 147.0 / 29.3 | 0.0 | 803 of 821 | 0.0 |
| abort, from the first step | all5: trained with SPE11A: SEEN | 155.2 (9,406) | 155.1 (8,891) | 154.2 (9,009) | 154.8 s | −16.7 % (−13.0 %) | 16.3 / 9.3 | 106.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: trained with SPE11A: SEEN | 150.1 (9,075) | 158.7 (8,976) | 155.1 (9,140) | 154.6 s | −16.9 % (−13.4 %) | 18.3 / 10.7 | 98.7 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE11A: SEEN | 121.6 (7,707) | 112.9 (7,391) | 119.7 (7,498) | 118.1 s | −36.5 % (−28.0 %) | 12.7 / 9.7 | 71.0 | 632 of 754 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11A: SEEN | 112.5 (7,178) | 115.7 (7,267) | 117.9 (7,563) | 115.4 s | −38.0 % (−29.9 %) | 16.3 / 9.0 | 79.7 | 725 of 736 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE11A: SEEN | 115.9 (7,359) | 116.8 (7,295) | 121.1 (7,410) | 117.9 s | −36.6 % (−29.7 %) | 19.3 / 11.3 | 83.0 | 722 of 737 | 0.0 |

### SPE10 MOD02-01 (in no training set)

Flow's default (this campaign, 1 run): 187.9 s, Newton 313, linear 2,038, failed attempts 9 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | all5: deck in no training set: **UNSEEN** | 184.0 (313) | 185.9 (319) | 179.2 (313) | 183.0 s | −2.6 % (+0.6 %) | 9.3 / 0.0 | 0.0 | 10 of 33 | 0.0 |
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 184.8 (323) | 202.1 (331) | 187.8 (316) | 191.6 s | +1.9 % (+3.3 %) | 11.3 / 0.3 | 0.0 | 32 of 34 | 0.0 |
| abort, from the first step | all5: deck in no training set: **UNSEEN** | 183.0 (313) = | 193.8 (316) | 180.6 (313) = | 185.8 s | −1.1 % (+0.3 %) | 9.7 / 0.0 | 0.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 190.3 (313) = | 183.1 (313) = | 180.1 (313) = | 184.5 s | −1.8 % (+0.0 %) | 9.0 / 0.0 | 0.0 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 185.6 (313) | 190.6 (314) | 186.8 (313) | 187.7 s | −0.1 % (+0.1 %) | 10.0 / 0.0 | 0.7 | 9 of 33 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 185.9 (313) | 194.0 (319) | 184.8 (313) | 188.2 s | +0.2 % (+0.6 %) | 9.3 / 0.0 | 0.0 | 10 of 33 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 179.1 (323) | 188.6 (320) | 185.0 (316) | 184.2 s | −2.0 % (+2.1 %) | 9.7 / 0.3 | 0.3 | 33 of 33 | 0.0 |

### SPE11B

Flow's default (this campaign, 1 run): 182.5 s, Newton 3,686, linear 23,577, failed attempts 129 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | noSPE11B: trained without SPE11B: **UNSEEN** | 180.4 (3,713) | 175.7 (3,666) | 182.5 (3,713) | 179.5 s | −1.6 % (+0.3 %) | 120.7 / 0.0 | 0.0 | 138 of 371 | 0.0 |
| AMG without the rule | noSPE11B: trained without SPE11B: **UNSEEN** | 181.3 (3,683) | 179.4 (3,675) | 178.9 (3,746) | 179.8 s | −1.4 % (+0.4 %) | 112.7 / 2.3 | 0.0 | 360 of 371 | 0.0 |
| abort, from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 168.8 (3,610) | 170.2 (3,600) | 184.1 (3,600) | 174.4 s | −4.4 % (−2.2 %) | 64.3 / 1.0 | 33.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | noSPE11B: trained without SPE11B: **UNSEEN** | 171.7 (3,610) | 174.7 (3,600) | 174.3 (3,600) | 173.6 s | −4.9 % (−2.2 %) | 65.3 / 1.0 | 32.3 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 174.4 (3,629) | 182.7 (3,683) | 182.5 (3,650) | 179.9 s | −1.4 % (−0.9 %) | 75.3 / 1.3 | 35.7 | 137 of 366 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | noSPE11B: trained without SPE11B: **UNSEEN** | 177.6 (3,629) | 180.9 (3,683) | 181.3 (3,650) | 179.9 s | −1.4 % (−0.9 %) | 76.3 / 1.3 | 34.7 | 137 of 366 | 0.0 |
| AMG without the rule + abort from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 180.1 (3,651) | 181.1 (3,609) | 169.4 (3,519) | 176.9 s | −3.1 % (−2.5 %) | 67.0 / 1.0 | 30.7 | 349 of 361 | 0.0 |
| AMG alone | all5: trained with SPE11B: SEEN | 183.2 (3,671) | 180.6 (3,669) | 169.7 (3,622) | 177.8 s | −2.6 % (−0.9 %) | 104.3 / 1.7 | 0.0 | 96 of 367 | 0.0 |
| AMG without the rule | all5: trained with SPE11B: SEEN | 174.9 (3,631) | 179.8 (3,677) | 179.3 (3,730) | 178.0 s | −2.5 % (−0.2 %) | 108.0 / 3.0 | 0.0 | 238 of 370 | 0.0 |
| abort, from the first step | all5: trained with SPE11B: SEEN | 178.8 (3,680) | 186.3 (3,751) | 182.1 (3,646) | 182.4 s | −0.0 % (+0.2 %) | 56.7 / 0.7 | 62.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: trained with SPE11B: SEEN | 188.4 (3,680) | 185.9 (3,751) | 170.7 (3,572) | 181.7 s | −0.4 % (−0.5 %) | 49.7 / 0.7 | 59.3 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE11B: SEEN | 187.6 (3,812) | 179.7 (3,622) | 185.4 (3,772) | 184.2 s | +1.0 % (+1.3 %) | 63.7 / 1.3 | 60.3 | 91 of 375 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11B: SEEN | 188.3 (3,812) | 179.3 (3,622) | 180.3 (3,667) | 182.7 s | +0.1 % (+0.4 %) | 63.3 / 1.3 | 55.0 | 86 of 372 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE11B: SEEN | 156.6 (3,568) | 178.8 (3,740) | 170.1 (3,704) | 168.5 s | −7.7 % (−0.4 %) | 55.0 / 0.0 | 58.3 | 254 of 368 | 0.0 |

### Sleipner (in no training set)

Flow's default (this campaign, 1 run): 571.2 s, Newton 2,133, linear 619, failed attempts 0 linear / 21 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 628.7 (2,256) | 613.1 (2,275) | 649.0 (2,369) | 630.2 s | +10.3 % (+7.8 %) | 0.3 / 23.7 | 0.0 | 214 of 231 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 518.8 (1,960) | 528.0 (2,065) | 538.8 (2,025) | 528.5 s | −7.5 % (−5.5 %) | 0.0 / 0.7 | 24.7 | 0 of 203 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 558.8 (2,144) | 534.3 (2,003) | 586.8 (2,161) | 559.9 s | −2.0 % (−1.4 %) | 0.3 / 1.7 | 20.7 | 200 of 212 | 0.0 |
