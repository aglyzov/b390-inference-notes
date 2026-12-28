#!/usr/bin/env bash
# What golden_server_test checks, on a B390, by hand: b70-serve under a VRAM limit, one b70-decode beside it for each
# golden prompt (prose, code, cjk), and the driver's pool drained between the decoders. The test itself skips on a
# B390 because it cannot drain: what the first decoder freed is in the pool when the second asks.
#
# usage: golden_by_hand.sh [server cap, GiB (24)] [decoder cap, GiB (20)]
# A prompt passes when the server's prompt ids are the golden .ids and its 32 generated ids are b70-decode's.
set -u
server_cap=${1:-24}
decoder_cap=${2:-20}
src=$HOME/local/src/intel-arc-inference-server
engine=$src/build/src/cli
snap=$HOME/local/models/hf-cache/hub/models--urakozz--Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/snapshots/84575a18f209992ef96d819b31f924b489e3d55d
out=$HOME/local/inference/scripts/b390-port/ctest/golden_by_hand
port=8137
export HF_HOME=$HOME/local/models/hf-cache

for other in b70-serve b70-decode xpu-serve serverz xemaya runz; do
  if pgrep -x "$other" > /dev/null; then
    echo "golden_by_hand: another engine is running ($other); run one at a time on this GPU" >&2
    exit 1
  fi
done
[ -r "$snap/config.json" ] || { echo "golden_by_hand: no model at $snap" >&2; exit 1; }
if ss -ltn | grep -q -E "127\.0\.0\.1:$port\b"; then
  echo "golden_by_hand: port $port is taken" >&2
  exit 1
fi
mkdir -p "$out"
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "MemAvailable $(gi MemAvailable) GiB, GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB"; }
pool_gib() { awk '/^GPUReclaim:/ { print int($2 / 1048576) }' /proc/meminfo; }
drain() {   # one pass does not always empty the pool: go again while more than 1 GiB is left, three passes at most
  local pass pool
  for pass in 1 2 3; do
    pool=$(pool_gib)
    [ "$pool" -le 1 ] && break
    echo "  drain, pass $pass ($pool GiB in the pool): $("$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1 | sed 's/^ *//')"
  done
  echo "  after the drain: $(state)"
}

# The server's pid, to be sent ONE SIGTERM whatever happens below: a second signal ends it without freeing.
server=-1
finish() {
  if [ "$server" -gt 0 ] && kill -0 "$server" 2>/dev/null; then
    kill -TERM "$server"
    wait "$server"
    echo "server: exit $? after one SIGTERM ($(state))"
  fi
}
trap finish EXIT

sampler() { while sleep 1; do echo "$(date +%T) $(state), decoder $(pgrep -x b70-decode | wc -l)"; done; }
echo "=== $(date '+%F %T'), $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%: golden_server_test's three prompts by hand, server cap $server_cap GiB, decoder cap $decoder_cap GiB ==="
echo "before: $(state)"
drain
sampler > "$out/memory.log" 2>&1 &
sampler_pid=$!
t0=$(date +%s)
B70_MAX_VRAM_GB=$server_cap stdbuf -oL "$engine/b70-serve" "$snap" --host 127.0.0.1 --port $port --spec off --parallel 1 > "$out/server.out" 2> "$out/server.log" &
server=$!
ready=
for ((i = 0; i < 600; i++)); do
  if [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/health")" = 200 ]; then ready=1; break; fi
  kill -0 "$server" 2>/dev/null || break
  sleep 1
done
[ -n "$ready" ] || { echo "server: not ready after $(( $(date +%s) - t0 )) s (exit or timeout); its log's last lines:"; tail -5 "$out/server.log"; exit 1; }
echo "server: ready in $(( $(date +%s) - t0 )) s; $(grep -m1 -E '^card 0:' "$out/server.log" | cut -c1-200)"
echo "  $(state)"
grep -E 'context|VRAM limit|prefix cache|weights' "$out/server.log" | head -6 | sed 's/^/  | /' | cut -c1-200

failures=0
first=1
for name in prose code cjk; do
  ids=$src/tests/golden/prompts/$name.ids
  python3 - "$src/tests/golden/prompts/$name.txt" > "$out/request.$name.json" <<'EOF'
import json, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text().rstrip("\n")
print(json.dumps({"prompt": text, "max_tokens": 32, "temperature": 0, "return_token_ids": True}))
EOF
  code=$(curl -s --max-time 300 -o "$out/response.$name.json" -w '%{http_code}' -H 'Content-Type: application/json' \
    --data-binary @"$out/request.$name.json" "http://127.0.0.1:$port/v1/completions")
  [ "$code" = 200 ] || { echo "$name: /v1/completions status $code: $(head -c 300 "$out/response.$name.json")"; failures=$((failures + 1)); continue; }
  [ "$first" = 1 ] || drain
  first=0
  t1=$(date +%s)
  timeout 600 env B70_MAX_VRAM_GB=$decoder_cap stdbuf -oL "$engine/b70-decode" "$snap" --ids "$ids" --n 32 --prefill > "$out/decode.$name.ids" 2> "$out/decode.$name.log"
  d=$?
  python3 - "$name" "$ids" "$out/response.$name.json" "$out/decode.$name.ids" $d $(( $(date +%s) - t1 )) <<'EOF'
import json, pathlib, sys
name, ids_path, response, decoded, d, secs = sys.argv[1:8]
golden = [int(w) for w in pathlib.Path(ids_path).read_text().split()]
body = json.load(open(response))
prompt = body["prompt_token_ids"]
served = body["choices"][0]["token_ids"]
words = pathlib.Path(decoded).read_text().split()
ok = words and all(w.isdigit() for w in words)
dec = [int(w) for w in words] if ok else []
if prompt != golden:
    print("%s: FAIL, the server's prompt ids are not the golden ones (%d against %d ids)" % (name, len(prompt), len(golden)))
    sys.exit(1)
if int(d) != 0 or not ok:
    print("%s: FAIL, b70-decode exit %s in %s s; its log's last line: %s" % (name, d, secs, pathlib.Path(decoded.replace(".ids", ".log")).read_text().strip().splitlines()[-1][:160]))
    sys.exit(1)
same = served == dec
print("%s: prompt ids identical (%d); generated ids %s (%d against %d); b70-decode %d s" % (
    name, len(golden), "identical" if same else "DIFFER", len(served), len(dec), int(secs)))
if not same:
    first = next(i for i, (a, b) in enumerate(zip(served, dec)) if a != b) if len(served) == len(dec) else min(len(served), len(dec))
    print("   they part at generated id %d: server %s, b70-decode %s" % (first, served[first:first + 6], dec[first:first + 6]))
    sys.exit(1)
EOF
  [ $? = 0 ] || failures=$((failures + 1))
done
kill "$sampler_pid" 2>/dev/null
kill -TERM "$server"   # one signal: the orderly stop
wait "$server"
server_exit=$?
server=-1               # the trap has nothing left to stop
echo "server: exit $server_exit after one SIGTERM ($(state))"
[ "$server_exit" = 0 ] || failures=$((failures + 1))
echo "END $(date '+%T'): $(( 3 - failures )) of 3 prompts pass, server cap $server_cap GiB, decoder cap $decoder_cap GiB, battery $(cat /sys/class/power_supply/BAT0/capacity)%"
exit $failures
