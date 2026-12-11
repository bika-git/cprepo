#!/usr/bin/env python3
"""Two-of-three (majority) neural abort models: one Flow model file per training set that returns the
median of the three seed models' outputs (cnv_lodo_<set>_s0, _s1, _s2).  At threshold 0.95 Flow gives up
on a time-step attempt when at least two of the three seed models are above 0.95 (the median is above the
threshold exactly when two of the three are; the sigmoid is monotonic, so the median output gives the
median probability).  Used by the SPE11A and SPE11B tables (bench_spe11_tables.sh, arm abort_majority).

Nothing is trained here.  The file has the seed models' format and input layout (CNV residual, 14 inputs),
with four dense layers, 14 -> 48 -> 7 -> 4 -> 1:
  1. the three seeds' hidden layers side by side (3 x 16 ReLU units, weights copied);
  2. the seed outputs a, b, c as ReLU pairs (+a, -a, +b, -b, +c, -c) and ReLU(a - b);
  3. ReLU(+-(a + b - c)), ReLU(max(a, b) - c), ReLU(c - min(a, b)),
     with max(a, b) = b + ReLU(a - b) and min(a, b) = a - ReLU(a - b);
  4. median = a + b + c - max - min = (a + b - c) - ReLU(max(a, b) - c) + ReLU(c - min(a, b)).
The .meta file is the seeds' (the same for the three; checked).  The weights are combined in double
precision and written in single precision, as in the files the recorded runs used.

Usage: build_majority_abort.py ABORT_DIR [set ...]      (sets default to all six)
Reads ABORT_DIR/cnv_lodo_<set>_s{0,1,2}.model, writes ABORT_DIR/cnv_lodo_<set>_majority.model and
.model.meta, then reads every written file back and compares it with the median of the three seed outputs
on random inputs.  Needs numpy.
"""
import struct
import sys
from pathlib import Path

import numpy as np

SETS = ['all5', 'noNORNE', 'noSMEAHEIA', 'noSPE11A', 'noSPE11B', 'noSPE9']
DENSE, LINEAR, RELU = 3, 1, 2


def read_model(path):
    """[(W (in, out), b (out,), activation)], the numbers in double precision."""
    data = Path(path).read_bytes()
    off = 0

    def ints(n):
        nonlocal off
        v = struct.unpack_from(f'<{n}I', data, off)
        off += 4 * n
        return v

    def floats(n):
        nonlocal off
        v = np.frombuffer(data, dtype='<f4', count=n, offset=off).astype(np.float64)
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
    for W, b, act in layers:
        x = x @ W + b
        if act == RELU:
            x = np.maximum(x, 0.0)
    return x[:, 0]


def write_model(path, layers):
    with open(path, 'wb') as f:
        f.write(struct.pack('<I', len(layers)))
        for W, b, act in layers:          # W (in, out), in the seed files' order
            n_in, n_out = W.shape
            f.write(struct.pack('<4I', DENSE, n_in, n_out, n_out))
            f.write(np.ascontiguousarray(W, dtype='<f4').tobytes())
            f.write(np.asarray(b, dtype='<f4').tobytes())
            f.write(struct.pack('<I', act))


def majority(seed_layers):
    for layers in seed_layers:
        assert len(layers) == 2 and layers[0][2] == RELU and layers[1][2] == LINEAR
        assert layers[0][0].shape == seed_layers[0][0][0].shape and layers[1][0].shape[1] == 1
    hid = [l[0][0].shape[1] for l in seed_layers]
    H = sum(hid)
    # layer 1: the hidden layers side by side
    W1 = np.concatenate([l[0][0] for l in seed_layers], axis=1)
    b1 = np.concatenate([l[0][1] for l in seed_layers])
    # layer 2: each seed's output weights placed in the joint hidden vector
    w, start = [], 0
    for l, h in zip(seed_layers, hid):
        v = np.zeros(H)
        v[start:start + h] = l[1][0][:, 0]
        w.append(v)
        start += h
    bo = [l[1][1][0] for l in seed_layers]
    a, b, c = w
    ba, bb, bc = bo
    cols = [(a, ba), (-a, -ba), (b, bb), (-b, -bb), (c, bc), (-c, -bc), (a - b, ba - bb)]
    W2 = np.stack([v for v, _ in cols], axis=1)
    b2 = np.array([k for _, k in cols])
    # layer 3 on n = [a+, a-, b+, b-, c+, c-, (a-b)+]
    s_abc = np.array([1, -1, 1, -1, -1, 1, 0.0])        # a + b - c
    s_max = np.array([0, 0, 1, -1, -1, 1, 1.0])         # max(a, b) - c = b + (a-b)+ - c
    s_min = np.array([-1, 1, 0, 0, 1, -1, 1.0])         # c - min(a, b) = c - a + (a-b)+
    W3 = np.stack([s_abc, -s_abc, s_max, s_min], axis=1)
    b3 = np.zeros(4)
    W4 = np.array([[1.0], [-1.0], [-1.0], [1.0]])
    b4 = np.zeros(1)
    return [(W1, b1, RELU), (W2, b2, RELU), (W3, b3, RELU), (W4, b4, LINEAR)]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = Path(sys.argv[1])
    sets = sys.argv[2:] or SETS
    rng = np.random.default_rng(0)
    for s in sets:
        files = [folder / f'cnv_lodo_{s}_s{k}.model' for k in range(3)]
        for f in files:
            if not f.is_file():
                sys.exit(f'missing: {f}')
        metas = {Path(str(f) + '.meta').read_text() for f in files}
        if len(metas) != 1:
            sys.exit(f'{s}: the seed models have different .meta files')
        seeds = [read_model(f) for f in files]
        target = folder / f'cnv_lodo_{s}_majority.model'
        write_model(target, majority(seeds))
        Path(str(target) + '.meta').write_text(metas.pop())
        # check: the written file, read back, against the median of the three seed files
        built = read_model(target)
        n_in = seeds[0][0][0].shape[0]
        x = np.concatenate([rng.normal(size=(100000, n_in)),
                            rng.normal(scale=10.0, size=(100000, n_in)),
                            rng.uniform(-50, 50, size=(100000, n_in))])
        z = np.stack([forward(m, x) for m in seeds], axis=1)
        want = np.median(z, axis=1)
        got = forward(built, x)
        err = np.max(np.abs(got - want) / np.maximum(1.0, np.abs(want)))
        T = np.log(0.95 / 0.05)
        votes = (z > T).sum(axis=1) >= 2
        agree = np.mean((got > T) == votes)
        print(f'{s}: {target.stat().st_size} bytes, largest relative difference from the median seed output '
              f'{err:.1e}, same decision as the two-of-three vote on {100 * agree:.4f} % of {len(x)} inputs '
              f'(two or three above 0.95 on {100 * votes.mean():.1f} %)')
        if err > 1e-4:
            sys.exit(f'{s}: the written file does not return the median of the seed outputs')


if __name__ == '__main__':
    main()
