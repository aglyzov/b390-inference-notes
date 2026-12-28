#!/usr/bin/env bash
# One b70-serve under a VRAM limit with the prefix cache on, and one prompt of about 900 ids: does the server stay
# inside its cap? The cache's branch of make_prefix_alloc had never run with the cache on (every recorded start said
# "prefix cache: off"), and what an engine takes after the cache is sized has to be planned beside the cache.
# Start it inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill): a memory kill takes that unit,
# not the session. Readiness is GET /health = 200; one SIGTERM is the stop. Logs land in ctest/review/.
# usage: cache_cap_check.sh NAME B70-SERVE REPO-ID PORT [b70-serve flags...]
set -u
name=$1; bin=$2; repo=$3; port=$4; shift 4
out=$HOME/local/inference/scripts/b390-port/ctest/review
work=/tmp/opencode/review
export HF_HOME=$HOME/local/models/hf-cache
mkdir -p "$out" "$work"
log=$out/$name.log
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, MemAvailable $(gi MemAvailable) GiB, pool $(gi GPUReclaim) GiB"; }
python3 - > "$work/prompt.json" <<'PYEOF'
import json
text = " ".join("Item {:d}: the quick brown fox jumps over the lazy dog while the rain falls on the quiet village green.".format(i)
                for i in range(1, 46)) + " Reply with the single word done."
print(json.dumps({"messages": [{"role": "user", "content": text}], "max_tokens": 8}))
PYEOF
echo "=== $(date '+%F %T'), $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%"
echo "$name: $bin $* $repo"
echo "before: $(state)"
"$bin" --host 127.0.0.1 --port "$port" "$@" "$repo" > "$log" 2>&1 &
pid=$!
ready=0
for i in $(seq 1 900); do
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "$name: the server exited before it was ready (exit $(wait "$pid"; echo $?))"; tail -5 "$log" | cut -c1-220; exit 1
  fi
  if [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/health")" = 200 ]; then ready=1; break; fi
  sleep 1
done
if [ "$ready" != 1 ]; then
  echo "$name: not ready after $i s; stopping it"; kill -TERM "$pid"; wait "$pid"; tail -5 "$log" | cut -c1-220; exit 1
fi
echo "ready after $((i + 1)) s: $(state)"
grep -n -E 'card [0-9]+:|prefix cache|memory: |kv pool|VRAM|load: |max_len|ready on' "$log" | cut -c1-240
before=$(gi GPUActive)
s=$(date +%s)
code=$(curl -s -o "$out/$name.answer.json" -w '%{http_code}' "http://127.0.0.1:$port/v1/chat/completions" \
       -H 'content-type: application/json' -d @"$work/prompt.json")
echo "request: http $code in $(( $(date +%s) - s )) s, $(head -c 160 "$out/$name.answer.json")"
sleep 3
after=$(gi GPUActive)
echo "after the prompt: $(state)"
echo "the GPU's active memory grew by $(awk -v a="$after" -v b="$before" 'BEGIN { printf "%.2f", a - b }') GiB over the prompt"
grep -n -E 'prompt|prefill|tokens' "$log" | tail -4 | cut -c1-220
kill -TERM "$pid"
wait "$pid"
echo "the server stopped with exit $? after $(tail -1 "$log" | cut -c1-160)"
echo "END $(date '+%F %T'), battery $(cat /sys/class/power_supply/BAT0/capacity)%"
