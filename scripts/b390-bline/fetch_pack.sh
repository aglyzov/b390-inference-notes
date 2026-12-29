#!/usr/bin/env bash
# A model pack from the Hub with curl alone (this machine has no Hub client): the file list from the API, each file
# resumed or downloaded four at a time, then every file checked against the Hub's own hashes (verify_pack.py); the
# pack's SHA256SUMS, where it ships one, is reported beside it.
#   fetch_pack.sh REPO_ID[@REVISION] DEST_DIR [FOLDER...]   FOLDER: top-level folders to take; the root's files always
#   come. REVISION: a commit hash, a branch or a tag, main when not given; a hash, for a pack the notes record.
# Four files at a time; a transfer under 10 KB/s for five minutes is retried from where it stopped; stops (exit 255) at
# 20 % battery while not on mains; run again to resume. The big shards sit in a pack's root, so FOLDER only narrows
# the smaller side folders.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")   # before the cd below: a relative $0 would then resolve inside the pack
repo=$1; dest=$(readlink -f "$2"); shift 2
rev=main; case $repo in *@*) rev=${repo#*@}; repo=${repo%@*} ;; esac
revq=${rev//\//%2F}   # in the Hub's URLs a revision is one segment: a branch name's slash (refs/heads/main) is encoded
ac=/sys/class/power_supply/AC/online
cap=/sys/class/power_supply/BAT0/capacity
one() {
  size=$1; path=$2
  if [ "$(cat "$ac")" = 0 ] && [ "$(cat "$cap")" -le 20 ]; then echo "LOW BATTERY: stopped before $path"; exit 255; fi
  if [ -f "$path" ] && [ "$(stat -c %s "$path")" = "$size" ]; then return 0; fi
  mkdir -p "$(dirname "$path")"
  curl -sS -L --fail --retry 8 --retry-all-errors --retry-delay 5 -C - --speed-limit 10000 --speed-time 300 \
    -o "$path.part" "https://huggingface.co/$repo/resolve/$revq/$path" || { echo "FAILED: $path"; return 1; }
  if [ "$(stat -c %s "$path.part")" = "$size" ]; then mv "$path.part" "$path"; echo "fetched $path"; else echo "SHORT: $path"; return 1; fi
}
export -f one
export repo revq ac cap
mkdir -p "$dest"; cd "$dest"
list=$(mktemp); trap 'rm -f "$list"' EXIT
curl -sS --fail --retry 8 --max-time 120 "https://huggingface.co/api/models/$repo/tree/$revq?recursive=true" \
  | python3 -c 'import json, sys
folders = set(sys.argv[1:])
for e in json.load(sys.stdin):
    p = e["path"]
    if e["type"] != "file" or ("/" in p and folders and p.split("/")[0] not in folders): continue
    print(e.get("size", 0), p)' "$@" > "$list"
echo "$repo@$rev: $(wc -l < "$list") files, $(awk '{s+=$1} END {printf "%.1f", s/1073741824}' "$list") GiB -> $dest ($(date '+%F %T'))"
xargs -P 4 -L 1 bash -c 'one "$@"' bash < "$list"
if [ -f SHA256SUMS ]; then
  # the pack's own list, where it ships one; reported, not the gate (a readme edited after the sums fails it)
  # in the C locale so that "OK" is "OK" (a Russian one prints "ЦЕЛ")
  rc=0; check=$(LC_ALL=C sha256sum -c --ignore-missing SHA256SUMS 2>&1) || rc=$?
  if [ "$rc" = 0 ]; then
    echo "the pack's SHA256SUMS: every listed file matches ($(grep -c ': OK$' <<< "$check") of them)"
  else
    echo "the pack's own SHA256SUMS does not match everywhere (exit $rc):"; grep -v ': OK$' <<< "$check"
  fi
fi
# the gate: every file against the Hub's own hashes (verify_pack.py); a mismatch ends this script with status 1
python3 "$here/verify_pack.py" "$repo@$rev" "$dest" "$@"
echo "fetch_pack.sh: done at $(date '+%F %T'), on disk $(du -sh "$dest" | cut -f1), battery $(cat "$cap") %, AC $(cat "$ac")"
