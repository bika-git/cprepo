# Leave-one-deck-out campaign: wall-time tally, updated 2026-12-04 16:27:49

**Running:** no Flow run at the moment of this update; last queue line: `2026-12-04 16:13:30 queue done`.
**Runs finished:** 68 of 68.

Neural models: AMG model (five inputs; acts only after the run's first linear-solver failure) + abort model. Model sets: `all5` = trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia; `noX` = the same without deck X. Norne MSW, both SPE10 decks and Sleipner are in no training set. Seed i = AMG pack p(i+1) + abort seed s(i).

Wall = setup + simulation, 32 ranks x 2 threads. Wall swings by a few per cent between identical runs (SPE11B: 4.8 s RMS); Newton and linear counts are exact. Changes are against Flow's default of the same deck (one run each; Sleipner: the paper campaign's default runs).

## Overview: mean wall over the finished seeds (Newton change in brackets)

| Deck | Models | Flow's default | AMG + abort, waits | AMG + abort, from start |
|---|---|---|---|---|
| SPE9 | noSPE9: trained without SPE9: **UNSEEN** | 4.0 s, Newton 234 | = default by construction | 3.5 s: same iterations as the default, models never acted (noise) |
| SPE9 | all5: trained with SPE9: SEEN | 4.0 s, Newton 234 | = default by construction | 3.6 s: same iterations as the default, models never acted (noise) |
| SPE10 MOD01-01 | all5: deck in no training set: **UNSEEN** | 17.5 s, Newton 2,012 | = default by construction | 16.8 s: same iterations as the default, models never acted (noise) |
| Norne MSW | all5: deck in no training set: **UNSEEN** | 55.2 s, Newton 1,545 | 57.2 s, +3.7 % (+2.7 %) | **51.4 s, −6.9 % (−14.0 %)** |
| Norne | noNORNE: trained without Norne: **UNSEEN** | 59.9 s, Newton 1,327 | = default by construction | 64.8 s: same iterations as the default, models never acted (noise) |
| Norne | all5: trained with Norne: SEEN | 59.9 s, Newton 1,327 | = default by construction | 65.0 s: same iterations as the default, models never acted (noise) |
| Smeaheia | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 66.8 s, Newton 1,329 | = default by construction | **64.6 s, −3.3 % (+0.9 %)** |
| Smeaheia | all5: trained with Smeaheia: SEEN | 66.8 s, Newton 1,329 | = default by construction | **65.8 s, −1.5 % (+2.4 %)** |
| SPE11A | noSPE11A: trained without SPE11A: **UNSEEN** | 187.7 s, Newton 10,463 | **157.0 s, −16.3 % (−10.0 %)** | 158.1 s, −15.7 % (−10.2 %) |
| SPE11A | all5: trained with SPE11A: SEEN | 187.7 s, Newton 10,463 | **118.6 s, −36.8 % (−29.9 %)** | 123.1 s, −34.4 % (−28.0 %) |
| SPE10 MOD02-01 | all5: deck in no training set: **UNSEEN** | 205.8 s, Newton 313 (other Flow processes alongside: 33 seen) | **192.6 s, −6.4 % (+0.6 %)** | 197.3 s, −4.1 % (+0.1 %) |
| SPE11B | noSPE11B: trained without SPE11B: **UNSEEN** | 194.4 s, Newton 3,686 (other Flow processes alongside: 36 seen) | **179.3 s, −7.8 % (−0.9 %)** | 183.4 s, −5.7 % (−0.5 %), 2 of 3 seeds |
| SPE11B | all5: trained with SPE11B: SEEN | 194.4 s, Newton 3,686 (other Flow processes alongside: 36 seen) | **182.5 s, −6.2 % (+0.4 %)** | 187.0 s, −3.8 % (+1.3 %) |
| Sleipner | all5: deck in no training set: **UNSEEN** | 590.9 s, Newton 2,133 | = default by construction | **561.2 s, −5.0 % (−5.5 %)** |

## Per deck: every run

Cell = wall (Newton); "+1" = one extra short-lived flow process was seen during the run (not a second MPI run; the machine has 144 cores; kept in the mean); "overlap" = another Flow run ran alongside (not in the mean); "=" = the models never acted and the run took the default's Newton and linear iterations, so its wall differs from the default's by noise only. Failed attempts: linear / Newton, mean over seeds; give-ups = attempts the abort model ended early, mean over seeds; AMG picks changed = AMG decisions (all seeds) where the AMG model picked other than Flow's default.

### SPE9

Flow's default (this campaign): 4.0 s, Newton 234, linear 432, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort from the first step | noSPE9: trained without SPE9: **UNSEEN** | 3.4 (234) = | 3.5 (234) = | 3.6 (234) = | 3.5 s | −13.0 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 |
| AMG + abort, abort from the first step | all5: trained with SPE9: SEEN | 3.5 (234) = | 3.6 (234) = | 3.5 (234) = | 3.6 s | −11.1 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 |

### SPE10 MOD01-01 (in no training set)

Flow's default (this campaign): 17.5 s, Newton 2,012, linear 5,209, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 17.5 (2,012) = | 17.7 (2,012) = | 15.2 (2,012) = | 16.8 s | −3.8 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 204 |

### Norne MSW (in no training set)

Flow's default (this campaign): 55.2 s, Newton 1,545, linear 5,008, failed attempts 1 linear / 7 Newton.
Reference: the paper campaign's default runs after its memory fix (same binary, command line and deck): 56.3, 58.1 s, mean 57.2 s, Newton 1,545.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 56.7 (1,607) | 57.1 (1,544) | 57.9 (1,608) | 57.2 s | +3.7 % (+2.7 %) | 1.0 / 8.3 | 1.7 | 26 of 160 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 51.7 (1,268) | 50.7 (1,280) | 51.7 (1,439) | 51.4 s | −6.9 % (−14.0 %) | 0.0 / 2.7 | 4.7 | 0 of 134 |

### Norne

Flow's default (this campaign): 59.9 s, Newton 1,327, linear 3,062, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort from the first step | noNORNE: trained without Norne: **UNSEEN** | 64.1 (1,327) = | 64.5 (1,327) = | 65.9 (1,327) = | 64.8 s | +8.2 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 |
| AMG + abort, abort from the first step | all5: trained with Norne: SEEN | 64.6 (1,327) = | 67.0 (1,327) = | 63.3 (1,327) = | 65.0 s | +8.5 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 |

### Smeaheia

Flow's default (this campaign): 66.8 s, Newton 1,329, linear 1,057, failed attempts 0 linear / 10 Newton.
Reference: the paper campaign's default runs after its memory fix (same binary, command line and deck): 66.9, 63.2 s, mean 65.1 s, Newton 1,329.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort from the first step | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 64.1 (1,357) | 64.6 (1,361) | 65.0 (1,305) | 64.6 s | −3.3 % (+0.9 %) | 0.0 / 7.0 | 4.0 | 0 of 136 |
| AMG + abort, abort from the first step | all5: trained with Smeaheia: SEEN | 68.6 (1,387) | 61.8 (1,302) | 67.0 (1,395) | 65.8 s | −1.5 % (+2.4 %) | 0.0 / 0.3 | 11.7 | 0 of 138 |

### SPE11A

Flow's default (this campaign): 187.7 s, Newton 10,463, linear 60,418, failed attempts 231 linear / 30 Newton.
Reference: the paper campaign's default runs after its memory fix (same binary, command line and deck): 185.4, 186.3 s, mean 185.8 s, Newton 10,463.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort waits for the 1st linear failure | noSPE11A: trained without SPE11A: **UNSEEN** | 163.5 (9,644) | 137.6 (8,543) | 170.0 (10,074) +1 | 157.0 s | −16.3 % (−10.0 %) | 58.7 / 10.7 | 197.3 | 922 of 943 |
| AMG + abort, abort from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 168.7 (9,704) | 140.4 (8,754) | 165.2 (9,738) | 158.1 s | −15.7 % (−10.2 %) | 49.7 / 12.3 | 196.3 | 869 of 941 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11A: SEEN | 117.0 (7,178) | 113.8 (7,267) | 124.9 (7,563) | 118.6 s | −36.8 % (−29.9 %) | 16.3 / 9.0 | 79.7 | 725 of 736 |
| AMG + abort, abort from the first step | all5: trained with SPE11A: SEEN | 126.6 (7,707) | 119.9 (7,391) +1 | 122.8 (7,498) | 123.1 s | −34.4 % (−28.0 %) | 12.7 / 9.7 | 71.0 | 632 of 754 |

### SPE10 MOD02-01 (in no training set)

Flow's default (this campaign): 205.8 s, Newton 313, linear 2,038, failed attempts 9 linear / 0 Newton.
**This default run had other Flow processes alongside (33 flow processes seen, ours are 32): its wall may be too high, and the changes below too favourable.**

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 193.3 (313) | 194.8 (319) | 189.8 (313) | 192.6 s | −6.4 % (+0.6 %) | 9.3 / 0.0 | 0.0 | 10 of 33 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 194.6 (313) | 195.9 (314) | 201.3 (313) | 197.3 s | −4.1 % (+0.1 %) | 10.0 / 0.0 | 0.7 | 9 of 33 |

### SPE11B

Flow's default (this campaign): 194.4 s, Newton 3,686, linear 23,577, failed attempts 129 linear / 0 Newton.
**This default run had other Flow processes alongside (36 flow processes seen, ours are 32): its wall may be too high, and the changes below too favourable.**
Reference: the paper campaign's default runs after its memory fix (same binary, command line and deck): 183.6, 186.6 s, mean 185.1 s, Newton 3,686.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort waits for the 1st linear failure | noSPE11B: trained without SPE11B: **UNSEEN** | 183.0 (3,629) | 180.0 (3,683) | 175.0 (3,650) | 179.3 s | −7.8 % (−0.9 %) | 76.3 / 1.3 | 34.7 | 137 of 366 |
| AMG + abort, abort from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 199.2 (3,629) overlap | 178.4 (3,683) | 188.4 (3,650) | 183.4 s | −5.7 % (−0.5 %) | 79.0 / 1.5 | 33.0 | 92 of 245 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11B: SEEN | 189.2 (3,812) | 176.3 (3,622) | 181.9 (3,667) | 182.5 s | −6.2 % (+0.4 %) | 63.3 / 1.3 | 55.0 | 86 of 372 |
| AMG + abort, abort from the first step | all5: trained with SPE11B: SEEN | 188.4 (3,812) | 186.4 (3,622) | 186.3 (3,772) | 187.0 s | −3.8 % (+1.3 %) | 63.7 / 1.3 | 60.3 | 91 of 375 |

### Sleipner (in no training set)

Flow's default (paper campaign, 2 runs): 590.9 s (runs 612.5, 569.2), Newton 2,133, linear 619, failed attempts 0 linear / 21 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed |
|---|---|---|---|---|---|---|---|---|---|
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 541.7 (1,960) | 566.9 (2,065) | 574.9 (2,025) | 561.2 s | −5.0 % (−5.5 %) | 0.0 / 0.7 | 24.7 | 0 of 203 |
