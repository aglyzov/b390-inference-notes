#!/usr/bin/env bash
# T19: the drafter speeds of Qwen3.8-27B on the B390 by b70-decode --ids over the golden prompts: plain, with the
# model's MTP head, and with the DFlash 2 drafter; PASSES times (2). Each run in a unit of its own (OOMPolicy=kill).
# For mains: the page's other figures are measured there. Logs in ctest/pool/t19/. Run it in the background.
set -uo pipefail
cd "$HOME/local/src/intel-arc-inference-server" || exit 2
O=${O:-$HOME/local/inference/scripts/b390-port/ctest/pool/t19}; mkdir -p "$O"   # O=: another tree's logs
export HF_HOME=$HOME/local/models/hf-cache
snap=$(grep -E '^B70_TEST_SNAPSHOT' build/CMakeCache.txt | cut -d= -f2-)
draft=$(ls -d "$HF_HOME"/hub/models--urakozz--Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/snapshots/*/ | head -1)
N=${N:-128}
PASSES=${PASSES:-2}
mem() { awk '/^MemAvailable:/ { printf "MemAvailable %.1f", $2 / 1048576 } /^GPUReclaim:/ { printf ", pool %.1f GiB", $2 / 1048576 }' /proc/meminfo; }
run() {
  local name=$1; shift
  local s=$(date +%s)
  systemd-run --user --scope --quiet --unit="b390-t19-$name" -p OOMPolicy=kill \
      build/src/cli/b70-decode "$snap" "$@" > "$O/$name.out" 2> "$O/$name.err"
  local rc=$?
  echo "$name: exit $rc after $(( $(date +%s) - s )) s; $(grep -E '^generate:' "$O/$name.err" | cut -c1-120)"
  [ "$rc" = 0 ] || tail -3 "$O/$name.err" | cut -c1-170
}
echo "=== $(date '+%F %T'): $(git rev-parse --abbrev-ref HEAD) at $(git rev-parse --short HEAD); $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%; before it $(mem); drafter $draft ==="
for pass in $(seq 1 "$PASSES"); do
  echo "--- pass $pass: plain ---"
  for p in prose code cjk; do run "plain_${p}_$pass" --ids "tests/golden/prompts/$p.ids" --n "$N"; done
  echo "--- pass $pass: the MTP head ---"
  for p in prose code cjk; do run "mtp_${p}_$pass" --ids "tests/golden/prompts/$p.ids" --n "$N" --spec mtp; done
  echo "--- pass $pass: the DFlash 2 drafter ---"
  for p in prose code cjk; do run "dflash_${p}_$pass" --ids "tests/golden/prompts/$p.ids" --n "$N" --spec dflash --draft-model "$draft"; done
done
echo "--- the greedy ids with a drafter against the plain run's, pass by pass ---"
for pass in $(seq 1 "$PASSES"); do
  for p in prose code cjk; do
    for d in mtp dflash; do
      if cmp -s "$O/plain_${p}_$pass.out" "$O/${d}_${p}_$pass.out"; then r=identical; else r="DIFFER in $(cmp "$O/plain_${p}_$pass.out" "$O/${d}_${p}_$pass.out" 2>&1 | wc -l) place(s)"; fi
      echo "pass $pass $p $d: $r"
    done
  done
done
echo "after it $(mem)"
echo "kernel GPU fault lines in the last 60 minutes: $(journalctl -k --since '-60min' --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "END $(date +%T)"
