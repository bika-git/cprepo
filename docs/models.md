# How the models work

Two small neural networks act inside OPM Flow's linear solver. This page says when each one is asked,
what it sees, what it answers and what it was trained on. `models/README.md` lists the model files,
`train/README.md` the training data and recipes, `docs/results_analysis.md` what the models do in the
table and why.

## Where they sit in Flow

Flow advances the simulation in time steps. For each step it makes an *attempt*: a Newton iteration that
solves one linear system per Newton iteration. The linear solver is a Krylov method (at most 20 iterations)
with the CPR preconditioner, whose pressure stage is an algebraic multigrid (AMG). An attempt fails when a
linear solve does not converge in its 20 iterations or when Newton reaches its iteration limit; Flow then
throws the attempt away, cuts the time step and tries again. The work of a failed attempt is lost.

The models touch two things only:

- the **neural AMG model** sets two numbers of the pressure AMG each time Flow rebuilds it;
- the **neural abort model** ends an attempt early when it expects the attempt to fail anyway.

Flow's convergence tests, tolerances, time-step control and the 20-iteration limit of the linear solver
are never changed. A run with the models still converges every accepted time step by Flow's own criteria;
what changes is the path of time steps taken to get there.

## The neural AMG model

**When.** Each time Flow rebuilds the pressure AMG, by default at every 30th linear solve. SPE9 has 8 such
rebuilds in a run, SPE11A a few hundred.

**What it chooses.** One of nine settings: the prolongation damping (1.0, 1.3 or 1.6) and the coarsening
target (1200, 600 or 300 unknowns on the coarsest level). Flow's default is damping 1.0, target 1200. The
setting stays until the next rebuild.

**What it sees.** Five numbers that describe the state of the nonlinear solve at that moment:

| Input | Meaning |
|---|---|
| time-step length | log10 of the step in days |
| change of the step length | this step / the step before |
| CNV | Flow's convergence value (largest scaled residual of a cell) over its tolerance, log10 |
| CNV contraction | CNV / its value at the Newton iteration before, log10 |
| Newton iteration | the number of the current Newton iteration |

All five are global quantities of the run, so they do not depend on how the grid is split over MPI ranks.
The model does not see the grid size, the kind of deck, the matrix or the number of ranks.

**What it answers.** For each of the nine settings, the cost it expects for the stretch until the next
rebuild, relative to Flow's default setting. Flow takes the cheapest one, and leaves the default in place
unless the expected saving is at least 5 % (`OPM_NEURAL_CPR_MIN_GAIN=0.05`).

**What it learned from.** *Sweeps*: every training deck run 27 times, three times with each of the nine
settings held fixed for the whole run, with the time of every linear solve logged. From these the trainer
works out what a stretch of the run costs under each setting. The cost includes the extra Newton iterations
a setting causes, because a cheaper but less accurate pressure solve can make Newton need more iterations.

**Seeds.** One model file holds three networks trained from three random starts and returns the mean of
their outputs. The table's seeds 0, 1 and 2 are three such files (nine networks in all).

## The neural abort model

**When.** Before every linear solve inside a time-step attempt, that is once per Newton iteration.

**What it sees.** 14 numbers about the attempt so far (the exact list is in each model's `.meta` file):

- the Newton iteration number, and the Newton iterations of the previous step;
- whether this attempt follows a cut, how many cuts in a row, and how the step length changed;
- the linear iterations of the last solve and the most any solve of this attempt took;
- how many solves ago the preconditioner was rebuilt;
- five numbers on the CNV: its level, its level against the start of the attempt, its last change, its
  level against the best so far, and the share of iterations in which it went up.

**What it answers.** The probability that the attempt will end cut. Above 0.95 Flow fails the linear solve
at once and cuts the time step, exactly as after any failed attempt, instead of first spending the
remaining Newton iterations and linear solves. Below 0.95 nothing happens. In a run without failed
attempts the model usually never fires, and the run is then identical to Flow's default.

**What it learned from.** The debug logs of the same sweep runs: every Newton iteration of every attempt,
labelled with whether the attempt was cut in the end.

**Three of three.** The table's "Pure neural" and "Neural, tuned fallback" columns use one file that holds the
three abort seed models and returns the lowest of their outputs: Flow gives up only when all three agree.
It gives up less often than a single seed model and is less likely to end an attempt that would have
converged.

## The neural AMG model with a tuned fallback ("Neural, tuned fallback")

The neural AMG model does well on decks like the ones it was trained on and can cost time on others
(`docs/results_analysis.md`). Neural with tuned fallback puts a check in front of it.

**The check.** Three numbers describe the linear system: nonzeros per matrix row, block size, number of
phases. They are the same at every rebuild of a run, so a run takes one branch from start to end.

- If the system looks like one of the training decks, the Seed 0 neural AMG model decides, with its
  weights unchanged. On such a deck Neural with tuned fallback and Pure neural are the same run.
- If not, a fallback decides: either one fixed setting (damping 1.3, target 1200) or Flow's default,
  whichever the nearest training decks suggest is better.

**What is learned and what is designed.** Fitted from recorded runs: how far a system may be from a
training deck and still count as familiar, and when the fixed setting is the better fallback. Chosen by
hand: the three numbers of the check, and the one fixed setting. In that sense the fallback is a rule with
fitted numbers, in the same way as Flow's default is a setting chosen by hand.

**Rank count.** Nonzeros per row is taken from each rank's local matrix, so it changes a little with the
number of ranks. On SPE9 at 4 ranks the check answers "unfamiliar" and the run takes Flow's default
setting, where at 32 ranks it uses the Seed 0 model.

## Seeing what the models did in a run

Flow's debug file (`<CASE>.DBG` in the run folder) has one line per decision:

```
NeuralCprPolicy AMG decision damping=1.300000 coarsenTarget=300 gain=0.358636
NeuralAbortPolicy: giving up ...
```

`TABLE.md` counts them for every run: "AMG picks changed" = rebuilds at which the setting is not Flow's
default; "give-ups" = attempts the abort model ended.
