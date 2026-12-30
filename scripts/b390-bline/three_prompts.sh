#!/usr/bin/env bash
# One B-Line server (xenithium-server, built for the Arc B390) after another, each asked the b70-serve tests' three
# golden prompts (prose, code, cjk: intel-arc-inference-server's tests/golden/prompts): the raw text through
# /v1/completions, greedy, 128 tokens each, after one warm-up request. The figures are the server's own: what each
# request added to GET /metrics (metrics_delta.py): the first token, the time per output token, the drafts.
# The driver's pool is drained before each start. Start the whole script inside a unit of its own
# (systemd-run --user --scope -p OOMPolicy=kill); readiness is GET /health = 200; one SIGTERM stops a server, after
# the last reply. The server's log, the answers and the metrics snapshots land in logs/<name>.<variant>.*
# usage: three_prompts.sh NAME VARIANT...    VARIANT: qwen4-plain | qwen4-mtp | muse-plain | muse-dblaze |
#        qwen38-plain | qwen38-mtp | qwen38-dflash (Qwen3.8-27B on B-Line's AutoRound pack: no drafter, its MTP layer,
#        z-lab's DFlash 2 drafter)
#        PORT (default 8092)
set -u
name=$1; shift
port=${PORT:-8092}
base=http://127.0.0.1:$port
here=$(dirname "$(readlink -f "$0")")
out=$here/logs; mkdir -p "$out"
prompts=$HOME/local/src/intel-arc-inference-server/tests/golden/prompts
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
# the driver's pool back to the host before a start (memory.md): passes until under 1 GiB, three at most
drain() {
  local pass
  for pass in 1 2 3; do
    awk '/^GPUReclaim:/ { exit !($2 < 1048576) }' /proc/meminfo && return
    "$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
  done
}
ask() {  # label, prompt file, max tokens: the figures from /metrics around the request, the wall time the client's
  local stem=$out/$name.$v.$1 s e
  python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[3], "prompt": open(sys.argv[1]).read(), "max_tokens": int(sys.argv[2]), "temperature": 0}))' \
      "$2" "$3" "$model" > "$stem.request.json"
  curl -s -m 30 "$base/metrics" > "$stem.before.metrics"
  s=$(date +%s.%N)
  curl -s -m 900 "$base/v1/completions" -H 'content-type: application/json' -d @"$stem.request.json" > "$stem.answer.json"
  e=$(date +%s.%N)
  curl -s -m 30 "$base/metrics" > "$stem.after.metrics"
  python3 - "$stem" "$1" "$(awk -v a="$s" -v b="$e" 'BEGIN { print b - a }')" "$here" <<'PY'
import json, sys
stem, label, wall, here = sys.argv[1:5]
d = json.loads(__import__('subprocess').run([here + '/metrics_delta.py', stem + '.before.metrics', stem + '.after.metrics'],
                                            capture_output=True, text=True).stdout or '{}')
a = json.load(open(stem + '.answer.json'))
text = a['choices'][0]['text'] if 'choices' in a else json.dumps(a)[:200]
n, t = d.get('request_generation_tokens', 0), d.get('time_to_first_token_seconds', 0)
tpot = d.get('request_time_per_output_token_seconds', 0)
print('  %-5s first token %.3f s | prompt %d tok | gen %d tok%s | %s | e2e %.2f s | wall %.1f s | %d characters | begins: %r' % (
    label, t, d.get('request_prompt_tokens', 0), n,
    '' if d.get('time_to_first_token_seconds_n', 0) == 1 else ' (NOT ONE REQUEST: %d)' % d.get('time_to_first_token_seconds_n', 0),
    ('%.1f tok/s (%.1f ms/token)' % (1 / tpot, tpot * 1000)) if tpot > 0 else 'no speed reported',
    d.get('e2e_request_latency_seconds', 0), float(wall), len(text), text[:50]))
if d.get('spec_decode_num_drafts_total'):
    print('        speculative decoding: %d draft tokens accepted of %d proposed, in %d steps' % (
        d['spec_decode_num_accepted_tokens_total'], d['spec_decode_num_draft_tokens_total'], d['spec_decode_num_drafts_total']))
PY
}
serve() {  # variant, launcher, environment..., --, server arguments...
  v=$1; shift
  local log=$out/$name.$v.log pid ready=0 i rc launcher
  if [ "$(cat /sys/class/power_supply/AC/online)" = 0 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -lt 22 ]; then
    echo "$name.$v: on battery under 22 %, not started; $(power)"; exit 3
  fi
  drain
  echo "=== $(date '+%F %T'), $name.$v: $(power); before the start $(state)"
  launcher=$1; shift
  local envs=() args=()
  while [ "${1:-}" != "--" ]; do envs+=("$1"); shift; done
  shift
  args=("$@")
  env "${envs[@]}" "$launcher" "${args[@]}" > "$log" 2>&1 &
  pid=$!
  for i in $(seq 1 1200); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "$name.$v: the server exited before it was ready; its last lines:"; tail -8 "$log" | cut -c1-230; return 1
    fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$base/health")" = 200 ] && { ready=1; break; }
    sleep 1
  done
  if [ "$ready" != 1 ]; then
    echo "$name.$v: not ready after $i s; one SIGTERM"; kill -TERM "$pid"; wait "$pid"; tail -4 "$log" | cut -c1-230; return 1
  fi
  echo "ready after $((i + 1)) s; then $(state)"
  echo "--- the server's lines on memory, the plan and the drafter ---"
  grep -n -i -E 'integrated|budget|MemAvailable|margin|GiB|context|kv pool|drafter|mtp|qat|engram|PLE' "$log" | head -24 | cut -c1-240
  model=$(curl -s -m 10 "$base/v1/models" | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"][0]["id"])')
  echo "served as: $model"
  printf 'Warm-up: reply with the single word ready.' > "$out/warmup.txt"
  ask warm "$out/warmup.txt" 8
  sleep 3
  for p in prose code cjk; do ask "$p" "$prompts/$p.txt" 128; sleep 3; done
  echo "--- the server's own lines for the requests ---"
  grep -i -E 'tok/s|first token|prompt [0-9]|prefill|decode' "$log" | grep -v -i -E 'flags|budget|^\s*$' | tail -12 | cut -c1-300
  echo "after the requests $(state)"
  kill -TERM "$pid"
  wait "$pid"
  rc=$?
  echo "stopped with exit $rc: $(tail -1 "$log" | cut -c1-220)"
  sleep 2
}
t0=$(date '+%F %T')
server=/usr/bin/xenithium-server   # the launchers' server: package b-line-ptl-h-git's since 2026-12-29 23:48
echo "=== $(date '+%F %T'), $name: $server, sha256 $(sha256sum "$server" | cut -c1-12), port $port, variants $*; $(power)"
export CONTEXT=${CONTEXT:-40960}   # B-Line's context (its launchers' default is the trained one since 2026-12-29)
for variant in "$@"; do
  case "$variant" in
    qwen4-plain)  serve "$variant" "$HOME/local/bin/run-bline" MTP_DEPTH=0 -- ;;
    qwen4-mtp)    serve "$variant" "$HOME/local/bin/run-bline" MTP_DEPTH=2 -- ;;
    muse-plain)   serve "$variant" "$HOME/local/bin/run-bline-muse" DRAFTER=0 -- ;;
    muse-dblaze)  serve "$variant" "$HOME/local/bin/run-bline-muse" DRAFTER=1 -- ;;
    qwen38-plain)  serve "$variant" "$HOME/local/bin/run-bline-qwen38" MTP_DEPTH=0 DRAFTER= -- ;;
    qwen38-mtp)    serve "$variant" "$HOME/local/bin/run-bline-qwen38" DRAFTER= -- ;;
    qwen38-dflash) serve "$variant" "$HOME/local/bin/run-bline-qwen38" DRAFTER="$HOME/local/models/b-line/Qwen3.8-27B-DFlash2" -- ;;
    qwen38-dspine) serve "$variant" "$HOME/local/bin/run-bline-qwen38" DRAFTER="$HOME/local/models/b-line/Qwen3.8-27B-DSpine-b16" -- ;;
    *) echo "unknown variant $variant (qwen4-plain | qwen4-mtp | muse-plain | muse-dblaze | qwen38-plain | qwen38-mtp | qwen38-dflash)"; exit 2 ;;
  esac
done
echo "kernel GPU fault lines since $t0: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "END $(date '+%F %T'), $(power)"
