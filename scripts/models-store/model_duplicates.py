#!/usr/bin/env python3
"""Reads the inventory TSV (model_inventory.py) and reports, by content: directories that are identical whole; files of
50 MB and more that exist under more than one (directory, name); and pairs of directories that share most of their
bytes. Home links (b-line/) are reported as names of a store directory, never as a second copy."""
import collections
import hashlib
import sys

rows = [l.rstrip('\n').split('\t') for l in open(sys.argv[1], encoding='utf-8')]
by_dir = collections.defaultdict(list)
for sha, size, place, name, rel in rows:
    by_dir[(place, name)].append((sha, int(size), rel))

def digest(files):
    h = hashlib.sha256()
    for sha, size, rel in sorted(files, key=lambda t: t[2]):
        h.update(f'{sha} {size} {rel}\n'.encode())
    return h.hexdigest()[:16]

print('== directories')
dir_digest = {}
for (place, name), files in sorted(by_dir.items()):
    d = digest(files)
    dir_digest[(place, name)] = d
    print(f'{place:9s} {name:52s} {len(files):4d} files {sum(s for _, s, _ in files)/1e9:7.2f} GB  {d}')

print('\n== identical whole (same digest); home links name a store copy')
groups = collections.defaultdict(list)
for k, d in dir_digest.items():
    groups[d].append(k)
n = 0
for d, ks in groups.items():
    if len(ks) > 1:
        n += 1
        print(f'  {d}: ' + '; '.join(f'{p}:{m}' for p, m in ks))
print(f'  {n} group(s)')

print('\n== files of 50 MB and more whose content is in more than one directory (the same weights under another name)')
big = collections.defaultdict(list)
for sha, size, place, name, rel in rows:
    if int(size) >= 50 << 20 and sha != 'LINK':
        big[sha].append((place, name, rel, int(size)))
n = mb = 0
for sha, where in big.items():
    dirs = {(p, m) for p, m, _, _ in where}
    if len(dirs) > 1:
        n += 1
        mb += max(s for *_, s in where) / 1e6
        print(f'  {sha[:12]} {max(s for *_, s in where)/1e6:8.0f} MB: ' + '; '.join(f'{m}:{r}' for p, m, r, _ in where))
print(f'  {n} file(s), {mb/1e3:.2f} GB of them')

print('\n== pairs of directories sharing most of their bytes (a copy with a few files changed)')
real = {k: v for k, v in by_dir.items() if k[0] != 'home-link'}
sets = {k: {sha for sha, _, _ in v} for k, v in real.items()}
keys = sorted(sets)
for i, a in enumerate(keys):
    for b in keys[i + 1:]:
        common = sets[a] & sets[b]
        if not common:
            continue
        ba = sum(s for sha, s, _ in real[a] if sha in common)
        bb = sum(s for sha, s, _ in real[b] if sha in common)
        ta, tb = sum(s for _, s, _ in real[a]), sum(s for _, s, _ in real[b])
        if ba / ta > 0.5 and bb / tb > 0.5:
            print(f'  {a[1]} and {b[1]}: share {ba/1e9:.2f} GB of {ta/1e9:.2f} and {tb/1e9:.2f} GB; '
                  f'{len(sets[a]-common)} and {len(sets[b]-common)} files of their own')
