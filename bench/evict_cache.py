#!/usr/bin/env python3
"""Drop the page cache of the files under the given folders (Linux).

bench/run_one.sh calls it before every run with the folder of the earlier runs' output.  Why: on a
machine whose memory is full of file cache, with nothing free on some NUMA nodes, the memory of a Flow
rank lands on another node than its cores, and memory-bound decks (Sleipner) run up to 40 % slower for
identical work.  This asks the kernel (posix_fadvise DONTNEED) to drop the cached pages of the files.
Nothing on disk changes; only clean pages are dropped; files written in the last <min_age> seconds are
left alone.  On a system without posix_fadvise (macOS) it does nothing.

  evict_cache.py [--min-age S] DIR ...
"""
import os
import sys
import time

if not hasattr(os, "posix_fadvise"):
    sys.exit(0)
args = sys.argv[1:]
min_age = 0
if args[:1] == ["--min-age"]:
    min_age = float(args[1])
    args = args[2:]
now = time.time()
done = 0
for top in args:
    for root, dirs, files in os.walk(top):
        for fn in files:
            p = os.path.join(root, fn)
            try:
                st = os.stat(p)
                if st.st_size < 1_000_000 or now - st.st_mtime < min_age:
                    continue
                fd = os.open(p, os.O_RDONLY)
                try:
                    os.posix_fadvise(fd, 0, 0, os.POSIX_FADV_DONTNEED)
                finally:
                    os.close(fd)
                done += st.st_size
            except OSError:
                pass
print(f"evict_cache: asked the kernel to drop the cache of {done / 1e9:.0f} GB of files")
