#!/usr/bin/env bash
# Run intel-arc-inference-server's tests on the Qwen3.8-27B checkpoint, on the B390: the runnable list in
# b390_ckpt_tests.json, cheapest first, one ctest run, a battery guard, the idle inhibitor held by the caller.
#   b390_ckpt_run.sh [first] [last]     -- the slice of the list to run (default: all)
set -uo pipefail
BUILD=$HOME/local/src/intel-arc-inference-server/build
OUT=/tmp/opencode/b390_ctest; mkdir -p "$OUT"
export HF_HOME=$HOME/local/models/hf-cache
cap() { cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || echo 100; }
on_ac() { [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ]; }
STOP_AT=${STOP_AT:-20}
names=$(python3 -c "import json,sys; a=json.load(open('/tmp/opencode/b390_ckpt_tests.json')); i=int(sys.argv[1]); j=int(sys.argv[2]); print('|'.join(a[i:j]))" "${1:-0}" "${2:-100000}")
[ -n "$names" ] || { echo "empty slice"; exit 2; }
re="^($names)\$"
tag="ckpt.$(date +%H%M%S)"; t0="$(date '+%F %T')"; log="$OUT/$tag.log"
( while :; do
    if ! on_ac && [ "$(cap)" -le "$STOP_AT" ]; then echo "battery $(cap)%: stopping at $(date +%T)" >> "$OUT/stopped"; pkill -TERM -f "ctest --test-dir $BUILD"; exit 0; fi
    sleep 15
  done ) & watcher=$!
ctest --test-dir "$BUILD" --output-on-failure --output-log "$log" --timeout 3700 -R "$re" 2>&1 | tail -n +2 > "$OUT/$tag.summary"
rc=${PIPESTATUS[0]}; kill $watcher 2>/dev/null; wait $watcher 2>/dev/null
echo "checkpoint tests: ctest exit $rc, $(date '+%T'), battery $(cap)%, log $log"
grep -E 'tests passed|tests failed|Total Test time' "$OUT/$tag.summary"
echo "passed: $(grep -c -E 'Test +#[0-9]+: .* +Passed' "$OUT/$tag.summary")  skipped: $(grep -c -E '\*\*\*Skipped' "$OUT/$tag.summary")  failed: $(grep -c -E '(\*\*\*Failed|\*\*\*Timeout|\*\*\*Exception)' "$OUT/$tag.summary")"
grep -E 'Test +#[0-9]+: .*(Failed|Timeout|Exception)' "$OUT/$tag.summary" | sed -E 's/Test +#[0-9]+: //; s/ \.\.\.+ / /' | cut -c1-140
echo "kernel GPU fault lines since $t0: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG')"
[ -f "$OUT/stopped" ] && { echo "STOPPED: $(tail -1 "$OUT/stopped")"; exit 99; }
exit $rc
