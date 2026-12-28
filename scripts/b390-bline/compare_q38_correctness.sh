#!/usr/bin/env bash
# Qwen3.8-27B: B-Line's correctness suite (quality, needle, repeat, structured, tool-calls; greedy) against each server:
# B-Line with its DSpine b16 drafter, then the port with its DFlash 2 (the launcher's default). Each in a unit of its
# own (bench_quick.sh starts and stops the server). A failed suite does not stop the other engine's; both are reported.
# VARIANTS= names other servers: "muse-dblaze port-muse" for Muse-Glimmer-1.5-30B (B-Line with its DBlaze-P8 drafter, the
# port with Meta's DFlash 2 one).
set -u
s=$HOME/local/inference/scripts/b390-bline
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
start=$(date '+%F %T')
variants=${VARIANTS:-qwen38-dspine port-qwen38}
echo "=== chain C start $start; variants $variants; $(power) ==="
for v in $variants; do
  t0=$(date '+%T')
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit="cmp-q38c-$v" -p OOMPolicy=kill -- \
    env SCENARIOS=quality,needle,repeat,structured,tool-calls bash "$s/bench_quick.sh" "$v" > "$s/logs/correctness-$v.out" 2>&1
  rc=$?
  echo "$v: exit $rc, $t0 to $(date '+%T'); $(power)"
  grep -E 'ready after|drafter:|xenithium-bench exit|stopped with|kernel GPU fault' "$s/logs/correctness-$v.out" | cut -c1-200
  [ "$rc" = 0 ] || { echo "its last lines:"; tail -25 "$s/logs/correctness-$v.out" | cut -c1-230; }
  echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
done
echo "=== the tables ==="
for v in $variants; do echo "--- $v ---"; grep -v -E '^\s*$' "$s/logs/bench-$v.out" | cut -c1-230 | tail -n "${LINES_TO_SHOW:-70}"; done
echo "=== chain C end $(date '+%F %T'), $(power) ==="
