#!/usr/bin/env python3
"""Named files of a Hub repository at a revision, into one folder, each checked against the Hub's own hash (the tree's
sha256 for an LFS file, its git blob id otherwise), a partial file resumed. For a repository whose root holds far more
than is wanted (strata-engine/Inkling-2-Mini-Strata: five packs beside the one), where
scripts/b390-bline/fetch_pack.sh would take all of the root.
The hash is taken in 8 MiB steps, so a 20 GB shard costs no memory: a first form of this script read each file whole,
and beside a running engine held 19.6 GiB of the host's (2027-01-02).
   fetch_files.py REPO[@REV] DEST PATH[=NAME]...   NAME: what to call the file (the folders of the path are made)
   fetch_files.py --selftest                       the step-wise digests against whole-buffer ones
Exit 0 when every file is there and matches, 1 otherwise; each file is reported as it is checked.
"""
import hashlib
import json
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

STEP = 8 << 20


def digest(path, algorithm):
    """The hex digest of a file's bytes read in steps; for 'blob', the git blob id (the header, then the bytes)."""
    h = hashlib.sha1() if algorithm == 'blob' else hashlib.new(algorithm)
    if algorithm == 'blob':
        h.update(f'blob {path.stat().st_size}\0'.encode())
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(STEP), b''):
            h.update(chunk)
    return h.hexdigest()


def selftest():
    data = bytes(range(256)) * 60000   # 15.36 MB: two steps of the read and a remainder
    with tempfile.TemporaryDirectory(dir='/tmp/opencode') as d:
        p = Path(d) / 'probe'
        p.write_bytes(data)
        assert digest(p, 'sha256') == hashlib.sha256(data).hexdigest(), 'sha256'
        assert digest(p, 'blob') == hashlib.sha1(f'blob {len(data)}\0'.encode() + data).hexdigest(), 'blob id'
    print(f'selftest: the step-wise sha256 and git blob id of {len(data)} bytes equal the whole-buffer ones')


def main():
    repo, rev = sys.argv[1].split('@', 1) if '@' in sys.argv[1] else (sys.argv[1], 'main')
    dest = Path(sys.argv[2])
    want = dict(p.split('=', 1) if '=' in p else (p, p) for p in sys.argv[3:])
    quoted = urllib.parse.quote(rev, safe='')
    tree = {e['path']: e for e in json.load(urllib.request.urlopen(
        f'https://huggingface.co/api/models/{repo}/tree/{quoted}?recursive=true', timeout=120)) if e['type'] == 'file'}
    rc = 0
    for path, name in want.items():
        e = tree[path]
        size = e.get('lfs', {}).get('size', e['size'])
        out = dest / name
        out.parent.mkdir(parents=True, exist_ok=True)
        part = Path(str(out) + '.part')
        for _ in range(6):
            if out.exists() and out.stat().st_size == size:
                break
            subprocess.run(['curl', '-sS', '-L', '--fail', '--retry', '8', '--retry-all-errors', '--retry-delay', '5', '-C', '-',
                            '--speed-limit', '10000', '--speed-time', '300', '-o', str(part),
                            f'https://huggingface.co/{repo}/resolve/{quoted}/{urllib.parse.quote(path)}'], check=False)
            if part.exists() and part.stat().st_size == size:
                part.rename(out)
                break
        if not out.exists() or out.stat().st_size != size:
            print(f'FAILED: {path} ({out.stat().st_size if out.exists() else 0} of {size} B)', flush=True)
            rc = 1
            continue
        algorithm, expected = ('sha256', e['lfs']['oid']) if 'lfs' in e else ('blob', e['oid'])
        got = digest(out, algorithm)
        print(f'{"ok" if got == expected else "MISMATCH"}: {name} {size} B {algorithm} {got[:16]}', flush=True)
        rc = rc or got != expected
    return rc


if __name__ == '__main__':
    if sys.argv[1:] == ['--selftest']:
        selftest()
    elif len(sys.argv) >= 4:
        sys.exit(main())
    else:
        sys.stderr.write(__doc__)
        sys.exit(2)
