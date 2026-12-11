#!/usr/bin/env python3
"""Compare model files with a checksum list.

  check_models.py DIR [LIST]

DIR    a models folder: amg/ and abort/ with .model and .model.meta files (models/ of this repository,
       or OUT/models of train_neural_cpr.sh)
LIST   md5 and path of every file to check (default: models/md5.txt of this repository: the 56 models of
       the tables and their .meta files)

Prints how many files of LIST are identical in DIR and names the ones that differ or are missing.  For a
model that differs from the one in the folder of LIST, it also prints the largest difference between the
two files' numbers (the file is a list of 4-byte numbers: layer sizes and weights), which tells a
last-digit difference from another model.  Exit code 0 = every file identical.
Python 3.8 or later, standard library only.
"""
import array
import hashlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def md5_of(path):
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


def largest_difference(a, b):
    """Largest absolute difference of two model files read as 4-byte floats, or None if they do not
    line up (another size, or not on a little-endian machine's float layout)."""
    x, y = open(a, "rb").read(), open(b, "rb").read()
    if len(x) != len(y) or len(x) % 4:
        return None
    u, v = array.array("f"), array.array("f")
    u.frombytes(x)
    v.frombytes(y)
    return max((abs(p - q) for p, q in zip(u, v) if p == p and q == q), default=0.0)


def main():
    args = sys.argv[1:]
    if len(args) not in (1, 2):
        sys.exit(__doc__)
    folder = args[0]
    listing = args[1] if len(args) == 2 else os.path.join(os.path.dirname(HERE), "models", "md5.txt")
    reference = os.path.dirname(os.path.abspath(listing))
    want = [line.rstrip("\n").split("  ", 1) for line in open(listing) if line.strip()]
    same, differ, missing = 0, [], []
    for digest, name in want:
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            missing.append(name)
        elif md5_of(path) == digest:
            same += 1
        else:
            note = ""
            ref = os.path.join(reference, name)
            if name.endswith(".model") and os.path.isfile(ref) and os.path.abspath(ref) != os.path.abspath(path):
                d = largest_difference(path, ref)
                note = " (another size)" if d is None else f" (largest difference of a number: {d:.1e})"
            differ.append(name + note)
    print(f"{same} of {len(want)} files in {folder} are identical to {listing}")
    for title, names in (("differ", differ), ("missing", missing)):
        if names:
            print(f"{title}: {len(names)}")
            for name in names:
                print(f"  {name}")
    sys.exit(0 if same == len(want) else 1)


if __name__ == "__main__":
    main()
