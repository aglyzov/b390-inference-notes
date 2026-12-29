#!/usr/bin/env bash
# The path that faulted the card on 2026-12-29 (01:30 through OpenCode, 11:06 again on a cold prompt; memory.md,
# "01:30"): the wide projection's GEMM read its tap staging padded to 256 rows, so past the staging's end, on any
# prompt pass with a whole 4096-row chunk whose projected rows end at the chunk's last row and are not a multiple
# of 256. Three /v1/completions to a server that already runs (starts and stops nothing; the launcher and its stop
# rule are the user's): A, A_LINES lines (330: about 9,200 ids; its pass stores its 4096-id snapshot), an unrelated
# short B (its reset gives the slot's pages back), then A2 = A's first HEAD_LINES lines (180: about 5,000, so the
# restore is the 4096 block) and A2_LINES other lines (150: about 8,900 ids, the pass ending inside the drafter's
# 2,048-id window past the whole chunk [4096, 8192); on 3 of 4 runs its end is off the 256 boundaries, the faulting
# shape). Fresh text every run, from a cache that is not full: with a full one the server drops the 4096 snapshot
# during A's own pass and A2 goes in cold.
# Fixed in the port on 2026-12-29 (the staging 255 rows longer); before it, A2 and a cold A of that shape reset
# the card.
# Usage: restore_tail_repro.sh [port] [log]   - the server's log to read its lines back from (default: the
# b70-qwen38 unit's journal). Exit: 0 all three answered with no fault line, 1 otherwise, 2 no b70-serve to talk to.
set -euo pipefail
port="${1:-8093}"
log="${2:-}"
here=$(cd "$(dirname "$0")" && pwd)
out="$here/logs/restore-tail-repro-$(date +%m%d-%H%M)"
running=$("$HOME/local/bin/engine-running")
[[ "$running" == b70-serve,* && "$running" != *$'\n'* ]] || { echo "no single b70-serve running ($running); start one by hand first"; exit 2; }
mkdir -p "$out"
t0=$(date '+%F %T')
lines() {   # the server's lines since the start: its prefix / request / FATAL ones
  if [[ -n "$log" ]]; then awk '/^prefix: slot|^request: prompt|FATAL/' "$log"
  else journalctl --user -u b70-qwen38 --since "$t0" --no-pager -o cat 2>/dev/null | awk '/^prefix: slot|^request: prompt|FATAL/'; fi
}
ask() {   # ask <name> <prompt file>: one completion, 16 ids, greedy
  python3 - "$port" "$2" "$out/$1.json" <<'EOF'
import json, sys, urllib.request
prompt = open(sys.argv[2]).read()
body = json.dumps({"prompt": prompt, "max_tokens": 16, "temperature": 0}).encode()
r = urllib.request.urlopen(urllib.request.Request(f"http://127.0.0.1:{sys.argv[1]}/v1/completions", body,
                                                 {"content-type": "application/json"}), timeout=600)
open(sys.argv[3], "w").write(r.read().decode())
EOF
}
# Fresh text every run (the tag), so nothing of an earlier run's cache is restored; about 27 ids a line.
tag=$(head -c 64 /dev/urandom | base64 | tr -dc 'A-Za-z' | head -c 5 || true)
for i in $(seq 1 "${A_LINES:-330}"); do echo "Line $tag $(printf '%04d' "$i"): the quick brown fox jumps over the lazy dog near the riverbank at dawn."; done > "$out/A.txt"
for i in $(seq 1 25); do echo "Note $tag $i: a different text altogether, about mountains and lakes in the north."; done > "$out/B.txt"
{ head -"${HEAD_LINES:-180}" "$out/A.txt"; for i in $(seq 1 "${A2_LINES:-150}"); do echo "Item $tag $(printf '%04d' "$i"): a quiet harbour with small boats and grey water at dusk in autumn."; done; } > "$out/A2.txt"
for p in A B A2; do
  t=$(date +%s)
  if ask "$p" "$out/$p.txt"; then echo "$p: answered in $(( $(date +%s) - t )) s"; else echo "$p: FAILED after $(( $(date +%s) - t )) s"; fi
  sleep 3   # the idle two seconds before the next one, as the stop rule wants
done
echo "--- the server's lines since $t0 ---"
lines | grep -v '^request: to the first id' | cut -c1-200
faults=$(journalctl -k --since "$t0" --no-pager -o cat 2>/dev/null | grep -c 'PAGEFAULT\|Engine reset' || true)
echo "--- kernel GPU fault lines since $t0: $faults ---"
echo "output: $out"
[[ "$faults" == 0 ]] && ! grep -q FATAL <(lines)
