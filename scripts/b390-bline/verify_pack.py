#!/usr/bin/env python3
"""Check a fetched model pack against the Hub's own content hashes.

Every file in the Hub repository's tree (under the given top-level folders; the root's files always) must be on disk
with the tree's size and must hash to what the tree states: the sha256 of an LFS file (the tree's `lfs.oid`), or the
git blob id of a plain file. This needs nothing from the pack itself, so it also works where the pack ships no
SHA256SUMS, and it covers every file, readmes included.
Exit 0 when every file matches, 1 otherwise; each mismatch is printed.
usage: verify_pack.py REPO_ID[@REVISION] DEST_DIR [FOLDER...]
"""
import hashlib
import json
import os
import sys
import urllib.parse
import urllib.request


def main():
    repo, dest, folders = sys.argv[1], sys.argv[2], set(sys.argv[3:])
    rev = 'main'
    if '@' in repo:
        repo, rev = repo.split('@', 1)
    url = 'https://huggingface.co/api/models/{}/tree/{}?recursive=true'.format(
        repo, urllib.parse.quote(rev, safe=''))
    with urllib.request.urlopen(url, timeout=120) as r:
        tree = json.load(r)
    bad = n = 0
    for e in tree:
        p = e['path']
        if e.get('type') != 'file' or ('/' in p and folders and p.split('/')[0] not in folders):
            continue
        n += 1
        path = os.path.join(dest, p)
        if e.get('lfs'):
            # a large file: streamed through sha256, never held in memory
            h = hashlib.sha256()
            size = 0
            try:
                with open(path, 'rb') as f:
                    for chunk in iter(lambda: f.read(16 << 20), b''):
                        h.update(chunk)
                        size += len(chunk)
            except OSError:
                print('MISSING', p)
                bad += 1
                continue
            ok = size == e.get('size', 0) and h.hexdigest() == e['lfs']['oid']
        else:
            try:
                with open(path, 'rb') as f:
                    data = f.read()
            except OSError:
                print('MISSING', p)
                bad += 1
                continue
            blob = hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()
            ok = len(data) == e.get('size', 0) and blob == e['oid']
        if not ok:
            print('MISMATCH', p)
            bad += 1
    print('{}@{}: {} of {} files match the Hub\'s hashes{}'.format(repo, rev, n - bad, n, '' if not bad else '; {} DO NOT'.format(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
