#!/usr/bin/env bash
# Each commit of the folded branch on its own: built whole with the kernels for this die, the host tests as upstream's CI
# runs them (no HF_HOME), and on the GPU the test the commit stands on. Where a commit fixes a test, that test is also
# run one commit earlier, to see it fail without the change.
#
# usage: fold_verify.sh [branch] [log directory] ["<commit numbers>"]
# The numbers name the commits to run; all of them when none are given.
# Results go to the log directory (default: beside this script, in ctest/fold/), on disk. The worktree is
# FOLD_WORKTREE, by default ~/local/src/intel-arc-inference-server-b390-fold, with its build directory kept between
# the commits, so that a second run is incremental.
set -u
branch=${1:-b390-fold}
here=$(dirname "$(readlink -f "$0")")
out=${2:-$here/ctest/fold}
only=${3:-}
worktree=${FOLD_WORKTREE:-$HOME/local/src/intel-arc-inference-server-b390-fold}
mkdir -p "$out"
cd "$worktree" || exit 1
git checkout -q --detach "$branch" || exit 1
mapfile -t commits < <(git rev-list --reverse d914adc..HEAD)
declare -A HERE=( [1]="context_test" [2]="scratch_reserve_test" [3]="plannable_memory_test golden_server_test" [7]="prefill_scratch_test" )
declare -A WITHOUT=( [1]="scratch_reserve_test" [6]="prefill_scratch_test" )   # the commit before the one that fixes it
avail=$(awk '/^MemAvailable:/ { print int($2 / 1048576) }' /proc/meminfo)
if [ "$avail" -lt 16 ]; then
  echo "MemAvailable is $avail GiB: the build and the tests want 16 or more" | tee -a "$out/results.txt"
  exit 1
fi

s=$(date +%s)
if [ ! -f build/CMakeCache.txt ]; then
  env -u HF_HOME cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DB70_OCLOC_DEVICE=ptl-h > "$out/configure.log" 2>&1
  echo "configure: exit $? in $(( $(date +%s) - s )) s" | tee -a "$out/results.txt"
fi
echo "=== $(date '+%F %T'), $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)%, MemAvailable $avail GiB: $branch, ${#commits[@]} commits, one build each ===" | tee -a "$out/results.txt"

run() {   # run <test> <note>: one GPU test on its own
  local t=$1 note=${2:-} rc
  if ! ctest --test-dir build -N -R "^$t\$" 2>/dev/null | grep -q -E 'Test +#[0-9]+'; then
    echo "    GPU $t: not registered at commit $k"
    return
  fi
  env -u HF_HOME ctest --test-dir build -R "^$t\$" --timeout 900 > "$out/gpu.$k.$t.log" 2>&1; rc=$?
  echo "    GPU $t: ctest exit $rc, $(grep -E 'Test +#[0-9]+: .* (Passed|Failed|Skipped)' "$out/gpu.$k.$t.log" | sed -E 's/ +/ /g; s/Test +#[0-9]+: //' | head -1 | cut -c1-80)$note"
}

for i in "${!commits[@]}"; do
  k=$((i + 1))
  if [ -n "$only" ] && ! grep -q -w "$k" <<< "$only"; then continue; fi
  git checkout -q --detach "${commits[$i]}"
  s=$(date +%s)
  env -u HF_HOME ninja -C build > "$out/build.$k.log" 2>&1
  b=$?
  echo "commit $k $(git rev-parse --short HEAD) $(git log -1 --format=%s | cut -c1-70): build exit $b in $(( $(date +%s) - s )) s" | tee -a "$out/results.txt"
  if [ $b != 0 ]; then
    grep -m3 -E 'FAILED|error:' "$out/build.$k.log" | cut -c1-200 | tee -a "$out/results.txt"
    continue
  fi
  env -u HF_HOME ctest --test-dir build -L host -j8 > "$out/host.$k.log" 2>&1; rc=$?
  echo "    host tests: $(grep -c -E 'Test +#[0-9]+: .* Passed' "$out/host.$k.log") passed, $(grep -c -E '\*\*\*Skipped' "$out/host.$k.log") skipped, $(grep -c -E '\*\*\*Failed' "$out/host.$k.log") failed, ctest exit $rc" | tee -a "$out/results.txt"
  for t in ${HERE[$k]:-}; do run "$t" | tee -a "$out/results.txt"; done
  for t in ${WITHOUT[$k]:-}; do run "$t" "   <- wanted: it fails until the next commit" | tee -a "$out/results.txt"; done
done
echo "END $(date '+%F %T'), battery $(cat /sys/class/power_supply/BAT0/capacity)%" | tee -a "$out/results.txt"
