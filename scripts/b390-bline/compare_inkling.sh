#!/usr/bin/env bash
# Inkling-2-Mini, the port against B-Line (compare_port.sh, profile inkling): the steps in order, each in a unit of its
# own; a chain stops at a failed step and shows its last lines. The port's b70-decode leg (step "port") first: plain,
# the model's own head (DSpark) and DFlash 2 by ids. B-Line's engine on this model echoes and scores a sequence, so its
# plain server (step "bline") turns every id into text, and its last start (step "bline2") scores every sequence under
# its model token by token. The port's server runs plain and DFlash 2 (its DSpark run is b70-decode's: the server
# refuses --spec mtp on one card, upstream 1.15.0).
# PASSES=2 runs the three server steps (bline, blinedblaze, portserve) once more in <NAME>-p2, a third time in -p3: the
# machine's speed moves a few per cent between identical runs, and compare_ids.py passes gives the medians over the
# folders at the end.
#   NAME    the comparison's folder under compare/ (required: a folder that exists is overwritten step by step)
#   STEPS   space-separated (default: port bline blinedblaze portserve bline2)
#   PASSES  the passes of the three server steps (default 1)
set -u
s=$HOME/local/inference/scripts/b390-bline
[ -n "${NAME:-}" ] || { echo "usage: NAME=<folder under compare/> [STEPS=\"...\"] [PASSES=2] compare_inkling.sh"; exit 2; }
name=$NAME
steps=${STEPS:-port bline blinedblaze portserve bline2}
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
mema() { awk '/^MemAvailable:/ { printf "%.1f", $2 / 1048576 }' /proc/meminfo; }
start=$(date '+%F %T')
echo "=== chain INKLING start $start, $name, steps: $steps, passes: ${PASSES:-1}; $(power); MemAvailable $(mema) GiB ==="
one() {  # folder, step: in a unit of its own; the chain's console lines for it
  local name=$1 step=$2 t0 rc logs=() f log
  t0=$(date '+%T')
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit="cmp-inkling-$step-$$-$RANDOM" -p OOMPolicy=kill -- \
    env PROFILE=inkling bash "$s/compare_port.sh" "$name" "$step" > "$s/logs/compare-$name-$step.out" 2>&1
  rc=$?
  echo "$name $step: exit $rc, $t0 to $(date '+%T'); $(power); MemAvailable $(mema) GiB"
  if [ "$rc" != 0 ]; then
    echo "the chain stops here: $step failed; its last lines:"; tail -14 "$s/logs/compare-$name-$step.out" | cut -c1-240
    return 1
  fi
  case $step in
    port)
      echo "--- the port's decode runs and bench rows ---"
      grep -E '^port |l0 pp|l0-int8 pp' "$s/logs/compare-$name-$step.out" | cut -c1-240 | head -16 ;;
    bline)        logs=(bline.plain.log) ;;
    blinedblaze)  logs=(bline.dblaze.log) ;;
    portserve)    logs=(serve.off.log serve.dflash.log) ;;
    bline2)       logs=(bline.decode.log) ;;
  esac
  # what the servers said of themselves: the integrated GPU's budget, the plan, the drafter
  for f in "${logs[@]}"; do
    log=$s/compare/$name/log/$f
    [ -f "$log" ] || continue
    echo "--- $f: $(wc -l < "$log") lines; its lines on the budget, the plan, the drafter ---"
    grep -n -i -E 'integrated|budget|margin|kv pool|pool|weights|GiB|drafter|dflash|slots|plan' "$log" | head -14 | cut -c1-240
  done
}
for step in $steps; do one "$name" "$step" || { echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"; exit 1; }; done
for pass in $(seq 2 "${PASSES:-1}"); do
  for step in bline blinedblaze portserve; do one "$name-p$pass" "$step" || exit 1; done
  env PROFILE=inkling bash "$s/compare_port.sh" "$name-p$pass" report > "$s/logs/compare-$name-p$pass-report.out" 2>&1; echo "$name-p$pass report: exit $?"
done
env PROFILE=inkling bash "$s/compare_port.sh" "$name" report > "$s/logs/compare-$name-report.out" 2>&1; echo "report: exit $?"
echo "kernel GPU fault lines since the start: $(journalctl -k --since "$start" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "=== chain INKLING end $(date '+%F %T'), $(power) ==="
cut -c1-230 "$s/logs/compare-$name-report.out"
if [ "${PASSES:-1}" -gt 1 ]; then
  folders=$(for pass in $(seq 2 "$PASSES"); do echo -n " $s/compare/$name-p$pass"; done)
  echo "--- the passes: each server's speed on each prompt in each folder, and the median ---"
  python3 "$s/compare_ids.py" passes "$s/compare/$name" $folders | cut -c1-230
fi
