#!/usr/bin/env bash
# Run tests one at a time: b390_tests_one_by_one.sh <list file> <tag>
# A GPU test's memory goes into the reclaimable pool when it exits, and the next one plans against what /proc/meminfo
# says is available: the pool is drained (two passes at most) when more than 6 GiB of it is there. The battery guard
# stops the run at STOP_AT when the laptop is not on mains. Results are written under ctest/one_by_one/ beside this
# script, on disk (a reboot emptied /tmp/opencode on 2026-12-25 and took a run's results with it).
# The environment is the tests': B70_MAX_VRAM_GB set here caps every server a test starts.
set -uo pipefail
BUILD=$HOME/local/src/intel-arc-inference-server/build
OUT=$HOME/local/inference/scripts/b390-port/ctest/one_by_one; mkdir -p "$OUT"
export HF_HOME=$HOME/local/models/hf-cache
list=$1; tag=$2
results="$OUT/$tag.results"; : > "$results"
cap() { cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 100; }
on_ac() { [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ]; }
pool() { awk '/^GPUReclaim:/ { print int($2 / 1048576) }' /proc/meminfo; }
STOP_AT=${STOP_AT:-20}
n=0
while read -r name; do
  [ -n "$name" ] || continue
  n=$((n + 1))
  if ! on_ac && [ "$(cap)" -le "$STOP_AT" ]; then
    echo "STOPPED battery $(cap)% before $name ($(date +%T))" >> "$results"; exit 99
  fi
  if [ "$(pool)" -gt 6 ]; then
    for pass in 1 2; do
      [ "$(pool)" -gt 6 ] || break
      ~/local/bin/gpu-reclaim-pressure > /dev/null 2>&1
    done
  fi
  t0=$(date +%s); fault0=$(journalctl -k --since '-5s' --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG')
  ctest --test-dir "$BUILD" --output-on-failure --output-log "$OUT/$tag.$n.log" -R "^${name}\$" > "$OUT/$tag.$n.summary" 2>&1
  rc=$?; dt=$(( $(date +%s) - t0 ))
  line=$(grep -E 'Test +#[0-9]+:' "$OUT/$tag.$n.summary" | tail -1 | sed -E 's/ +/ /g' | cut -c1-90)
  printf '%-46s rc=%-2s %5ss  batt %s%%  pool %sGiB  %s\n' "$name" "$rc" "$dt" "$(cap)" "$(pool)" "${line#* }" >> "$results"
done < "$list"
echo "END after $n tests ($(date +%T), battery $(cap)%)" >> "$results"
