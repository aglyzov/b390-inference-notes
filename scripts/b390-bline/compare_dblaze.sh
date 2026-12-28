#!/usr/bin/env bash
# B-Line's DBlaze-V4 drafter against each engine's own drafter on Qwen4-35B-A3B: one period, each step in a unit of
# its own (compare_port.sh does the work; its figures land in compare/<name>/). A chain stops at a failed step.
#   bline       B-Line plain and MTP depth 2 on the three prompts
#   blinedblaze B-Line with the DBlaze-V4 drafter in place of the MTP head
#   port        the port's server plain and with --spec dflash on its own int4 export
#   portdblaze  the port's server with --spec dflash on DBlaze-V4 (bf16, int8 at load), the figures as serve.dblaze.*
#   report      the tables
# The console lines land in logs/dblaze-<step>.out. usage: compare_dblaze.sh NAME [STEP...]   (default: all in order)
set -u
name=$1; shift
steps="$*"; steps=${steps:-bline blinedblaze port portdblaze report}
here=$(dirname "$(readlink -f "$0")"); out=$here/logs; mkdir -p "$out"
unit() { systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit="dblaze-$1" -p OOMPolicy=kill -- "${@:2}"; }
for step in $steps; do
  rc=0
  case $step in
    bline | blinedblaze) unit "$step" bash "$here/compare_port.sh" "$name" "$step" ;;
    port) unit port env SPECS="off dflash" bash "$here/compare_port.sh" "$name" portserve ;;
    portdblaze) unit portdblaze env SPECS=dflash DRAFT="${DBLAZE:-$HOME/local/models/b-line/Qwen4-35B-A3B-B-Line-DBlaze-V4}" LABEL=dblaze bash "$here/compare_port.sh" "$name" portserve ;;
    report) bash "$here/compare_port.sh" "$name" report ;;
    *) echo "unknown step $step (bline | blinedblaze | port | portdblaze | report)"; exit 2 ;;
  esac > "$out/dblaze-$step.out" 2>&1 || rc=$?
  echo "$step: exit $rc at $(date '+%T'), battery $(cat /sys/class/power_supply/BAT0/capacity) %, AC $(cat /sys/class/power_supply/AC/online), MemAvailable $(awk '/^MemAvailable/ { printf "%.1f", $2 / 1048576 }' /proc/meminfo) GiB"
  [ "$rc" = 0 ] || { echo "the chain stops here: $step failed; its last lines:"; tail -6 "$out/dblaze-$step.out" | cut -c1-230; exit 1; }
done
