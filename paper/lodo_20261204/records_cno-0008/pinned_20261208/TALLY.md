# Leave-one-deck-out campaign: wall-time tally, updated 2026-12-08 14:43:31

**Running:** no Flow run at the moment of this update; last queue line: `sleipner_pair_norule_s2_all5           exit 0   Newton   2161  linear    1039  setup  50.33  sim   533.18  give-ups   23  AMG changed   69/73    failed: linear    0 Newton    3    procs 32  solves ended 0`.
**Runs finished:** 225 of 225.

Neural models: AMG model (five inputs; with its rule it acts only after the run's first linear-solver failure), abort model, linear-solve abort model (threshold 0.9; added 7 Dec, `train_linabort.sh`). Model sets: `all5` = trained on Norne, SPE9, SPE11A, SPE11B, Smeaheia; `noX` = the same without deck X. Norne MSW, both SPE10 decks and Sleipner are in no training set of any of the three models. Seed i = AMG pack p(i+1) + abort seed s(i) + linear-solve abort seed s(i).

Arms (the nine of `bench_neural_cpr.sh`): `amg` = AMG alone; `amg_norule` = AMG without the rule; `abort` = abort, from the first step; `abort_sw` = abort, waits for the 1st linear failure; `pair` = AMG + abort, abort from the first step; `pair_sw` = AMG + abort, abort waits for the 1st linear failure; `pair_norule` = AMG without the rule + abort from the first step; `la` = linear-solve abort; `pair_la` = AMG + abort (from the first step) + linear-solve abort. On decks whose Flow default has no linear-solver failure (SPE9, SPE10 MOD01-01, Norne, Smeaheia, Sleipner) `amg`, `abort_sw` and `pair_sw` repeat Flow's default by construction and `abort` repeats `pair`, so they are not run there.

Launch: mpirun --map-by ppr:8:numa:PE=2 --bind-to core --report-bindings (pinned: every rank on cores of its own, NUMA-locally). Wall = setup + simulation, 32 ranks. Wall swings by a few per cent between identical runs (SPE11B: 4.8 s RMS); Newton and linear counts are exact. Changes are against Flow's default of the same deck (the mean of its default runs; Sleipner in the campaign of 4 Dec: the paper campaign's default runs).

## Overview: change of the mean wall over the finished seeds (of the Newton iterations)

"=" = same iterations as the default, the models never acted (wall difference = noise). "n/3" = seeds finished. Bold = the quickest of the row.

| Deck | Models | Flow's default | AMG alone | AMG no rule | abort alone, from start | abort alone, waits | AMG + abort, from start | AMG + abort, waits | AMG no rule + abort | linear-solve abort alone | AMG + abort + linear-solve abort |
|---|---|---|---|---|---|---|---|---|---|---|---|
| SPE9 | noSPE9: trained without SPE9: **UNSEEN** | 3.1 s, Newton 234 | = default by construction | −4.8 % (+0.1 %) | = AMG + abort, from start | = default by construction | = | = default by construction | **−4.9 % (+0.1 %)** | – | – |
| SPE9 | all5: trained with SPE9: SEEN | 3.1 s, Newton 234 | = default by construction | **−13.3 % (+0.0 %)** | = AMG + abort, from start | = default by construction | = | = default by construction | −12.6 % (+0.0 %) | – | – |
| SPE10 MOD01-01 | all5: deck in no training set: **UNSEEN** | 13.0 s, Newton 2,012 | = default by construction | −7.9 % (+1.6 %) | = AMG + abort, from start | = default by construction | = | = default by construction | **−7.9 % (+1.6 %)** | – | – |
| Norne MSW | all5: deck in no training set: **UNSEEN** | 53.7 s, Newton 1,545 | +3.3 % (+3.7 %) | −10.0 % (−5.3 %) | −11.3 % (−14.0 %) | +5.1 % (+4.8 %) | −10.8 % (−14.0 %) | +1.6 % (+2.7 %) | **−21.9 % (−18.3 %)** | – | – |
| Norne | noNORNE: trained without Norne: **UNSEEN** | **58.9 s, Newton 1,327** | = default by construction | +1.9 % (+7.5 %) | = AMG + abort, from start | = default by construction | = | = default by construction | +2.2 % (+7.5 %) | – | – |
| Norne | all5: trained with Norne: SEEN | 58.9 s, Newton 1,327 | = default by construction | **−4.8 % (+5.1 %)** | = AMG + abort, from start | = default by construction | = | = default by construction | −4.7 % (+5.1 %) | – | – |
| Smeaheia | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | **57.9 s, Newton 1,329** | = default by construction | +11.5 % (+14.4 %) | = AMG + abort, from start | = default by construction | +0.9 % (+0.9 %) | = default by construction | +10.8 % (+13.1 %) | – | – |
| Smeaheia | all5: trained with Smeaheia: SEEN | **57.9 s, Newton 1,329** | = default by construction | +3.4 % (+1.4 %) | = AMG + abort, from start | = default by construction | +2.0 % (+2.4 %) | = default by construction | +2.7 % (+0.9 %) | – | – |
| SPE11A | noSPE11A: trained without SPE11A: **UNSEEN** | 170.5 s, Newton 10,463 | −14.6 % (−6.7 %) | −10.9 % (−3.1 %) | −12.8 % (−10.9 %) | −13.2 % (−10.2 %) | −17.9 % (−10.2 %) | **−18.6 % (−10.0 %)** | −17.0 % (−9.3 %) | – | – |
| SPE11A | all5: trained with SPE11A: SEEN | 170.5 s, Newton 10,463 | −30.6 % (−23.2 %) | −30.1 % (−21.6 %) | −17.3 % (−13.0 %) | −16.4 % (−13.4 %) | −36.8 % (−28.0 %) | **−38.8 % (−29.9 %)** | −37.9 % (−29.7 %) | – | – |
| SPE10 MOD02-01 | all5: deck in no training set: **UNSEEN** | 180.1 s, Newton 313 | **−0.2 % (+0.6 %)** | +2.5 % (+3.3 %) | +0.6 % (+0.3 %) | = | +0.1 % (+0.1 %) | +4.7 % (+0.6 %) | +3.7 % (+2.1 %) | – | – |
| SPE11B | noSPE11B: trained without SPE11B: **UNSEEN** | 165.6 s, Newton 3,686 | −1.4 % (+0.3 %) | −2.5 % (+0.4 %) | −7.3 % (−2.2 %) | −6.7 % (−2.2 %) | −4.9 % (−0.9 %) | −4.7 % (−0.9 %) | **−7.5 % (−2.5 %)** | – | – |
| SPE11B | all5: trained with SPE11B: SEEN | 165.6 s, Newton 3,686 | −3.0 % (−0.9 %) | −6.8 % (−0.2 %) | −4.1 % (+0.2 %) | −5.0 % (−0.5 %) | −2.8 % (+1.3 %) | −4.1 % (+0.4 %) | **−8.5 % (−0.4 %)** | – | – |
| Sleipner | all5: deck in no training set: **UNSEEN** | 555.2 s, Newton 2,133 | = default by construction | +7.1 % (+7.8 %) | = AMG + abort, from start | = default by construction | **−4.2 % (−5.5 %)** | = default by construction | −0.5 % (−1.4 %) | – | – |

## Per deck: every run

Cell = wall (Newton); "+1" = one extra short-lived flow process was seen during the run (not a second MPI run; the machine has 144 cores; kept in the mean); "overlap" = another Flow run ran alongside (not in the mean); "=" = the models never acted and the run took the default's Newton and linear iterations, so its wall differs from the default's by noise only. Failed attempts: linear / Newton, mean over seeds; give-ups = attempts the abort model ended early, mean over seeds; AMG picks changed = AMG decisions (all seeds) where the AMG model picked other than Flow's default; solves ended = linear solves the linear-solve abort model ended, mean over seeds (they count as linear failures).

### SPE9

Flow's default (this campaign, 3 runs): 3.1 s (runs 3.1, 3.1, 3.2), Newton 234, linear 432, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noSPE9: trained without SPE9: **UNSEEN** | 2.9 (234) | 3.0 (235) | 3.1 (234) | 3.0 s | −4.8 % (+0.1 %) | 0.0 / 0.0 | 0.0 | 23 of 24 | 0.0 |
| AMG + abort, abort from the first step | noSPE9: trained without SPE9: **UNSEEN** | 3.2 (234) = | 3.2 (234) = | 3.3 (234) = | 3.2 s | +2.5 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 | 0.0 |
| AMG without the rule + abort from the first step | noSPE9: trained without SPE9: **UNSEEN** | 2.9 (234) | 3.0 (235) | 3.1 (234) | 3.0 s | −4.9 % (+0.1 %) | 0.0 / 0.0 | 0.0 | 23 of 24 | 0.0 |
| AMG without the rule | all5: trained with SPE9: SEEN | 2.7 (234) | 2.7 (234) | 2.8 (234) | 2.7 s | −13.3 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 24 of 24 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE9: SEEN | 3.2 (234) = | 3.2 (234) = | 3.1 (234) = | 3.1 s | −0.3 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 24 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE9: SEEN | 2.8 (234) | 2.7 (234) | 2.8 (234) | 2.8 s | −12.6 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 24 of 24 | 0.0 |

### SPE10 MOD01-01 (in no training set)

Flow's default (this campaign, 3 runs): 13.0 s (runs 13.0, 13.0, 13.0), Newton 2,012, linear 5,209, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 12.0 (2,049) | 12.0 (2,030) | 11.9 (2,056) | 11.9 s | −7.9 % (+1.6 %) | 0.0 / 0.0 | 0.0 | 206 of 206 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 12.9 (2,012) = | 13.0 (2,012) = | 12.9 (2,012) = | 12.9 s | −0.4 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 204 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 11.9 (2,049) | 12.0 (2,030) | 11.9 (2,056) | 11.9 s | −7.9 % (+1.6 %) | 0.0 / 0.0 | 0.0 | 206 of 206 | 0.0 |

### Norne MSW (in no training set)

Flow's default (this campaign, 3 runs): 53.7 s (runs 53.7, 54.0, 53.5), Newton 1,545, linear 5,008, failed attempts 1 linear / 7 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | all5: deck in no training set: **UNSEEN** | 54.3 (1,576) | 54.2 (1,554) | 58.1 (1,676) | 55.5 s | +3.3 % (+3.7 %) | 1.3 / 9.7 | 0.0 | 23 of 161 | 0.0 |
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 49.1 (1,482) | 52.6 (1,604) | 43.4 (1,305) | 48.4 s | −10.0 % (−5.3 %) | 0.7 / 9.0 | 0.0 | 139 of 148 | 0.0 |
| abort, from the first step | all5: deck in no training set: **UNSEEN** | 46.0 (1,268) | 47.2 (1,280) | 49.7 (1,439) | 47.7 s | −11.3 % (−14.0 %) | 0.0 / 2.7 | 4.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 56.4 (1,619) | 56.5 (1,619) | 56.6 (1,619) | 56.5 s | +5.1 % (+4.8 %) | 2.0 / 9.0 | 1.0 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 46.4 (1,268) | 47.6 (1,280) | 49.9 (1,439) | 48.0 s | −10.8 % (−14.0 %) | 0.0 / 2.7 | 4.7 | 0 of 134 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 55.7 (1,607) | 53.1 (1,544) | 55.0 (1,608) | 54.6 s | +1.6 % (+2.7 %) | 1.0 / 8.3 | 1.7 | 26 of 160 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 47.4 (1,441) | 37.3 (1,128) | 41.3 (1,218) | 42.0 s | −21.9 % (−18.3 %) | 0.7 / 2.7 | 2.0 | 121 of 128 | 0.0 |

### Norne

Flow's default (this campaign, 3 runs): 58.9 s (runs 58.8, 59.0, 58.9), Newton 1,327, linear 3,062, failed attempts 0 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noNORNE: trained without Norne: **UNSEEN** | 59.1 (1,421) | 59.4 (1,403) | 61.6 (1,454) | 60.1 s | +1.9 % (+7.5 %) | 0.0 / 0.0 | 0.0 | 105 of 144 | 0.0 |
| AMG + abort, abort from the first step | noNORNE: trained without Norne: **UNSEEN** | 59.6 (1,327) = | 59.3 (1,327) = | 60.0 (1,327) = | 59.6 s | +1.2 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 | 0.0 |
| AMG without the rule + abort from the first step | noNORNE: trained without Norne: **UNSEEN** | 58.4 (1,421) | 59.9 (1,403) | 62.4 (1,454) | 60.2 s | +2.2 % (+7.5 %) | 0.0 / 0.0 | 0.0 | 105 of 144 | 0.0 |
| AMG without the rule | all5: trained with Norne: SEEN | 56.3 (1,405) | 55.6 (1,381) | 56.2 (1,400) | 56.1 s | −4.8 % (+5.1 %) | 0.0 / 0.0 | 0.0 | 140 of 141 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with Norne: SEEN | 60.1 (1,327) = | 59.3 (1,327) = | 58.9 (1,327) = | 59.4 s | +0.9 % (+0.0 %) | 0.0 / 0.0 | 0.0 | 0 of 135 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with Norne: SEEN | 56.4 (1,405) | 55.6 (1,381) | 56.5 (1,400) | 56.1 s | −4.7 % (+5.1 %) | 0.0 / 0.0 | 0.0 | 140 of 141 | 0.0 |

### Smeaheia

Flow's default (this campaign, 3 runs): 57.9 s (runs 57.9, 57.8, 58.0), Newton 1,329, linear 1,057, failed attempts 0 linear / 10 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 65.2 (1,535) | 67.4 (1,620) | 61.0 (1,408) | 64.5 s | +11.5 % (+14.4 %) | 0.0 / 13.7 | 0.0 | 145 of 153 | 0.0 |
| AMG + abort, abort from the first step | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 58.8 (1,357) | 58.9 (1,361) | 57.5 (1,305) | 58.4 s | +0.9 % (+0.9 %) | 0.0 / 7.0 | 4.0 | 0 of 136 | 0.0 |
| AMG without the rule + abort from the first step | noSMEAHEIA: trained without Smeaheia: **UNSEEN** | 65.7 (1,585) | 63.3 (1,460) | 63.4 (1,465) | 64.1 s | +10.8 % (+13.1 %) | 0.0 / 7.7 | 5.7 | 141 of 151 | 0.0 |
| AMG without the rule | all5: trained with Smeaheia: SEEN | 62.8 (1,404) | 58.0 (1,300) | 58.7 (1,339) | 59.8 s | +3.4 % (+1.4 %) | 0.0 / 8.3 | 0.0 | 109 of 136 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with Smeaheia: SEEN | 59.3 (1,387) | 57.0 (1,302) | 60.8 (1,395) | 59.0 s | +2.0 % (+2.4 %) | 0.0 / 0.3 | 11.7 | 0 of 138 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with Smeaheia: SEEN | 59.8 (1,328) | 59.0 (1,351) | 59.6 (1,345) | 59.5 s | +2.7 % (+0.9 %) | 0.0 / 0.7 | 11.7 | 108 of 136 | 0.0 |

### SPE11A

Flow's default (this campaign, 3 runs): 170.5 s (runs 170.9, 170.5, 169.9), Newton 10,463, linear 60,418, failed attempts 231 linear / 30 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | noSPE11A: trained without SPE11A: **UNSEEN** | 151.3 (9,918) | 126.6 (8,946) | 158.9 (10,424) | 145.6 s | −14.6 % (−6.7 %) | 187.0 / 29.7 | 0.0 | 961 of 978 | 0.0 |
| AMG without the rule | noSPE11A: trained without SPE11A: **UNSEEN** | 159.2 (10,427) | 134.6 (9,390) | 162.1 (10,613) | 151.9 s | −10.9 % (−3.1 %) | 232.7 / 24.7 | 0.0 | 995 of 1015 | 0.0 |
| abort, from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 148.9 (9,325) | 151.5 (9,419) | 145.4 (9,223) | 148.6 s | −12.8 % (−10.9 %) | 36.7 / 11.7 | 168.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | noSPE11A: trained without SPE11A: **UNSEEN** | 145.7 (9,268) | 146.5 (9,330) | 151.5 (9,581) | 147.9 s | −13.2 % (−10.2 %) | 37.0 / 10.0 | 160.7 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 148.1 (9,704) | 123.2 (8,754) | 148.6 (9,738) | 140.0 s | −17.9 % (−10.2 %) | 49.7 / 12.3 | 196.3 | 869 of 941 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | noSPE11A: trained without SPE11A: **UNSEEN** | 144.3 (9,644) | 121.1 (8,543) | 150.7 (10,074) | 138.7 s | −18.6 % (−10.0 %) | 58.7 / 10.7 | 197.3 | 922 of 943 | 0.0 |
| AMG without the rule + abort from the first step | noSPE11A: trained without SPE11A: **UNSEEN** | 153.1 (10,121) | 121.1 (8,598) | 150.2 (9,750) | 141.5 s | −17.0 % (−9.3 %) | 63.3 / 11.7 | 202.7 | 931 of 950 | 0.0 |
| AMG alone | all5: trained with SPE11A: SEEN | 119.0 (7,925) | 123.6 (8,401) | 112.2 (7,767) | 118.2 s | −30.6 % (−23.2 %) | 135.0 / 28.3 | 0.0 | 788 of 805 | 0.0 |
| AMG without the rule | all5: trained with SPE11A: SEEN | 120.3 (8,332) | 119.0 (8,270) | 118.0 (8,009) | 119.1 s | −30.1 % (−21.6 %) | 147.0 / 29.3 | 0.0 | 803 of 821 | 0.0 |
| abort, from the first step | all5: trained with SPE11A: SEEN | 147.0 (9,406) | 136.6 (8,891) | 139.5 (9,009) | 141.0 s | −17.3 % (−13.0 %) | 16.3 / 9.3 | 106.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: trained with SPE11A: SEEN | 141.9 (9,075) | 142.5 (8,976) | 143.0 (9,140) | 142.5 s | −16.4 % (−13.4 %) | 18.3 / 10.7 | 98.7 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE11A: SEEN | 111.6 (7,707) | 103.5 (7,391) | 107.8 (7,498) | 107.6 s | −36.8 % (−28.0 %) | 12.7 / 9.7 | 71.0 | 632 of 754 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11A: SEEN | 101.2 (7,178) | 102.8 (7,267) | 109.0 (7,563) | 104.3 s | −38.8 % (−29.9 %) | 16.3 / 9.0 | 79.7 | 725 of 736 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE11A: SEEN | 105.1 (7,359) | 105.6 (7,295) | 106.6 (7,410) | 105.8 s | −37.9 % (−29.7 %) | 19.3 / 11.3 | 83.0 | 722 of 737 | 0.0 |

### SPE10 MOD02-01 (in no training set)

Flow's default (this campaign, 3 runs): 180.1 s (runs 179.7, 180.9, 179.7), Newton 313, linear 2,038, failed attempts 9 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | all5: deck in no training set: **UNSEEN** | 176.4 (313) | 185.2 (319) | 177.9 (313) | 179.8 s | −0.2 % (+0.6 %) | 9.3 / 0.0 | 0.0 | 10 of 33 | 0.0 |
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 178.9 (323) | 193.1 (331) | 181.9 (316) | 184.6 s | +2.5 % (+3.3 %) | 11.3 / 0.3 | 0.0 | 32 of 34 | 0.0 |
| abort, from the first step | all5: deck in no training set: **UNSEEN** | 180.5 (313) = | 185.7 (316) | 177.2 (313) = | 181.2 s | +0.6 % (+0.3 %) | 9.7 / 0.0 | 0.7 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 179.4 (313) = | 178.0 (313) = | 194.2 (313) = | 183.9 s | +2.1 % (+0.0 %) | 9.0 / 0.0 | 0.0 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 178.0 (313) | 180.6 (314) | 182.2 (313) | 180.2 s | +0.1 % (+0.1 %) | 10.0 / 0.0 | 0.7 | 9 of 33 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: deck in no training set: **UNSEEN** | 179.2 (313) | 185.6 (319) | 200.8 (313) | 188.5 s | +4.7 % (+0.6 %) | 9.3 / 0.0 | 0.0 | 10 of 33 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 177.4 (323) | 184.0 (320) | 198.9 (316) | 186.7 s | +3.7 % (+2.1 %) | 9.7 / 0.3 | 0.3 | 33 of 33 | 0.0 |

### SPE11B

Flow's default (this campaign, 3 runs): 165.6 s (runs 165.8, 165.3, 165.6), Newton 3,686, linear 23,577, failed attempts 129 linear / 0 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG alone | noSPE11B: trained without SPE11B: **UNSEEN** | 164.6 (3,713) | 161.3 (3,666) | 164.0 (3,713) | 163.3 s | −1.4 % (+0.3 %) | 120.7 / 0.0 | 0.0 | 138 of 371 | 0.0 |
| AMG without the rule | noSPE11B: trained without SPE11B: **UNSEEN** | 161.9 (3,683) | 159.3 (3,675) | 163.1 (3,746) | 161.5 s | −2.5 % (+0.4 %) | 112.7 / 2.3 | 0.0 | 360 of 371 | 0.0 |
| abort, from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 153.5 (3,610) | 154.0 (3,600) | 152.9 (3,600) | 153.5 s | −7.3 % (−2.2 %) | 64.3 / 1.0 | 33.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | noSPE11B: trained without SPE11B: **UNSEEN** | 154.5 (3,610) | 154.6 (3,600) | 154.2 (3,600) | 154.4 s | −6.7 % (−2.2 %) | 65.3 / 1.0 | 32.3 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 157.3 (3,629) | 158.1 (3,683) | 156.7 (3,650) | 157.4 s | −4.9 % (−0.9 %) | 75.3 / 1.3 | 35.7 | 137 of 366 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | noSPE11B: trained without SPE11B: **UNSEEN** | 156.7 (3,629) | 158.6 (3,683) | 157.8 (3,650) | 157.7 s | −4.7 % (−0.9 %) | 76.3 / 1.3 | 34.7 | 137 of 366 | 0.0 |
| AMG without the rule + abort from the first step | noSPE11B: trained without SPE11B: **UNSEEN** | 157.0 (3,651) | 152.2 (3,609) | 150.2 (3,519) | 153.1 s | −7.5 % (−2.5 %) | 67.0 / 1.0 | 30.7 | 349 of 361 | 0.0 |
| AMG alone | all5: trained with SPE11B: SEEN | 161.0 (3,671) | 162.3 (3,669) | 158.4 (3,622) | 160.6 s | −3.0 % (−0.9 %) | 104.3 / 1.7 | 0.0 | 96 of 367 | 0.0 |
| AMG without the rule | all5: trained with SPE11B: SEEN | 150.3 (3,631) | 158.3 (3,677) | 154.6 (3,730) | 154.4 s | −6.8 % (−0.2 %) | 108.0 / 3.0 | 0.0 | 238 of 370 | 0.0 |
| abort, from the first step | all5: trained with SPE11B: SEEN | 157.7 (3,680) | 162.7 (3,751) | 156.2 (3,646) | 158.9 s | −4.1 % (+0.2 %) | 56.7 / 0.7 | 62.3 | 0 of 0 | 0.0 |
| abort, waits for the 1st linear failure | all5: trained with SPE11B: SEEN | 157.0 (3,680) | 162.1 (3,751) | 152.7 (3,572) | 157.2 s | −5.0 % (−0.5 %) | 49.7 / 0.7 | 59.3 | 0 of 0 | 0.0 |
| AMG + abort, abort from the first step | all5: trained with SPE11B: SEEN | 165.4 (3,812) | 154.5 (3,622) | 163.0 (3,772) | 161.0 s | −2.8 % (+1.3 %) | 63.7 / 1.3 | 60.3 | 91 of 375 | 0.0 |
| AMG + abort, abort waits for the 1st linear failure | all5: trained with SPE11B: SEEN | 166.1 (3,812) | 155.0 (3,622) | 155.4 (3,667) | 158.8 s | −4.1 % (+0.4 %) | 63.3 / 1.3 | 55.0 | 86 of 372 | 0.0 |
| AMG without the rule + abort from the first step | all5: trained with SPE11B: SEEN | 144.5 (3,568) | 159.2 (3,740) | 150.6 (3,704) | 151.4 s | −8.5 % (−0.4 %) | 55.0 / 0.0 | 58.3 | 254 of 368 | 0.0 |

### Sleipner (in no training set)

Flow's default (this campaign, 3 runs): 555.2 s (runs 554.1, 554.2, 557.3), Newton 2,133, linear 619, failed attempts 0 linear / 21 Newton.

| Run | Models | Seed 0 | Seed 1 | Seed 2 | Mean wall | Change (Newton) | Failed lin / Newton | Give-ups | AMG picks changed | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| AMG without the rule | all5: deck in no training set: **UNSEEN** | 580.9 (2,256) | 590.4 (2,275) | 613.1 (2,369) | 594.8 s | +7.1 % (+7.8 %) | 0.3 / 23.7 | 0.0 | 214 of 231 | 0.0 |
| AMG + abort, abort from the first step | all5: deck in no training set: **UNSEEN** | 513.5 (1,960) | 540.8 (2,065) | 542.1 (2,025) | 532.1 s | −4.2 % (−5.5 %) | 0.0 / 0.7 | 24.7 | 0 of 203 | 0.0 |
| AMG without the rule + abort from the first step | all5: deck in no training set: **UNSEEN** | 549.1 (2,144) | 524.2 (2,003) | 583.5 (2,161) | 552.3 s | −0.5 % (−1.4 %) | 0.3 / 1.7 | 20.7 | 200 of 212 | 0.0 |
