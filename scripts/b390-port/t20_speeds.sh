#!/usr/bin/env bash
# T20: the B390's speeds with b70-decode on the Qwen3.8-27B test snapshot: both prompt passes by --bench at LENGTHS
# (512,2048,4096), then decoding by --ids over N ids (128). Each run in a unit of its own (OOMPolicy=kill). For
# mains: the figures it is compared with were measured there. Logs in ctest/pool/t20/. Run it in the background.
set -uo pipefail
cd "$HOME/local/src/intel-arc-inference-server" || exit 2
O=${O:-$HOME/local/inference/scripts/b390-port/ctest/pool/t20}; mkdir -p "$O"   # O=: another tree's logs
export HF_HOME=$HOME/local/models/hf-cache
snap=$(grep -E '^B70_TEST_SNAPSHOT' build/CMakeCache.txt | cut -d= -f2-)
LENGTHS=${LENGTHS:-512,2048,4096}
N=${N:-128}
ARGS=${ARGS:-}   # the bench runs' extra arguments: "--max-len 40000 --max-vram-gb 40" for the 32,000-token rows
mem() { awk '/^MemAvailable:/ { printf "MemAvailable %.1f", $2 / 1048576 } /^GPUReclaim:/ { printf ", pool %.1f GiB", $2 / 1048576 }' /proc/meminfo; }
run() {
  local name=$1; shift
  local s=$(date +%s)
  systemd-run --user --scope --quiet --unit="b390-t20-$name" -p OOMPolicy=kill \
      build/src/cli/b70-decode "$snap" "$@" > "$O/$name.out" 2> "$O/$name.err"
  local rc=$?
  echo "=== $(date +%T), $name: exit $rc after $(( $(date +%s) - s )) s; after it $(mem); $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)% ==="
  grep -E '^card 0:|^prefill backend' "$O/$name.err" | cut -c1-170
  [ "$rc" = 0 ] || tail -3 "$O/$name.err" | cut -c1-170
}
echo "=== $(date '+%F %T'): $(git rev-parse --abbrev-ref HEAD) at $(git rev-parse --short HEAD); before it $(mem) ==="
run bf16 --bench --prefill-length "$LENGTHS" $ARGS
run int8 --bench --prefill-length "$LENGTHS" --prefill-backend l0-int8 $ARGS
run ids --ids tests/golden/prompts/prose.ids --n "$N"   # 2.0.0: no --prefill, the prompt pass is the only path
for n in bf16 int8; do echo "--- $n, the rows on stdout ---"; cut -c1-240 "$O/$n.out"; done
echo "--- ids ---"; grep -E '^prefill:|^generate:' "$O/ids.err" | cut -c1-160; echo "ids on stdout: $(wc -l < "$O/ids.out")"
echo "kernel GPU fault lines in the last 30 minutes: $(journalctl -k --since '-30min' --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "END $(date +%T)"
