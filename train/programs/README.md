# Training programs

The programs that `../train.sh` and `../train_reliability_selector.py` run, copied unchanged from
`doc/neural_cpr/` of opm-simulators at the commit `setup_bench_env.sh` builds Flow from
(github.com/bika-git/opm-simulators, dfe494fdd), so that retraining needs no opm-simulators checkout.
They are distributed under the licence of opm-simulators (GNU General Public License, version 3 or later).

| File | Used for |
|---|---|
| `train_cpr_amg_policy.py` | trains the neural AMG model (needs `train_cpr_cost.py`, `train_cpr_policy.py`, `collect_sweep_labels.py`, `continual.py`) |
| `train_abort_policy.py` | trains the neural abort model (needs `abort_feasibility.py`, `parse_attempts.py`, `train_cpr_policy.py`, `continual.py`) |
| `eval_model.py` | reads a model file and evaluates it; `../train_reliability_selector.py` checks its output with it |

The other programs of `doc/neural_cpr/` (the sweep driver, the trainers of models that are not in the
table) are not copied. Each program explains itself at its top and with `--help`.
