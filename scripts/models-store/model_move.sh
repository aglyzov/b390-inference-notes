#!/usr/bin/env bash
# The b70 engine's models from ~/local/models into the store /opt/ml-models: each directory copied by reflink (the two
# are btrfs subvolumes of one filesystem, so a rename is refused and a reflink shares the data: instant, no space),
# every file of the copy verified by sha256 against the inventory taken before anything moved, then the original
# removed and a link left at its path. The HF cache layout's snapshot links (~/local/models/hf-cache/hub) are pointed
# at the store. Refuses while an engine runs, for a name that is not a real directory here or that the store has
# already, and stops before removing anything when a copy does not match. No GPU. Console: stdout.
#   Usage: model_move.sh <inventory TSV taken before> <name>...
set -euo pipefail
export LC_ALL=C
models=$HOME/local/models; store=/opt/ml-models; hub=$models/hf-cache/hub
before=${1:?inventory TSV}; shift
work=$(mktemp -d /tmp/opencode/model-move.XXXXXX)
running=$("$HOME/local/bin/engine-running") || true
[ -z "$running" ] || { echo "an engine runs ($running): move while none does" >&2; exit 3; }
for name in "$@"; do
  src=$models/$name; dst=$store/$name
  [ -d "$src" ] && [ ! -L "$src" ] || { echo "$name: not a real directory at $src" >&2; exit 1; }
  [ -e "$dst" ] && { echo "$name: the store has $dst already" >&2; exit 1; }
  s=$(date +%s)
  cp -a --reflink=always --no-preserve=ownership "$src" "$dst"
  awk -F'\t' -v n="$name" '$3 == "home" && $4 == n {print $1 "\t" $2 "\t" $5}' "$before" | sort > "$work/$name.before"
  ( cd "$dst" && find . -type f -printf '%P\0' | sort -z | xargs -0 -P 16 -n 1 bash -c 'printf "%s\t%s\t%s\n" "$(sha256sum "$1" | cut -d" " -f1)" "$(stat -c %s "$1")" "$1"' _ ) | sort > "$work/$name.after"
  if ! cmp -s "$work/$name.before" "$work/$name.after"; then
    echo "$name: the store's copy does not match the inventory (see $work/$name.{before,after}); the original stays and nothing is removed" >&2
    exit 1
  fi
  n=$(wc -l < "$work/$name.after")
  mv "$src" "$src.moved" && ln -s "$dst" "$src" && rm -rf "$src.moved"
  echo "$name: $n files, $(awk -F'\t' '{s += $2} END {printf "%.2f", s / 1e9}' "$work/$name.after") GB, verified by sha256, moved in $(( $(date +%s) - s )) s; $models/$name -> $dst"
done
for l in "$hub"/models--*/snapshots/*; do
  t=$(readlink "$l")
  case "$t" in
    /home/smart/local/models/*)
      name=${t#/home/smart/local/models/}
      [ -d "$store/$name" ] || { echo "${l#$hub/}: no $store/$name for its target $t" >&2; exit 1; }
      ln -sfn "$store/$name" "$l"
      echo "${l#$hub/} -> $store/$name" ;;
  esac
done
rm -rf "$work"
echo "dangling links left in the layout: $(find "$hub" -xtype l | wc -l); real directories left under $models: $(find "$models" -mindepth 1 -maxdepth 2 -type d ! -path "$models/hf-cache*" ! -path "$models/b-line*" | wc -l); store $(du -sh "$store" | cut -f1), free $(df -h "$store" | tail -1 | awk '{print $4}') at $(date '+%F %T')"
