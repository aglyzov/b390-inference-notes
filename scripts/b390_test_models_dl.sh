#!/usr/bin/env bash
# Download the models intel-arc-inference-server's tests name and this machine lacks, at the revision the tests
# pin (for a model a test names by repo id alone: main's revision of 2026-12-25), into the store /opt/ml-models/<name>/
# (since 2026-12-30; ~/local/models/<name> a link to it, made here when it is not there), and
# link each into the Hugging Face cache as the two models already there are: refs/main holds the revision,
# snapshots/<revision> is a link to the directory. A file is accepted only when its byte size and hash equal the
# Hub's listing of that revision (SHA-256 for an LFS file, the git blob id for any other). Resumable: rerun it to
# continue a partial download. Each model's log is download.log in its directory.
#   Usage: b390_test_models_dl.sh [--dry-run] [<name> ...]      no name: every row of b390_test_models.tsv
set -uo pipefail
MODELS="$HOME/local/models"; STORE=/opt/ml-models; HUB="$MODELS/hf-cache/hub"
TABLE="$(dirname "$(readlink -f "$0")")/b390_test_models.tsv"
DRY=; [ "${1:-}" = --dry-run ] && { DRY=1; shift; }
mapfile -t ROWS < <(grep -v -E '^(#|$)' "$TABLE" | awk -F'|' -v sel=" $* " '{n = $3; sub(".*/", "", n)} sel == "  " || index(sel, " " n " ")')
[ ${#ROWS[@]} -gt 0 ] || { echo "no row of $(basename "$TABLE") matches: $*" >&2; exit 2; }

hash_of() {  # file, sha256|git
  if [ "$2" = sha256 ]; then sha256sum "$1" | cut -d' ' -f1
  else { printf 'blob %s\0' "$(stat -c %s "$1")"; cat "$1"; } | sha1sum | cut -d' ' -f1; fi
}
listing() {  # repo, revision, files (* = every file): "name bytes kind hash name-as-URL-path" per line
  local try
  for try in 1 2 3 4 5; do
    python3 - "$@" <<'PY' && return 0
import json, sys, urllib.parse, urllib.request
repo, rev, want = sys.argv[1:4]
with urllib.request.urlopen(f'https://huggingface.co/api/models/{repo}/revision/{rev}?blobs=true', timeout=60) as r:
    files = json.load(r)['siblings']
missing = [w for w in want.split() if w != '*' and w not in {f['rfilename'] for f in files}]
if missing: sys.exit(f'{repo} at {rev[:8]} has no ' + ', '.join(missing))
for f in files:
    if want != '*' and f['rfilename'] not in want.split(): continue
    lfs = f.get('lfs')
    kind, h = ('sha256', lfs['sha256']) if lfs else ('git', f['blobId'])
    print(f"{f['rfilename']}\t{f['size']}\t{kind}\t{h}\t{urllib.parse.quote(f['rfilename'])}")
PY
    sleep 5
  done
  return 1
}
dl_file() {  # directory, repo, revision, name, bytes, kind, hash, name as a URL path
  local base=$1 url out part size rc attempt got
  url="https://huggingface.co/$2/resolve/$3/$8"; out="$base/$4"; part="$out.part"
  size=$(stat -c %s "$out" 2>/dev/null || echo 0)
  if [ "$size" = "$5" ] && [ "$(hash_of "$out" "$6")" = "$7" ]; then echo "$(date '+%F %T') have: $4"; return 0; fi
  mkdir -p "$(dirname "$out")"; size=$(stat -c %s "$part" 2>/dev/null || echo 0)
  for attempt in $(seq 0 40); do
    [ "$size" = "$5" ] && break
    # a transfer that stalls (the tunnel to the Hub drops at times) counts as a failed attempt and resumes
    curl -L --fail --silent --show-error -C - --retry 5 --retry-delay 5 --connect-timeout 20 --speed-limit 1024 --speed-time 60 -o "$part" "$url" 2>&1 | tail -2; rc=${PIPESTATUS[0]}
    size=$(stat -c %s "$part" 2>/dev/null || echo 0)
    [ "$size" = "$5" ] && break
    echo "$(date '+%F %T') attempt $attempt: curl exit $rc, have $size of $5 bytes: $4"
    [ "$size" -gt "$5" ] && rm -f "$part"
    # an answer that will not change is not retried: 401 and 403 (a gated model, a region the Hub serves it not to), 404
    code=$(curl -s -o /dev/null -I -L -m 30 -w '%{http_code}' "$url")
    case $code in 401|403|404) echo "$(date '+%F %T') FAILED: the Hub answers $code for $4, not retried"; break ;; esac
    sleep 10
  done
  got=$(hash_of "$part" "$6")
  if [ "$size" != "$5" ] || [ "$got" != "$7" ]; then
    rm -f "$part"; echo "$(date '+%F %T') FAILED: $4 is $size bytes, hash $got; want $5 bytes, $7"; return 1
  fi
  mv "$part" "$out"; echo "$(date '+%F %T') OK: $4 ($5 bytes)"
}

fail=0; grand=0
for row in "${ROWS[@]}"; do
  IFS='|' read -r repo rev dir want <<< "$row"
  base="$STORE/$dir"; name=${dir##*/}
  manifest=$(listing "$repo" "$rev" "$want" 2>&1) || { echo "FAILED: $name: no listing from the Hub ($repo): ${manifest##*$'\n'}"; fail=1; continue; }
  total=$(awk -F'\t' '{s += $2} END {print s + 0}' <<< "$manifest")
  echo "$name: $repo at ${rev:0:8}, $(wc -l <<< "$manifest") files, $(( total / 1048576 )) MiB"
  grand=$(( grand + total ))
  if [ -n "$DRY" ]; then awk -F'\t' '{printf "   %12d  %s\n", $2, $1}' <<< "$manifest" | head -6; continue; fi
  mkdir -p "$base"
  [ -e "$MODELS/$dir" ] || ln -s "$base" "$MODELS/$dir"   # the old path, which the launchers and chains name
  (
    echo "$(date '+%F %T') === $repo at $rev: $(wc -l <<< "$manifest") files, $total bytes ==="
    bad=0
    while IFS=$'\t' read -r f bytes kind hash quoted; do
      dl_file "$base" "$repo" "$rev" "$f" "$bytes" "$kind" "$hash" "$quoted" || bad=1
    done <<< "$manifest"
    [ "$bad" = 0 ] || { echo "$(date '+%F %T') === FAILED: a file of $name is not in place ==="; exit 1; }
    ( cd "$base" && find . -type f ! -name SHA256SUMS ! -name download.log -exec sha256sum {} + | sed 's|  \./|  |' | sort -k2 > SHA256SUMS )
    d="$HUB/models--${repo//\//--}"; mkdir -p "$d/refs" "$d/snapshots"
    echo "$rev" > "$d/refs/main"; ln -sfn "$base" "$d/snapshots/$rev"
    echo "$(date '+%F %T') === all $(wc -l < "$base/SHA256SUMS") files verified, SHA256SUMS written, linked as ${d##*/} ==="
  ) >> "$base/download.log" 2>&1 || { echo "   FAILED, the last lines of $base/download.log:"; tail -4 "$base/download.log" | sed 's/^/   /'; fail=1; continue; }
  echo "   OK: $(wc -l < "$base/SHA256SUMS") files"
done
echo "total: $(( grand / 1048576 )) MiB, fail=$fail${DRY:+ (dry run: nothing was downloaded)}"
exit $fail
