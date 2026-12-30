#!/usr/bin/env python3
"""Inside the store, every file of 1 MB and more whose content is there more than once (by the inventory's sha256)
becomes one inode: the other paths are replaced by hard links to a keeper. The keeper is the copy in a directory the
store held before the move, else the first by name. Configs and other files under 1 MB are left alone, so a config
edited in one model never changes another. Prints each link made and the bytes it frees. Nothing is deleted: every
path stays, readable as before.   Usage: model_dedupe.py <inventory TSV> [--dry-run]"""
import collections
import os
import sys

STORE = '/opt/ml-models'
HOME_PREFIX = '/home/smart/local/models/'
LIMIT = 1 << 20
dry = '--dry-run' in sys.argv[1:]

rows = [l.rstrip('\n').split('\t') for l in open(sys.argv[1], encoding='utf-8')]
groups = collections.defaultdict(list)   # sha -> [(path, size, was_in_store)]
for sha, size, place, name, rel in rows:
    if place == 'home-link':
        continue
    path = os.path.join(STORE, name, rel)
    if not os.path.isfile(path) or os.path.islink(path):
        sys.exit(f'{path}: not a file in the store')
    groups[sha].append((path, int(size), place == 'store'))

freed = n = 0
for sha, items in sorted(groups.items(), key=lambda kv: (-kv[1][0][1], kv[1][0][0])):
    if len(items) < 2 or items[0][1] < LIMIT:
        continue
    keeper = sorted(items, key=lambda t: (not t[2], t[0]))[0]
    for path, size, _ in sorted(items):
        if path == keeper[0]:
            continue
        if os.path.exists(path) and os.stat(path).st_ino == os.stat(keeper[0]).st_ino:
            continue
        n += 1
        freed += size
        if dry:
            print(f'would link {path} -> {keeper[0]} ({size / 1e6:.1f} MB)')
            continue
        tmp = path + '.dedupe-link'
        os.link(keeper[0], tmp)
        os.replace(tmp, path)
        a, b = os.stat(keeper[0]), os.stat(path)
        if (a.st_dev, a.st_ino) != (b.st_dev, b.st_ino) or b.st_size != size:
            sys.exit(f'{path}: the link does not share the keeper\'s inode')
        print(f'{path.replace(STORE + "/", "")} = {keeper[0].replace(STORE + "/", "")} ({size / 1e6:.1f} MB, one inode now)')
print(f'{n} path(s) {"would become" if dry else "became"} hard links, {freed / 1e9:.2f} GB {"to free" if dry else "freed"}')
