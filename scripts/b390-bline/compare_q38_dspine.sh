#!/usr/bin/env bash
# Qwen3.8-27B with the DSpine b16 drafter on both sides (compare_port.sh, profile qwen38dspine), after the evening's
# DFlash 2 comparison: the new folder starts as a copy of that one without B-Line's DFlash 2 runs, then the steps run,
# each in a unit of its own; a chain stops at a failed step and shows its last lines. The port's "dflash" slot becomes
# its DSpine runs (PORT_SPECS=dflash, SPECS=dflash), B-Line's its DSpine ones (the blinedblaze step).
#   NAME   the new folder under compare/ (required; it must not exist)
#   FROM   the folder copied (required: one of the same period, as its plain and MTP figures are reused)
#   STEPS  space-separated (default: port blinedblaze bline2 portserve)
set -u
s=$HOME/local/inference/scripts/b390-bline
{ [ -n "${NAME:-}" ] && [ -n "${FROM:-}" ]; } || { echo "usage: NAME=<new folder> FROM=<folder of the same period> [STEPS=\"...\"] compare_q38_dspine.sh"; exit 2; }
from=$FROM; name=$NAME
steps=${STEPS:-port blinedblaze bline2 portserve}
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
mema() { awk '/^MemAvailable:/ { printf "%.1f", $2 / 1048576 }' /proc/meminfo; }
start=$(date '+%F %T')
[ -d "$s/compare/$from" ] || { echo "no folder to copy: $s/compare/$from"; exit 2; }
[ -e "$s/compare/$name" ] && { echo "$s/compare/$name exists: give the copy another NAME (or remove it by hand)"; exit 2; }
cp -a "$s/compare/$from" "$s/compare/$name"
rm -f "$s/compare/$name"/{gen,fig,log,text}/bline.dflash.*
echo "=== chain Q38-DSpine start $start: $name, a copy of $from without B-Line's DFlash 2 runs; steps: $steps; $(power); MemAvailable $(mema) GiB ==="
for step in $steps; do
  t0=$(date '+%T')
  case $step in
    port)      extra=(PORT_SPECS=dflash) ;;
    portserve) extra=(SPECS=dflash) ;;
    *)         extra=() ;;
  esac
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit="cmp-q38ds-$step" -p OOMPolicy=kill -- \
    env PROFILE=qwen38dspine "${extra[@]}" bash "$s/compare_port.sh" "$name" "$step" > "$s/logs/compare-$name-$step.out" 2>&1
  rc=$?
  echo "$step: exit $rc, $t0 to $(date '+%T'); $(power); MemAvailable $(mema) GiB"
  if [ "$rc" != 0 ]; then
    echo "the chain stops here: $step failed; its last lines:"; tail -14 "$s/logs/compare-$name-$step.out" | cut -c1-240
    echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
    exit 1
  fi
  if [ "$step" = blinedblaze ]; then
    log=$s/compare/$name/log/bline.dspine.log
    echo "--- bline.dspine.log: $(wc -l < "$log") lines; its lines on the load, the plan, the drafter ---"
    grep -n -i -E 'loaded|budget|KV pool|drafter|dspine|depth|segment|seg-rows|GiB' "$log" | head -14 | cut -c1-260
  fi
done
env PROFILE=qwen38dspine bash "$s/compare_port.sh" "$name" report > "$s/logs/compare-$name-report.out" 2>&1; echo "report: exit $?"
echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "=== chain Q38-DSpine end $(date '+%F %T'), $(power) ==="
cut -c1-230 "$s/logs/compare-$name-report.out"
