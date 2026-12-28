#!/usr/bin/env bash
# Run intel-arc-inference-server's model-free GPU tests on the B390, in order of what they risk, and stop when the
# battery runs low: a test killed by the machine dying mid-run is the one way to leave the GPU in a bad state.
#   b390_ctest_run.sh <group>     groups: l0 | decode | prefill | big | engine | all   (lists: b390_groups.json)
# Each group is one ctest run (sequential tests, ctest's own per-test timeouts), logged under /tmp/opencode/b390_ctest/.
# Skipped by label: host (no GPU), checkpoint (model files), golden (reference data), long, longctx.
set -uo pipefail
BUILD=$HOME/local/src/intel-arc-inference-server/build
OUT=/tmp/opencode/b390_ctest; mkdir -p "$OUT"
cap() { cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 100; }
on_ac() { [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ]; }
STOP_AT=${STOP_AT:-20}
group=${1:?group}
if ! python3 -c "import json,sys; g=json.load(open('/tmp/opencode/b390_groups.json')); sys.exit(0 if sys.argv[1] in g else 1)" "$group"; then
  echo "unknown group '$group' (l0, decode, prefill, big, engine, all)"; exit 2
fi
groups_to_run=$( [ "$group" = all ] && echo "l0 decode prefill big engine" || echo "$group" )
if ! on_ac && [ "$(cap)" -le "$STOP_AT" ]; then echo "refusing: battery $(cap)% and discharging (STOP_AT=$STOP_AT)"; exit 3; fi
for g in $groups_to_run; do
  re=$(python3 -c "import json,sys; print('^(' + '|'.join(json.load(open('/tmp/opencode/b390_groups.json'))[sys.argv[1]]) + ')$')" "$g")
  t0="$(date '+%F %T')"; log="$OUT/$g.$(date +%H%M%S).log"
  ( while :; do
      if ! on_ac && [ "$(cap)" -le "$STOP_AT" ]; then echo "battery $(cap)%: stopping (STOP_AT=$STOP_AT) at $(date +%T)" >> "$OUT/stopped"; pkill -INT -f "ctest --test-dir $BUILD"; exit 0; fi
      sleep 15
    done ) & watcher=$!
  ctest --test-dir "$BUILD" --output-on-failure --output-log "$log" --timeout 1500 -R "$re" 2>&1 | tail -n +2 > "$OUT/$g.summary"
  rc=${PIPESTATUS[0]}; kill $watcher 2>/dev/null; wait $watcher 2>/dev/null
  echo "group $g: ctest exit $rc, $(date '+%T'), battery $(cap)%, log $log, kernel GPU lines since $t0: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG')" >> "$OUT/runs"
  grep -E 'tests passed|tests failed|FAILED|Not Run|Timeout' "$OUT/$g.summary" | head -40
  [ -f "$OUT/stopped" ] && { echo "STOPPED: $(tail -1 "$OUT/stopped")"; exit 99; }
  [ $rc -ne 0 ] && [ "$group" = all ] && :     # a failed group does not stop the next ones under all
done
tail -3 "$OUT/runs"
exit 0
exit $rc
