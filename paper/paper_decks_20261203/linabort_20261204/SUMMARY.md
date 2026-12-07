| Deck | Models | Arm | Seeds | Wall (mean) | vs Flow's default | vs pair, same seeds | Newton | Linear its | Krylov time | Solves ended |
|---|---|---|---|---|---|---|---|---|---|---|
| spe11a | – | Flow's default | 3 runs | 187.0 s (185.4-189.2) | – | – | 10463 | 60418 | 91.0 s | – |
| spe11a | seen | neural AMG + abort (pair) | 3 | 124.1 s (119.0-126.7) | -33.6 % | – | 7619 | 40327 | 59.8 s (-34.2 %) | 0 |
| spe11a | seen | neural linear-solve abort | 3 | 176.0 s (174.0-177.5) | -5.9 % | – | 10000 | 55791 | 84.4 s (-7.2 %) | 165 |
| spe11a | seen | pair + linear-solve abort | 1 | 119.4 s (119.4-119.4) | -36.1 % | -2.5 % (122.5 s) | 7672 | 40226 | 58.1 s (-36.1 %) | 6 |
| spe11a | UNSEEN | neural AMG + abort (pair) | 3 | 158.9 s (146.9-168.1) | -15.0 % | – | 9598 | 54818 | 77.1 s (-15.2 %) | 0 |
| spe11a | UNSEEN | neural linear-solve abort | 3 | 174.7 s (173.4-177.0) | -6.6 % | – | 9930 | 55060 | 83.2 s (-8.5 %) | 146 |
| spe11a | UNSEEN | pair + linear-solve abort | 1 | 159.8 s (159.8-159.8) | -14.5 % | -4.9 % (168.1 s) | 9639 | 56674 | 81.4 s (-10.5 %) | 28 |
| spe11b | – | Flow's default | 3 runs | 184.4 s (183.1-186.6) | – | – | 3686 | 23577 | 85.7 s | – |
| spe11b | seen | neural AMG + abort (pair) | 3 | 175.4 s (173.8-177.1) | -4.9 % | – | 3607 | 21702 | 79.1 s (-7.7 %) | 0 |
| spe11b | seen | neural linear-solve abort | 3 | 180.3 s (177.9-182.2) | -2.2 % | – | 3660 | 21586 | 80.8 s (-5.7 %) | 103 |
| spe11b | seen | pair + linear-solve abort | 1 | 181.6 s (181.6-181.6) | -1.5 % | +3.1 % (176.2 s) | 3622 | 21375 | 81.6 s (-4.8 %) | 39 |
| spe11b | UNSEEN | neural AMG + abort (pair) | 3 | 181.7 s (177.3-189.4) | -1.5 % | – | 3594 | 21750 | 81.7 s (-4.7 %) | 0 |
| spe11b | UNSEEN | neural linear-solve abort | 3 | 177.8 s (174.1-180.5) | -3.6 % | – | 3626 | 21653 | 79.6 s (-7.1 %) | 95 |
| spe11b | UNSEEN | pair + linear-solve abort | 1 | 174.4 s (174.4-174.4) | -5.4 % | -2.2 % (178.3 s) | 3582 | 21222 | 77.5 s (-9.5 %) | 58 |
| spe11b_r2 | – | Flow's default | 2 runs | 448.0 s (447.1-449.0) | – | – | 6638 | 44563 | 214.5 s | – |
| spe11b_r2 | seen | neural AMG + abort (pair) | 3 | 421.4 s (415.6-426.6) | -5.9 % | – | 6641 | 42433 | 197.9 s (-7.8 %) | 0 |
| spe11b_r2 | seen | neural linear-solve abort | 3 | 433.7 s (414.9-453.5) | -3.2 % | – | 6747 | 42862 | 202.6 s (-5.6 %) | 210 |
| spe11b_r2 | seen | pair + linear-solve abort | 1 | 421.7 s (421.7-421.7) | -5.9 % | -0.0 % (421.9 s) | 6765 | 42539 | 198.1 s (-7.7 %) | 95 |
| spe11b_r2 | UNSEEN | neural AMG + abort (pair) | 3 | 434.2 s (425.6-439.8) | -3.1 % | – | 6645 | 43086 | 205.1 s (-4.4 %) | 0 |
| spe11b_r2 | UNSEEN | neural linear-solve abort | 3 | 419.6 s (414.2-425.2) | -6.3 % | – | 6700 | 42761 | 197.4 s (-8.0 %) | 224 |
| spe11b_r2 | UNSEEN | pair + linear-solve abort | 1 | 416.6 s (416.6-416.6) | -7.0 % | -5.3 % (439.8 s) | 6620 | 41650 | 190.5 s (-11.2 %) | 129 |
| spe11b_r3 | – | Flow's default | 2 runs | 391.0 s (389.3-392.6) | – | – | 5191 | 29619 | 133.3 s | – |
| spe11b_r3 | seen | neural AMG + abort (pair) | 3 | 409.2 s (399.7-417.1) | +4.7 % | – | 5298 | 29774 | 138.8 s (+4.2 %) | 0 |
| spe11b_r3 | seen | neural linear-solve abort | 1 | 410.2 s (410.2-410.2) | +4.9 % | – | 5279 | 29779 | 136.1 s (+2.1 %) | 34 |
| spe11b_r3 | UNSEEN | neural AMG + abort (pair) | 3 | 403.4 s (400.9-406.3) | +3.2 % | – | 5254 | 29689 | 137.1 s (+2.9 %) | 0 |
| spe11b_r3 | UNSEEN | neural linear-solve abort | 1 | 406.0 s (406.0-406.0) | +3.8 % | – | 5303 | 29920 | 138.0 s (+3.6 %) | 33 |
run                           ended its saved direct s direct % wall change path part
spe11a_la_s0                    165      1525      2.3     1.2%       -7.0%     -5.7%
spe11a_la_s0_unseen             126      1118      1.7     0.9%       -7.2%     -6.3%
spe11a_la_s1                    167      1434      2.2     1.2%       -5.1%     -3.9%
spe11a_la_s1_unseen             160      1718      2.5     1.3%       -5.3%     -4.0%
spe11a_la_s2                    163      1579      2.4     1.3%       -5.6%     -4.3%
spe11a_la_s2_unseen             151      1479      2.3     1.2%       -7.3%     -6.1%
spe11b_la_s0                     98      1279      4.9     2.6%       -1.2%     +1.4%
spe11b_la_s0_unseen              89       929      3.5     1.9%       -2.1%     -0.2%
spe11b_la_s1                    113      1406      5.2     2.8%       -3.5%     -0.7%
spe11b_la_s1_unseen              99      1154      4.2     2.3%       -3.1%     -0.8%
spe11b_la_s2                     98      1248      4.6     2.5%       -2.0%     +0.6%
spe11b_la_s2_unseen              98       956      3.4     1.9%       -5.6%     -3.7%
spe11b_r2_la_s0                 185      2054      9.5     2.1%       -7.4%     -5.3%
spe11b_r2_la_s0_unseen          247      2134     10.0     2.2%       -5.1%     -2.9%
spe11b_r2_la_s1                 229      2226     10.7     2.4%       +1.2%     +3.6%
spe11b_r2_la_s1_unseen          221      2142      9.9     2.2%       -6.4%     -4.2%
spe11b_r2_la_s2                 217      2283     10.9     2.4%       -3.4%     -1.0%
spe11b_r2_la_s2_unseen          205      1564      7.1     1.6%       -7.6%     -6.0%
spe11b_r3_la_s0                  34       368      1.7     0.4%       +4.9%     +5.3%
spe11b_r3_la_s0_unseen           33       315      1.5     0.4%       +3.8%     +4.2%
