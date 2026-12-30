#!/usr/bin/env bash
# The launcher run-b70-qwen38 in a unit of its own (OOMPolicy=kill), restore_tail_repro.sh's three requests against
# it (the prompt shape that reset the card on 2026-12-29, before the tap staging was 255 rows longer), then one SIGTERM
# once idle. Starts and stops its own engine, and refuses through the launcher while another runs. The engine's console
# is $OUT/restore_tail_server.log; the requests' answers under logs/restore-tail-repro-<date>/ (the repro's).
# Usage: restore_tail_served.sh [launcher arguments]   - the environment is the launcher's (PORT, CTX, MAX_VRAM_GB...).
# Run it in the background: it lives until the server has stopped.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$HOME/local/inference/scripts/b390-port/ctest/pool}; mkdir -p "$OUT"   # OUT=: another tree's logs
PORT=${PORT:-8093}
LOG=$OUT/restore_tail_server.log; rm -f "$LOG"
t0=$(date '+%F %T')
echo "=== $t0, $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%; $(git -C "$HOME/local/src/intel-arc-inference-server" rev-parse --abbrev-ref HEAD) at $(git -C "$HOME/local/src/intel-arc-inference-server" rev-parse --short HEAD); before: $(awk '/^MemAvailable:/ { printf "%.2f GiB available", $2 / 1048576 } /^GPUReclaim:/ { printf ", %.2f GiB in the pool", $2 / 1048576 }' /proc/meminfo)"
systemd-run --user --scope --quiet --unit=b390-restore-tail -p OOMPolicy=kill \
    "$HOME/local/bin/run-b70-qwen38" "$@" > "$LOG" 2>&1 < /dev/null &
launcher=$!
c=000
for i in $(seq 1 300); do
  c=$(curl -s -o /dev/null -w '%{http_code}' -m 2 "http://127.0.0.1:$PORT/health" 2>/dev/null)
  [ "$c" = 200 ] && break
  kill -0 "$launcher" 2>/dev/null || break
  sleep 1
done
if [ "$c" != 200 ]; then
  echo "not ready: health $c after $i s; last lines:"; tail -5 "$LOG" | cut -c1-220
  exit 1   # the launcher refused, or its server died loading: nothing was sent to either
fi
echo "ready after $i s"
grep -E '^card 0|^prefix cache:|^warning|^spec:|^vision:|^load' "$LOG" | sed -E 's/^card 0: Intel Arc B390 \(0xB080\), 12 Xe-cores, 96 EUs, [0-9]+ MHz, /card: /' | cut -c1-210
sleep 3
"$here/restore_tail_repro.sh" "$PORT" "$LOG"
rc=$?
sleep 2
srv=$(pgrep -x b70-serve | head -1)
if [ -n "$srv" ]; then
  kill -TERM "$srv"
  for i in $(seq 1 160); do kill -0 "$srv" 2>/dev/null || break; sleep 0.5; done
  kill -0 "$srv" 2>/dev/null && echo "server still running after 80 s" || echo "stopped on one SIGTERM, exit within $(( i / 2 )) s"
fi
wait "$launcher" 2>/dev/null
echo "restore_tail_repro.sh: exit $rc; the launcher's exit code: $?; kernel GPU fault lines since $t0: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset'); after: $(awk '/^MemAvailable:/ { printf "%.2f GiB available", $2 / 1048576 } /^GPUReclaim:/ { printf ", %.2f GiB in the pool", $2 / 1048576 }' /proc/meminfo)"
echo "END $(date '+%F %T')"
exit $rc
