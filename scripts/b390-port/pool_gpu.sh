#!/usr/bin/env bash
# The eighth commit, which counts the driver's pool at the hardware gate, on the GPU: the gate's own test, then
# golden_server_test as ctest runs it, or the tests named as arguments. No drain by hand anywhere: the figure counts
# the pool. Each test runs in a unit of its own (OOMPolicy=kill): a memory kill inside takes that unit, not the
# session that started it. A sampler writes the memory every SAMPLE seconds. Logs land beside pool_build.sh's, in
# ctest/pool/.
set -u
src=$HOME/local/src/intel-arc-inference-server
out=${OUT:-$HOME/local/inference/scripts/b390-port/ctest/pool}   # OUT=: another tree's logs (2.0.0's in ctest/v2)
export HF_HOME=$HOME/local/models/hf-cache
if pgrep -x ninja > /dev/null; then echo "pool_gpu: ninja is running; one at a time" >&2; exit 1; fi
running=$("$HOME/local/bin/engine-running") || { echo "pool_gpu: engine-running failed, status $?" >&2; exit 1; }
[ -z "$running" ] || { echo "pool_gpu: another engine is running ($running); one at a time" >&2; exit 1; }
mkdir -p "$out"
cd "$src" || exit 1
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
vm() { awk -v k="$1" '$1 == k {print $2}' /proc/vmstat; }
state() {
  # the kernel's counters: kswapd's runs, huge-page faults that fell back, pages kswapd scanned; free blocks of 1, 2 and
  # 4 MiB in the Normal zone (/proc/buddyinfo, orders 8, 9 and 10)
  echo "MemAvailable $(gi MemAvailable) GiB, MemFree $(gi MemFree), GPUActive $(gi GPUActive), pool $(gi GPUReclaim), stall $(awk '/^full/ {print $2}' /proc/pressure/memory), servers $(pgrep -x b70-serve | wc -l), decoders $(pgrep -x b70-decode | wc -l), kswapd-runs $(vm pageoutrun), thp-fallback $(vm thp_fault_fallback), kswapd-scanned $(vm pgscan_kswapd), blocks8-9-10 $(awk '/Normal/ {print $13, $14, $15}' /proc/buddyinfo)"
}
sampler() { while sleep "${SAMPLE:-2}"; do echo "$(date +%T) $(state)"; done; }
supply() { cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'; }

echo "=== $(date '+%F %T'), $(supply), battery $(cat /sys/class/power_supply/BAT0/capacity)%: $(git rev-parse --abbrev-ref HEAD) at $(git rev-parse --short HEAD), tree changes $(git status --porcelain | wc -l) ==="
echo "before: $(state)"
t0=$(date +%s)
sampler > "$out/gpu_memory.log" 2>&1 &
sampler_pid=$!
trap 'kill "$sampler_pid" 2>/dev/null' EXIT
if [ $# -gt 0 ]; then tests=("$@"); else tests=(plannable_memory_test golden_server_test); fi
for t in "${tests[@]}"; do
  if [ -n "${BUDGET:-}" ] && [ $(( $(date +%s) - t0 )) -ge "$BUDGET" ]; then
    echo "STOPPED after $(( ($(date +%s) - t0) / 60 )) min (BUDGET=${BUDGET} s) before $t"; exit 99
  fi
  if [ "$(cat /sys/class/power_supply/AC/online)" != 1 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -le "${STOP_AT:-20}" ]; then
    echo "STOPPED on battery ($(cat /sys/class/power_supply/BAT0/capacity)%) before $t"; exit 99
  fi
  s=$(date +%s)
  systemd-run --user --scope --quiet --unit="b390-pool-$t" -p OOMPolicy=kill \
    ctest --test-dir build -R "^$t\$" --timeout "${TIMEOUT:-1500}" -V > "$out/$t.log" 2>&1
  rc=$?
  line="$t: exit $rc after $(( $(date +%s) - s )) s; $(grep -E 'Test +#[0-9]+:' "$out/$t.log" | head -1 | sed 's/^ *//')"
  echo "$line"
  echo "$(date '+%F %T') $(git rev-parse --short HEAD) $line (battery $(cat /sys/class/power_supply/BAT0/capacity)%)" >> "$out/results.log"
  echo "  after it: $(state)"
done
echo "END $(date '+%F %T'), battery $(cat /sys/class/power_supply/BAT0/capacity)%"
