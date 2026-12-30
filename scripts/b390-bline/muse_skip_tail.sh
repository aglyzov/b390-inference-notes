#!/usr/bin/env bash
# Muse on the skip-tail (upstream 2bd7693f, #193): run-bline-muse's server (the W4-g32 pack with the QAT g256 overlay and
# the DBlaze-P8 drafter) twice, at the engine's defaults, where a prompt call that more prompt follows stops the last
# layer at its K / V, then with XEN_MUSE_PF_SKIP_TAIL=0, everything run. Each server gets one long raw prompt, the first
# 36 KiB of engines.md cut at a newline, continued greedily for 64 tokens through /v1/completions: several prefill chunks,
# so the two continuations are compared character for character (the commit promises the same bits). Then xenithium-bench's
# prefill, deep-decode and needle scenarios (bench_quick.sh's inner line): the speed of prompts past one chunk, and a fact
# found at 32,000. The golden prompts are one chunk and cannot show the change.
# One server at a time: the pool drained before each start, ready is GET /health = 200, one SIGTERM after the run. Start
# the whole script inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill).
# usage: muse_skip_tail.sh NAME      PORT (default 8092), CONTEXT (default 40960, as bench_quick.sh)
# logs/<name>.{a,b}.server.log, <name>.long.request.json (the prompt, once), <name>.{a,b}.long.answer.json,
# bench-<name>-{a,b}.out; the runs in bench-runs/<time>-<name>-{a,b}/.
set -u
name=$1
port=${PORT:-8092}
base=http://127.0.0.1:$port
here=$(dirname "$(readlink -f "$0")")
out=$here/logs; mkdir -p "$out" "$here/bench-runs"
export CONTEXT=${CONTEXT:-40960}   # B-Line's context (its launchers' default is the trained one since 2026-12-29)
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
drain() {  # the driver's pool back to the host before a start (memory.md): passes until under 1 GiB, three at most
  local pass
  for pass in 1 2 3; do
    awk '/^GPUReclaim:/ { exit !($2 < 1048576) }' /proc/meminfo && return
    "$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
  done
}
s=$(date +%s)
echo "=== $(date '+%F %T'), $name: /usr/bin/xenithium-server sha256 $(sha256sum /usr/bin/xenithium-server | cut -c1-12), run-bline-muse at the defaults (a) and with XEN_MUSE_PF_SKIP_TAIL=0 (b), context $CONTEXT, port $port; $(power)"
# the prompt, once: the notes' first 36 KiB, cut at a newline, so the continuation is the rest of a line
python3 - "$here/../../engines.md" "$out/$name.long.request.json" <<'PY'
import json, sys
doc = open(sys.argv[1], 'rb').read(36864)
json.dump({"model": "xenithium", "prompt": doc[:doc.rfind(b'\n')].decode(), "max_tokens": 64, "temperature": 0},
          open(sys.argv[2], 'w'))
PY
for v in a b; do
  log=$out/$name.$v.server.log
  drain
  echo "=== $(date '+%F %T'), $name.$v: $(power); before the start $(state)"
  envs=(); [ "$v" = b ] && envs=(XEN_MUSE_PF_SKIP_TAIL=0)
  env "${envs[@]}" "$HOME/local/bin/run-bline-muse" > "$log" 2>&1 &
  pid=$!
  ready=0
  for i in $(seq 1 1200); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "$name.$v: the server exited before it was ready; its last lines:"; tail -8 "$log" | cut -c1-230; exit 1
    fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$base/health")" = 200 ] && { ready=1; break; }
    sleep 1
  done
  if [ "$ready" != 1 ]; then
    echo "$name.$v: not ready after $i s; one SIGTERM"; kill -TERM "$pid"; wait "$pid"; tail -4 "$log" | cut -c1-230; exit 1
  fi
  echo "ready after $((i + 1)) s; then $(state)"
  grep -n -i -E 'QAT g256 pack active|DFlash-2 drafter|prefill chunks' "$log" | head -4 | cut -c1-230
  t=$(date +%s)
  curl -s -m 900 "$base/v1/completions" -H 'content-type: application/json' -d @"$out/$name.long.request.json" \
    > "$out/$name.$v.long.answer.json"
  python3 - "$out/$name.$v.long.answer.json" "$v" "$(( $(date +%s) - t ))" <<'PY'
import json, sys
a = json.load(open(sys.argv[1]))
text = a['choices'][0]['text'] if 'choices' in a else json.dumps(a)[:200]
u = a.get('usage', {})
print('  %s long prompt: %d prompt tokens (%d cached), %d tokens out in %s s wall | begins: %r' % (
    sys.argv[2], u.get('prompt_tokens', 0), u.get('prompt_tokens_details', {}).get('cached_tokens', 0),
    u.get('completion_tokens', 0), sys.argv[3], text[:70]))
PY
  /usr/bin/xenithium-bench run --url "$base" --scenario prefill,deep-decode,needle --name "$name-$v" \
    --out "$here/bench-runs" > "$out/bench-$name-$v.out" 2>&1
  echo "xenithium-bench exit $? at $(date '+%F %T'); its tables:"
  grep -v -E '^\s*$' "$out/bench-$name-$v.out" | cut -c1-200
  kill -TERM "$pid"; wait "$pid"
  echo "stopped with exit $? at $(date '+%F %T'): $(tail -1 "$log" | cut -c1-200)"
  sleep 2
done
echo "kernel GPU fault lines since the start: $(journalctl -k --since "@$((s - 120))" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
python3 - "$out/$name.a.long.answer.json" "$out/$name.b.long.answer.json" <<'PY'
import json, sys
a, b = (json.load(open(p))['choices'][0]['text'] for p in sys.argv[1:3])
i = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), None)
if i is None and len(a) == len(b):
    print('the two continuations: identical, %d characters; ends: %r' % (len(a), a[-40:]))
else:
    print('the two continuations: DIFFERENT at character %s' % i)
    print('  a: %r\n  b: %r' % (a[max(i - 20, 0):i + 40], b[max(i - 20, 0):i + 40]))
PY
