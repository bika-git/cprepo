# Neural choice experiment

The timing model predicts the change in full deck runtime from changing only
the first AMG rebuild. Revised handles subsequent rebuilds and the same
unanimous 3/3 abort model is used throughout each comparison.

The training records contain 37 runs across 11 deck and fold combinations.
The all5 timing predictor uses SPE9, Norne and Smeaheia. Each SPE11 holdout adds
the other SPE11 deck under that fold's Revised and abort models. The four
startup states and measured full deck scoring inputs are saved separately.
Earlier SPE11 benchmark results informed the experiment design.

The neural predictor chose Revised in all four SPE11 cases. The published
tally scores those choices using the matching full deck measurements.
The separate seen SPE11A tuned-first comparison is under
`action_3/spe11a/all5/`.

Run from this directory with Python 3.12.3, NumPy 1.26.4 and SciPy 1.11.4:

```sh
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 reproduce.py /tmp/neural-choice
```

This refits both predictors and regenerates the tally using saved timings.
Add `--score` to score the archived decisions without refitting. The command
does not invoke Flow. The fitted neural weights, input scaling and uncertainty
margin for each fold are in `neural_weights.json`. Action indices encode
damping (1.0, 1.3, 1.6) and coarsening target (1200, 600, 300) in that order,
with the target varying fastest. The neural input appends the damping and
target indices divided by two to the normalized solver features.
