#!/usr/bin/env python3
"""Three-of-three (unanimous) neural abort models: one Flow model file per training set that returns the
lowest of the three seed models' outputs (neural_models/lodo/abort/cnv_lodo_<set>_s0, _s1, _s2).  At
threshold 0.95 Flow gives up a Newton attempt only when all three seed models are above 0.95.

Nothing is trained here.  The file has the seed models' format and input layout (CNV residual, 14 inputs),
with four dense layers, 14 -> 48 -> 5 -> 3 -> 1:
  1. the three seeds' hidden layers side by side (3 x 16 ReLU units, weights copied);
  2. the seed outputs a (s0) and c (s2) as ReLU pairs (+a, -a, +c, -c) and ReLU(a - b), b = s1;
  3. +c, -c and ReLU(c - min(a, b)), with min(a, b) = a - ReLU(a - b);
  4. min(a, b, c) = c - ReLU(c - min(a, b)).
The .meta file is the seeds' (the same for the three; checked).

Usage: build_unanimous_abort.py OUT_DIR [set ...]      (sets default to all six)
Writes OUT_DIR/cnv_lodo_<set>_unanimous.model and .model.meta, then reads every written file back and
compares it with the lowest of the three seed outputs on random inputs.  The files in
neural_models/lodo/abort were made this way; see README.md for the check against them.
"""
import struct
import sys
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[3]
SEEDS = REPO / 'neural_models/lodo/abort'
SETS = ['all5', 'noNORNE', 'noSMEAHEIA', 'noSPE11A', 'noSPE11B', 'noSPE9']
DENSE, LINEAR, RELU = 3, 1, 2


def read_model(path):
    """[(W (in, out), b (out,), activation)] as stored, in single precision."""
    data = Path(path).read_bytes()
    off = 0

    def ints(n):
        nonlocal off
        v = struct.unpack_from(f'<{n}I', data, off)
        off += 4 * n
        return v

    def floats(n):
        nonlocal off
        v = np.frombuffer(data, dtype='<f4', count=n, offset=off)
        off += 4 * n
        return v

    (n_layers,) = ints(1)
    layers = []
    for _ in range(n_layers):
        kind, n_in, n_out, n_bias = ints(4)
        assert kind == DENSE and n_bias == n_out, (path, kind, n_in, n_out, n_bias)
        W = floats(n_in * n_out).reshape(n_in, n_out)
        b = floats(n_bias)
        (act,) = ints(1)
        assert act in (LINEAR, RELU), (path, act)
        layers.append((W, b, act))
    assert off == len(data), (path, off, len(data))
    return layers


def forward(layers, x):
    x = np.asarray(x, np.float64)
    for W, b, act in layers:
        x = x @ W.astype(np.float64) + b
        if act == RELU:
            x = np.maximum(x, 0.0)
    return x[:, 0]


def write_model(path, layers):
    with open(path, 'wb') as f:
        f.write(struct.pack('<I', len(layers)))
        for W, b, act in layers:
            n_in, n_out = W.shape
            f.write(struct.pack('<4I', DENSE, n_in, n_out, n_out))
            f.write(np.ascontiguousarray(W, dtype='<f4').tobytes())
            f.write(np.asarray(b, dtype='<f4').tobytes())
            f.write(struct.pack('<I', act))


def unanimous(seeds):
    for layers in seeds:
        assert len(layers) == 2 and layers[0][2] == RELU and layers[1][2] == LINEAR
        assert layers[0][0].shape == seeds[0][0][0].shape and layers[1][0].shape[1] == 1
    hidden = [layers[0][0].shape[1] for layers in seeds]
    W1 = np.concatenate([layers[0][0] for layers in seeds], axis=1)
    b1 = np.concatenate([layers[0][1] for layers in seeds])
    # each seed's output weights sit at its own hidden units; columns +a, -a, +c, -c, a - b
    at = np.cumsum([0] + hidden)
    part = [slice(at[s], at[s + 1]) for s in range(3)]
    w = [layers[1][0][:, 0] for layers in seeds]
    ba, bb, bc = [layers[1][1][0] for layers in seeds]
    W2 = np.zeros((sum(hidden), 5), np.float32)
    W2[part[0], 0], W2[part[0], 1] = w[0], -w[0]
    W2[part[2], 2], W2[part[2], 3] = w[2], -w[2]
    W2[part[0], 4], W2[part[1], 4] = w[0], -w[1]
    b2 = np.array([ba, -ba, bc, -bc, ba - bb], np.float32)
    W3 = np.array([[0, 0, -1], [0, 0, 1], [1, 0, 1], [0, 1, -1], [0, 0, 1]], np.float32)
    W4 = np.array([[1], [-1], [-1]], np.float32)
    return [(W1, b1, RELU), (W2, b2, RELU), (W3, np.zeros(3, np.float32), RELU),
            (W4, np.zeros(1, np.float32), LINEAR)]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(0)
    for name in sys.argv[2:] or SETS:
        files = [SEEDS / f'cnv_lodo_{name}_s{s}.model' for s in range(3)]
        metas = {Path(f'{f}.meta').read_text() for f in files}
        assert len(metas) == 1, f'{name}: the seed .meta files differ'
        seeds = [read_model(f) for f in files]
        target = out / f'cnv_lodo_{name}_unanimous.model'
        write_model(target, unanimous(seeds))
        Path(f'{target}.meta').write_text(metas.pop())
        n_in = seeds[0][0][0].shape[0]
        x = np.concatenate([rng.normal(size=(100000, n_in)), rng.normal(scale=10.0, size=(100000, n_in)),
                            rng.uniform(-50, 50, size=(100000, n_in))])
        z = np.stack([forward(s, x) for s in seeds], axis=1)
        want, got = z.min(axis=1), forward(read_model(target), x)
        err = np.max(np.abs(got - want) / np.maximum(1.0, np.abs(want)))
        limit = np.log(0.95 / 0.05)
        votes = (z > limit).all(axis=1)
        agree = np.mean((got > limit) == votes)
        print(f'{name}: {target.stat().st_size} bytes, largest relative difference from the lowest seed output '
              f'{err:.1e}, same decision as the three-of-three vote on {100 * agree:.4f} % of {len(x)} inputs '
              f'(all three above 0.95 on {100 * votes.mean():.1f} %)')
        assert err < 1e-4, name


if __name__ == '__main__':
    main()
