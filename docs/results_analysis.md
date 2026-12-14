# What the table shows, and why

An analysis of the results of `bench_neural_cpr_table.sh`: where the neural models save time, where they
cost time, and the reasons as far as the runs show them. `docs/models.md` explains the models themselves.

The numbers are from runs on one machine (4 x 18 cores; 32 MPI ranks x 2 threads, pinned), 8 to 10
December 2026, with Flow built from the commit that `setup_bench_env.sh` pins. A table made on another
machine has other wall times. Statements marked *hypothesis* fit the runs but were not tested on their own.

## The results

Change of the wall time (setup + simulation) against Flow's default; in brackets the change of the Newton
iterations. "=" means the model never acted and the run is Flow's default. AMG alone and abort alone: mean
of three seeds against the mean of three default runs. Pure neural and Neural with tuned fallback: one or two runs.

| Deck | Models | Default: wall, failed attempts (linear / Newton), linear its per Newton | AMG alone | abort alone | Pure neural | Neural, tuned fallback |
|---|---|---|---:|---:|---:|---:|
| SPE9 | seen | 3.1 s, 0 / 0, 1.8 | −13.3 % (+0.0) | = | −12.4 % | −11.7 % |
| SPE9 | **unseen** | | −4.8 % (+0.1) | = | −4.4 % | — |
| SPE10 MOD01-01 | **unseen** (test deck) | 13.0 s, 0 / 0, 2.6 | −7.9 % (+1.6) | = | −11.4 % | −2.1 % |
| Norne MSW | **unseen** (test deck) | 53.7 s, 1 / 7, 3.2 | −10.0 % (−5.3) | −11.3 % (−14.0) | −18.9 % | −18.8 % |
| Norne | seen | 58.9 s, 0 / 0, 2.3 | −4.8 % (+5.1) | = | −5.9 % | −6.1 % |
| Norne | **unseen** | | +1.9 % (+7.5) | = | −1.9 % | — |
| Smeaheia | seen | 57.9 s, 0 / 10, 0.8 | +3.4 % (+1.4) | +2.0 % (+2.4) | +3.3 % | +4.6 % |
| Smeaheia | **unseen** | | +11.5 % (+14.4) | +0.9 % (+0.9) | +13.4 % | — |
| SPE11A | seen | 170.5 s, 231 / 30, 5.8 | −30.1 % (−21.6) | −17.3 % (−13.0) | −39.9 % | −40.2 % |
| SPE11A | **unseen** | | −10.9 % (−3.1) | −12.8 % (−10.9) | −13.0 % | −26.7 % |
| SPE11B | seen | 165.6 s, 129 / 0, 6.4 | −6.8 % (−0.2) | −4.1 % (+0.2) | −13.2 % | −13.5 % |
| SPE11B | **unseen** | | −2.5 % (+0.4) | −7.3 % (−2.2) | −3.1 % | −10.1 % |
| Sleipner | **unseen** (test deck) | 555.2 s, 0 / 21, 0.3 | +7.1 % (+7.8) | −4.2 % (−5.5) | +4.4 % | +3.4 % |

"Failed attempts" = time-step attempts Flow threw away, because a linear solve did not converge in its 20
iterations (linear) or because Newton reached its limit (Newton). "Linear its per Newton" = linear
iterations of the whole run / Newton iterations: how hard the linear systems are for Flow's default solver.

In short: large gains on the two SPE11 decks, moderate gains on SPE9, SPE10 MOD01-01, Norne and Norne MSW,
losses on Smeaheia and Sleipner. Seen rows are better than unseen rows for the AMG model, much less so for
the abort model.

## The neural AMG model gains in two different ways

**1. It rescues linear solves that fail (SPE11A, SPE11B).** With Flow's default AMG setting, 231 attempts of
SPE11A and 129 of SPE11B end because the linear solve does not converge within 20 iterations; the whole
attempt is then lost. A stronger prolongation damping or a smaller coarse level makes more of these solves
converge. Fewer attempts are thrown away, so the run needs fewer Newton iterations (SPE11A seen: −21.6 %)
and less time (−30.1 %). The sweeps of the training data show the limit of this: even the best single
setting still leaves 130 of the 231 failing solves on SPE11A and 89 of the 129 on SPE11B.

**2. It makes each solve cheaper on decks that never fail (SPE9, SPE10 MOD01-01, Norne).** Here the Newton
iterations stay the same or rise a little, and the time still falls by 5 to 13 %. The saving is in the
set-up of the preconditioner. On SPE9 the model picks the coarsening target 300 at all eight rebuilds, and
the set-up time of the linear solver falls from 0.94 s to 0.59 s in a run of 2.7 s; on Norne it falls from
12.5 s to 8.7 s in a run of 56 s, which more than pays for 5 % more Newton iterations.

## Why the AMG model costs time on Smeaheia and Sleipner

On these two decks Flow's default needs less than one linear iteration per Newton step: most solves are
finished after the first application of the preconditioner (on Sleipner four solves out of five). There is
nothing left to save inside a solve. A different AMG setting still changes the solution of each solve a
little, Newton takes another path, and that path is longer: Newton +14.4 % on unseen Smeaheia, +7.8 % on
Sleipner.

The effect of one fixed stronger setting (damping 1.3, target 1200, with the three-of-three abort model of set `all5`)
follows the same order, from the hardest linear systems to the easiest:

| Deck | Linear its per Newton, default | Fixed 1.3 / 1200: change of the wall time |
|---|---:|---:|
| SPE10 MOD02-01 (not in the table) | 6.5 | −21.8 % |
| SPE11B | 6.4 | −7.0 % |
| SPE11A | 5.8 | −30.6 % |
| Norne MSW | 3.2 | −2.2 % |
| SPE10 MOD01-01 | 2.6 | −2.9 % |
| Norne | 2.3 | +4.2 % |
| SPE9 | 1.8 | +1.0 % |
| Smeaheia | 0.8 | +21.4 % |
| Sleipner | 0.3 | +41.1 % |

*Hypothesis:* a stronger AMG setting pays where the default solver works hard (about five or more linear
iterations per Newton step, or failing solves) and costs where it hardly works at all. The neural AMG
model does not see this number. Its five inputs describe the nonlinear state (time step, CNV, Newton
iteration), not the linear system, so on a deck unlike its training decks it applies what paid elsewhere.
With Smeaheia in the training the loss shrinks from +11.5 % to +3.4 %, but does not vanish.

## The neural abort model acts only where attempts fail

- **No failed attempts, no effect.** On SPE9, SPE10 MOD01-01 and Norne the model never fires and the runs
  are Flow's default, iteration for iteration.
- **It saves the rest of an attempt that is going to fail.** Norne MSW has seven attempts that run to
  Newton's limit before Flow cuts the step; ending them early saves 14 % of the Newton iterations and 11 %
  of the time. On SPE11A it saves 13 to 17 %, on SPE11B 4 to 7 %, on Sleipner 4 %.
- **Its ceiling is the time spent in failed attempts.** It cannot make an attempt converge; it only stops
  paying for one that will not. On SPE11B about one sixth of the simulation time is in failed attempts.
- **Its risk is a false alarm.** If it ends an attempt that would have converged, Flow cuts a time step it
  did not need to cut. On Smeaheia it gains nothing (+1 to +2 %, within noise): the failing attempts there
  are long flat stretches of the CNV, which are hard to tell from slow convergence (*hypothesis*).
- **It transfers better than the AMG model.** Unseen and seen rows are close (SPE11A −12.8 % against
  −17.3 %; on SPE11B the unseen row is even ahead, within noise). *Hypothesis:* its inputs describe the
  shape of convergence inside one attempt, which looks alike on different decks, while the best AMG setting
  is a property of the deck.

**Together.** The two models remove different waste, so their gains nearly add up: the AMG model avoids
failures, the abort model shortens the ones that remain. SPE11A seen: −30 % and −17 % alone, −40 % together;
Norne MSW: −10 % and −11 % alone, −19 % together.

## Seen against unseen

| Deck | AMG alone, seen | AMG alone, unseen |
|---|---:|---:|
| SPE11A | −30.1 % | −10.9 % |
| SPE9 | −13.3 % | −4.8 % |
| SPE11B | −6.8 % | −2.5 % |
| Norne | −4.8 % | +1.9 % |
| Smeaheia | +3.4 % | +11.5 % |

The AMG model is always worse on a deck it was not trained on. There are five training decks and they are
unlike each other, so leaving one out removes the only example of its kind. SPE11A is the clearest case:
it is the only training deck on which damping 1.6 pays. The three seed models trained with SPE11A pick
damping 1.6 at 93 to 97 % of its rebuilds. The three trained without it pick 1.6 at 11 %, 18 % and 0 %, and
they do not agree with each other either: two of them stay at damping 1.0 at seven rebuilds out of eight,
the third takes 1.3 at 72 %.

What this means for a new deck: expect the unseen rows, not the seen ones.

## Pure neural against Neural with tuned fallback

Neural with tuned fallback is Pure neural with a check in front of the AMG model (`docs/models.md`): on a linear system
that looks like a training deck the same network decides; otherwise a fallback does.

- **Same decisions, same result** wherever the check says "familiar": every seen row, Norne MSW and
  Sleipner (whose matrix looks like Smeaheia's). The small differences in the table are timing noise.
- **Better on unseen SPE11A and SPE11B** (−26.7 % against −13.0 %, −10.1 % against −3.1 %). The check says
  "unfamiliar" and the fallback takes the fixed setting 1.3 / 1200. So on these two rows the gain of
  Neural with tuned fallback comes from one fixed AMG setting and the abort model, not from the AMG network. The
  fallback knows that this setting pays because the other SPE11 deck is in the training.
- **Worse on SPE10 MOD01-01** (−2.1 % against −11.4 %). The check says "unfamiliar" and takes the fixed
  setting, where the network would have done better.
- **No protection on Sleipner.** It counts as familiar, the network decides, and the run is 3 to 4 %
  slower. The check tells decks apart by the shape of their matrix, not by how hard their linear systems
  are.

## How much of a difference is real

- Iteration counts repeat exactly from run to run. Wall times do not: the same run varies by 1 to 5 %.
- On the SPE11 decks a small change early in the run leads to another sequence of time steps, and the
  wall time of otherwise equal set-ups moves by about ±5 %.
- Seeds differ too: on Norne MSW the three AMG seed models give −9 %, −2 % and −19 %.
- Pure neural and Neural with tuned fallback are single models with one or two runs per cell.

Differences below about 5 % should not be read as a result. That covers Smeaheia seen (+2 to +5 %), the
order of the two SPE11B abort rows and every difference between Pure neural and Neural with tuned fallback on a seen
row.

## Outside the table: one more test deck

The Statoil sector deck of the Smeaheia dataset (in no training set; one run each, same machine and
launch): Neural with tuned fallback is 11 % slower than Flow's default. Flow's default has 26 failed attempts there; the
run with the models has 44, of which 28 are attempts the abort model ended. Most likely this is the
false-alarm case of the abort model; the two models were not run separately on this deck.

## What to expect on a deck of your own

A run of Flow's default already tells most of it (`TABLE.md` lists these numbers for every run). A rule of
thumb from the nine decks above, not a tested rule:

| Flow's default shows | Expect |
|---|---|
| linear-solver failures, or about five or more linear iterations per Newton step | the AMG model helps; this is where the large gains are |
| two to three linear iterations per Newton step, no failures | a few per cent from the AMG model, less on an unseen kind of deck |
| less than one linear iteration per Newton step | the AMG model can only cost time; use the abort model alone or nothing |
| attempts that fail at Newton's limit | the abort model can save part of them, and can cost a little |
| no failed attempts | the abort model does nothing |

## Limits

- Five training decks. Every statement about unseen decks rests on leaving one of five out, and on three
  test decks.
- All runs at 32 ranks on one machine. The models' inputs do not depend on the rank count, the iteration
  counts of a run do, and the check of Neural with tuned fallback does a little (`docs/models.md`).
- The AMG model chooses among nine settings of two AMG numbers. Other parts of the preconditioner were
  not varied.
- The results of a run with the models are those of another time-step path through the same equations and
  tolerances. They were compared with Flow's default, not with a converged reference.
