#!/usr/bin/env python3
"""The facts of a model store, one line per regular file, sorted: <sha256> <size> <mode> <group> <link group> <path>.
`link group` numbers the files that share one inode (the dedupe's hard links): files of one inode get one number, by
the order of their first path; a file alone is 0. Two trees with the same facts hold the same bytes, modes, groups and
hard-link structure. Symlinked files are listed as LINK <target>.   Usage: store_facts.py <directory>"""
import hashlib
import os
import sys
from concurrent.futures import ThreadPoolExecutor

root = sys.argv[1].rstrip('/')

def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(16 << 20), b''):
            h.update(b)
    return h.hexdigest()

files = []
for dp, _, fn in os.walk(root):
    for f in fn:
        files.append(os.path.join(dp, f))
files.sort()

def group_of_groups():
    groups, index = {}, {}
    for p in files:
        st = os.lstat(p)
        key = (st.st_dev, st.st_ino)
        if key not in groups:
            groups[key] = len(groups)
        index[p] = groups[key]
    counts = {}
    for g in index.values():
        counts[g] = counts.get(g, 0) + 1
    return {p: (g if counts[g] > 1 else 0) for p, g in index.items()}

group = group_of_groups()
with ThreadPoolExecutor(16) as ex:
    hashes = list(ex.map(lambda p: 'LINK ' + os.readlink(p) if os.path.islink(p) else sha256(p), files))
for p, h in zip(files, hashes):
    st = os.lstat(p)
    import grp
    g = grp.getgrgid(st.st_gid).gr_name
    print(f'{h}\t{st.st_size}\t{oct(st.st_mode & 0o7777)}\t{g}\t{group[p]}\t{os.path.relpath(p, root)}')
print(f'# {len(files)} files, {sum(os.lstat(p).st_size for p in files) / 1e9:.2f} GB, {len(set(g for g in group.values() if g))} link groups', file=sys.stderr)
