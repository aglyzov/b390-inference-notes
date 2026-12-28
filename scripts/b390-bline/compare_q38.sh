#!/usr/bin/env bash
# Qwen3.8-27B, the port against B-Line: compare_port.sh's steps in order, each in a unit of its own (profile qwen38);
# a chain stops at a failed step and shows its last lines. The port's b70-decode leg (step "port") runs before it.
#   NAME   the comparison's folder under compare/ (required: a folder that exists is overwritten step by step)
#   STEPS  space-separated (default: bline blinedblaze bline2 portserve)
set -u
s=$HOME/local/inference/scripts/b390-bline
[ -n "${NAME:-}" ] || { echo "usage: NAME=<folder under compare/> [STEPS=\"...\"] compare_q38.sh"; exit 2; }
name=$NAME
steps=${STEPS:-bline blinedblaze bline2 portserve}
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
mema() { awk '/^MemAvailable:/ { printf "%.1f", $2 / 1048576 }' /proc/meminfo; }
start=$(date '+%F %T')
echo "=== chain Q38-B start $start, $name, steps: $steps; $(power); MemAvailable $(mema) GiB ==="
for step in $steps; do
  t0=$(date '+%T')
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit="cmp-q38-$step" -p OOMPolicy=kill -- \
    env PROFILE=qwen38 bash "$s/compare_port.sh" "$name" "$step" > "$s/logs/compare-$name-$step.out" 2>&1
  rc=$?
  echo "$step: exit $rc, $t0 to $(date '+%T'); $(power); MemAvailable $(mema) GiB"
  if [ "$rc" != 0 ]; then
    echo "the chain stops here: $step failed; its last lines:"; tail -14 "$s/logs/compare-$name-$step.out" | cut -c1-240
    echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
    exit 1
  fi
  case $step in
    bline | blinedblaze)
      # what the servers said of themselves: the integrated GPU's budget, the plan, the drafter
      for log in "$s/compare/$name/log/bline.plain.log" "$s/compare/$name/log/bline.mtp.log" "$s/compare/$name/log/bline.dflash.log"; do
        [ -f "$log" ] || continue
        echo "--- $(basename "$log"): $(wc -l < "$log") lines; its lines on the budget, the plan, the drafter ---"
        grep -n -i -E 'integrated|budget|margin|kv pool|pool|weights|GiB|drafter|mtp|dflash|slots' "$log" | head -16 | cut -c1-240
      done ;;
  esac
done
env PROFILE=qwen38 bash "$s/compare_port.sh" "$name" report > "$s/logs/compare-$name-report.out" 2>&1; echo "report: exit $?"
echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "=== chain Q38-B end $(date '+%F %T'), $(power) ==="
cut -c1-230 "$s/logs/compare-$name-report.out"
