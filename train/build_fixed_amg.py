#!/usr/bin/env python3
"""Fixed AMG settings as model files: a neural AMG model file that recommends one setting of the pressure AMG
(prolongation damping and coarsening target) at every rebuild of the CPR preconditioner, whatever the solver's
state.  Used by the SPE11A and SPE11B tables (bench_spe11_tables.sh, arms fixed and fixed_abort): Flow reads
the file like any neural AMG model, so the run keeps Flow's own fallback to the default setting after a
failed linear solve, as the neural AMG models do.

Nothing is trained here.  The file has one dense layer from one input (input 9 of Flow's list, with weight
zero) to the nine settings; the bias is 1 for the chosen setting and 0 for the others, so the chosen setting
wins by a gain of 1 (Flow applies a setting other than its default when the gain exceeds 0.05).  The nine
outputs are damping-major: index = 3 x (damping 1.0, 1.3, 1.6) + (target 1200, 600, 300).

Usage: build_fixed_amg.py AMG_DIR [pd<damping>_ct<target> ...]   (default: pd1.3_ct1200 pd1.6_ct600)
Writes AMG_DIR/fixed_pd<damping>_ct<target>.model and .model.meta.  Needs numpy.
"""
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'programs'))
from train_cpr_policy import export_binary_fallback  # noqa: E402

DAMPINGS = ('1.0', '1.3', '1.6')
TARGETS = ('1200', '600', '300')
SETTINGS = ['pd1.3_ct1200', 'pd1.6_ct600']
META = '# Constant AMG recommendation; input 9 has zero weight.\nlayout 9\n'


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for setting in sys.argv[2:] or SETTINGS:
        try:
            damping, target = setting[2:].split('_ct')
            index = 3 * DAMPINGS.index(damping) + TARGETS.index(target)
        except ValueError:
            sys.exit(f'unknown setting {setting}: pd<damping>_ct<target>, damping {DAMPINGS}, target {TARGETS}')
        weights = np.zeros((9, 1), dtype=np.float32)
        bias = np.zeros(9, dtype=np.float32)
        bias[index] = 1.0
        path = folder / f'fixed_{setting}.model'
        export_binary_fallback(SimpleNamespace(weights=[weights], biases=[bias], activation='relu'), str(path))
        Path(str(path) + '.meta').write_text(META)


if __name__ == '__main__':
    main()
