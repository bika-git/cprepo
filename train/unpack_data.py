#!/usr/bin/env python3
"""Unpack the training data and check every file against the checksum list.

  unpack_data.py ARCHIVE MANIFEST DEST

ARCHIVE   data/training_data.tar.xz: the recorded Flow output the models are trained from
MANIFEST  data/MANIFEST.sha256: sha256 and path of every file of the archive
DEST      folder to unpack into (train.sh's WORK)

Only the files of MANIFEST are written, each checked against its sha256.  A DEST that holds them all
already is only checked.  Exit code 0 = every file is there and matches.
Python 3.8 or later, standard library only (its lzma module; without it, the system's tar is used).
"""
import hashlib
import os
import subprocess
import sys
import tarfile


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def read_manifest(path):
    want = {}
    for line in open(path):
        if line.strip():
            digest, name = line.rstrip("\n").split("  ", 1)
            parts = name.split("/")
            if os.path.isabs(name) or ".." in parts:
                sys.exit(f"unpack_data.py: unsafe path in {path}: {name}")
            want[name] = digest
    return want


def check(want, dest):
    """Names of the files that are missing or differ."""
    return [n for n, d in want.items()
            if not os.path.isfile(os.path.join(dest, n)) or sha256_of(os.path.join(dest, n)) != d]


def unpack(archive, want, dest):
    try:
        import lzma  # noqa: F401
    except ImportError:   # a Python built without lzma: the system's tar and xz
        os.makedirs(dest, exist_ok=True)
        subprocess.run(["tar", "-xJf", archive, "-C", dest], check=True)
        return
    with tarfile.open(archive, "r:xz") as tf:
        for member in tf:
            if not member.isfile() or member.name not in want:
                continue
            target = os.path.join(dest, member.name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            src = tf.extractfile(member)
            with open(target + ".part", "wb") as out:
                for block in iter(lambda: src.read(1 << 20), b""):
                    out.write(block)
            os.replace(target + ".part", target)


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    archive, manifest, dest = sys.argv[1:]
    want = read_manifest(manifest)
    bad = check(want, dest) if os.path.isdir(dest) else list(want)
    if bad:
        print(f"training data: unpacking {os.path.basename(archive)} into {dest}", flush=True)
        unpack(archive, want, dest)
        bad = check(want, dest)
    if bad:
        print(f"training data: {len(bad)} of {len(want)} files are missing or differ from {manifest}:", file=sys.stderr)
        for name in bad[:20]:
            print(f"  {name}", file=sys.stderr)
        sys.exit(1)
    size = sum(os.path.getsize(os.path.join(dest, n)) for n in want)
    print(f"training data: {len(want)} files, {size / 1e6:.0f} MB, in {dest}; every sha256 matches {os.path.basename(manifest)}")


if __name__ == "__main__":
    main()
