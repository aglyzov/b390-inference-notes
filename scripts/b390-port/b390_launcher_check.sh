#!/usr/bin/env bash
# Start ~/local/bin/run-b70-qwen38 with the environment given and the arguments given, in a unit of its own
# (OOMPolicy=kill); wait for /health on PORT (default 8093) while the launcher lives; print what it planned and what
# the host has left; send one request; stop the server with one SIGTERM.
# A functional check: no timings. Run it in the background: it lives until the server has stopped.
set -uo pipefail
OUT=${OUT:-$HOME/local/inference/scripts/b390-port/ctest/pool}   # OUT=: another tree's logs
LOG=$OUT/launcher_check.log; rm -f "$LOG"
PORT=${PORT:-8093}   # 8080 until 2026-12-28: the launchers' default moved, that port being taken for good here
t0=$(date '+%F %T')
echo "=== $t0, $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%; before: $(awk '/^MemAvailable:/ { printf "%.2f GiB available", $2 / 1048576 } /^GPUReclaim:/ { printf ", %.2f GiB in the pool", $2 / 1048576 }' /proc/meminfo); PORT=$PORT MAX_VRAM_GB=${MAX_VRAM_GB-unset} CTX=${CTX-unset} MODEL=${MODEL:+$(basename "$MODEL")} (unset: the launcher's defaults) ==="
systemd-run --user --scope --quiet --unit=b390-launcher-check -p OOMPolicy=kill \
    /home/smart/local/bin/run-b70-qwen38 "$@" > "$LOG" 2>&1 < /dev/null &
launcher=$!
for i in $(seq 1 300); do
  c=$(curl -s -o /dev/null -w '%{http_code}' -m 2 "http://127.0.0.1:$PORT/health" 2>/dev/null)
  [ "$c" = 200 ] && break
  kill -0 "$launcher" 2>/dev/null || break
  sleep 1
done
if [ "$c" != 200 ]; then
  echo "not ready: health $c after $i s; last lines:"; tail -5 "$LOG" | cut -c1-220
  srv=$(pgrep -x b70-serve | head -1); [ -n "$srv" ] && echo "b70-serve ($srv) is still loading: this sends it nothing"
  exit 1
fi
srv=$(pgrep -x b70-serve | head -1)
grep -E '^run-b70|^card 0|^plan at max_len|^memory:|^prefix cache:|^warning|^spec:|^vision:' "$LOG" | sed -E 's/ \(RoPE.*//; s/^card 0: Intel Arc B390 \(0xB080\), 12 Xe-cores, 96 EUs, 2500 MHz, /card: /' | cut -c1-210
sleep 3
echo "host with the server idle: $(awk '/^MemAvailable:/ { printf "%.2f GiB available", $2 / 1048576 }' /proc/meminfo); ready after $i s"
printf '%s' '{"prompt": "The capital of France is", "max_tokens": 16, "temperature": 0}' > "$OUT/launcher_request.json"
s=$(date +%s)
code=$(curl -s -m 120 -o "$OUT/launcher_answer.json" -w '%{http_code}' "http://127.0.0.1:$PORT/v1/completions" -H 'content-type: application/json' -d @"$OUT/launcher_request.json")
echo "one request: http $code after $(( $(date +%s) - s )) s; $(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(repr(d["choices"][0]["text"])[:120], d.get("usage"))' "$OUT/launcher_answer.json" 2>&1 | cut -c1-200)"
sleep 1; kill -TERM "$srv"
for i in $(seq 1 160); do kill -0 "$srv" 2>/dev/null || break; sleep 0.5; done
kill -0 "$srv" 2>/dev/null && echo "server still running after 80 s" || echo "stopped on one SIGTERM, exit within $(( i / 2 )) s"
wait "$launcher" 2>/dev/null
echo "the launcher's exit code: $?; after: $(awk '/^MemAvailable:/ { printf "%.2f GiB available", $2 / 1048576 } /^GPUReclaim:/ { printf ", %.2f GiB in the pool", $2 / 1048576 }' /proc/meminfo)"
echo "kernel GPU fault lines since $t0: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
