#!/usr/bin/env bash
# Download urakozz/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound, intel-arc-inference-server's DFlash 2 drafter for
# Qwen3.8-27B, at revision 8b58c1308b0781e860872bf44e1a7ff413be3e1d into
# ~/local/models/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/: 1.22 GB in 5 files. A file is accepted only when its byte size and SHA-256 match (Hugging Face's
# LFS oids; the smaller files hashed from the revision). Resumable: rerun it to continue a partial download.
#   Usage: b390_qwen38_dflash_dl.sh [--dry-run]
set -uo pipefail
REPO=urakozz/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound
REV=8b58c1308b0781e860872bf44e1a7ff413be3e1d
BASE="$HOME/local/models/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound"
DRY=${1:-}
[ -n "$DRY" ] || mkdir -p "$BASE"

dl_file() {  # name, expected bytes, expected sha256
  local name="$1" bytes="$2" sha="$3" out part url size got attempt rc
  out="$BASE/$name"; part="$out.part"
  url="https://huggingface.co/$REPO/resolve/$REV/$name"
  if [ ! -f "$out" ] || [ "$(stat -c %s "$out")" != "$bytes" ]; then
    [ -n "$DRY" ] && { echo "would download $name ($bytes bytes)"; return 0; }
    for attempt in $(seq 1 40); do
      echo "$(date '+%F %T') download attempt $attempt: $name ($bytes bytes)"
      curl -L --fail --silent --show-error -C - --retry 5 --retry-delay 5 -o "$part" "$url"
      rc=$?
      size=$(stat -c %s "$part" 2>/dev/null || echo 0)
      [ "$rc" = 0 ] && [ "$size" = "$bytes" ] && break
      echo "$(date '+%F %T') attempt $attempt ended: curl exit $rc, have $size of $bytes bytes"
      [ "$size" -ge "$bytes" ] && rm -f "$part"
      sleep 10
    done
    if [ "$(stat -c %s "$part" 2>/dev/null || echo 0)" != "$bytes" ]; then
      echo "$(date '+%F %T') FAILED: the size of $name is not $bytes" >&2
      return 1
    fi
  fi
  if [ -f "$out" ]; then got=$(sha256sum "$out" | cut -d' ' -f1); else got=$(sha256sum "$part" | cut -d' ' -f1); fi
  if [ "$got" != "$sha" ]; then
    echo "$(date '+%F %T') FAILED: the sha256 of $name is $got, not $sha" >&2
    return 1
  fi
  [ -f "$out" ] || mv "$part" "$out"
  echo "$(date '+%F %T') OK: $name"
}

main_block() {
  echo "$(date '+%F %T') === download run (pid $$)${DRY:+, dry run} ==="
  fail=0
  dl_file ".gitattributes" 1519 11ad7efa24975ee4b0c3c3a38ed18737f0658a5f75a0a96787b576a78a023361 || fail=1
  dl_file "README.md" 4079 56be3936d301ee93ed3144a7bf55388e1faa0a77aaa06c68c10d2d29619419fc || fail=1
  dl_file "config.json" 2038 eccaaa492ad5e0ce823f4f38905872531af568b9fb5f784806794610d83b4a0a || fail=1
  dl_file "dflash_recipe.json" 4852 602b4b3709ee9bf1f2a8733b9d4f8bbfacec2cb361907eca0db5a82b47fdb4de || fail=1
  dl_file "model.safetensors" 1223527472 9ce5341c1bfaeebcb7fe6a6d5caf1e1f7c2bd4ef5043eb7cca443a0c51f727f8 || fail=1
  if [ -z "$DRY" ] && [ "$fail" = 0 ]; then
    ( cd "$BASE" && sha256sum ".gitattributes" "README.md" "config.json" "dflash_recipe.json" "model.safetensors" > SHA256SUMS )
    echo "$(date '+%F %T') === all files verified; SHA256SUMS written ==="
  fi
  echo "$(date '+%F %T') === end, fail=$fail ==="
  exit $fail
}
if [ -n "$DRY" ]; then main_block; else main_block >> "$BASE/download.log" 2>&1; fi
