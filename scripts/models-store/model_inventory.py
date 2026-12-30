#!/usr/bin/env python3
"""The inventory of every model directory in the two places, read-only: ~/local/models (real directories, and b-line/'s
links under their own names) and the store /opt/ml-models. One line per file in the TSV given as argv[1]:
  <sha256> <size> <place: home|home-link|store> <name> <relative path>
hashed by a thread pool. Symlinked files are listed with LINK in place of their hash."""
import hashlib
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor

models, store = os.path.expanduser('~/local/models'), '/opt/ml-models'

def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(16 << 20), b''):
            h.update(b)
    return h.hexdigest()

dirs = []
for d in sorted(os.listdir(models)):
    p = os.path.join(models, d)
    if d == 'hf-cache' or not os.path.isdir(p):
        continue
    dirs.append(('home-link' if os.path.islink(p) else 'home', d, p))
bl = os.path.join(models, 'b-line')
for d in sorted(os.listdir(bl)):
    dirs.append(('home-link', 'b-line/' + d, os.path.join(bl, d)))
for d in sorted(os.listdir(store)):
    p = os.path.join(store, d)
    if os.path.isdir(p) and not os.path.islink(p):
        dirs.append(('store', d, p))

files = []
for place, name, root in dirs:
    for dp, _, fn in os.walk(root):
        for f in sorted(fn):
            fp = os.path.join(dp, f)
            files.append((place, name, os.path.relpath(fp, root), os.path.getsize(fp), fp))

t0 = time.time()
with ThreadPoolExecutor(16) as ex:
    hashes = list(ex.map(lambda t: 'LINK' if os.path.islink(t[4]) else sha256(t[4]), files))
with open(sys.argv[1], 'w', encoding='utf-8') as out:
    for t, h in zip(files, hashes):
        out.write(f'{h}\t{t[3]}\t{t[0]}\t{t[1]}\t{t[2]}\n')
gb = sum(t[3] for t in files) / 1e9
print(f'{len(files)} files in {len(dirs)} directories, {gb:.1f} GB hashed in {time.time() - t0:.0f} s into {sys.argv[1]} at {time.strftime("%F %T")}')
