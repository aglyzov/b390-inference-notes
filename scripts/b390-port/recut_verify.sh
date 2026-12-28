#!/usr/bin/env bash
# Each commit of the re-cut series on its own, in the recut worktree: the build with the kernels for this die and its
# host tests (every test registered), the kernels-off build as upstream's CI makes it and its host tests (no
# HF_HOME), and the GPU tests named in GPU_AT, each in a unit of its own:
#   GPU_AT="<commit number>:<test>,<test> ..."
# usage: recut_verify.sh <branch>          Run it in the background. Results go to ctest/recut/, on disk.
set -u
branch=${1:?branch}
here=$(dirname "$(readlink -f "$0")"); out=$here/ctest/recut; mkdir -p "$out"
worktree=${RECUT_WORKTREE:-$HOME/local/src/intel-arc-inference-server-recut}
cd "$worktree" || exit 1
export HF_HOME=$HOME/local/models/hf-cache
base=$(git merge-base origin/main "$branch")
mapfile -t commits < <(git rev-list --reverse "$base..$branch")
count() { echo "exit $1; $(grep -c -E 'Test +#[0-9]+: .* Passed' "$2") passed, $(grep -c '\*\*\*Skipped' "$2") skipped, $(grep -c -E '\*\*\*(Failed|Timeout)' "$2") failed"; }
if [ ! -f build/CMakeCache.txt ]; then
  cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DB70_OCLOC_DEVICE=ptl-h > "$out/configure.main.log" 2>&1
  echo "configure (kernels for ptl-h): exit $?" | tee -a "$out/results.txt"
fi
echo "=== $(date '+%F %T'): $branch, ${#commits[@]} commits on $(git rev-parse --short "$base"); $(cat /sys/class/power_supply/AC/online | sed 's/1/on mains/;s/0/on battery/'), battery $(cat /sys/class/power_supply/BAT0/capacity)% ===" | tee -a "$out/results.txt"
for i in "${!commits[@]}"; do
  k=$((i + 1))
  git checkout -q --detach "${commits[$i]}"
  s=$(date +%s); ninja -C build > "$out/build.$k.log" 2>&1; b=$?
  line="commit $k $(git rev-parse --short HEAD) $(git log -1 --format=%s | cut -c1-64): build exit $b in $(( $(date +%s) - s )) s"
  if [ $b != 0 ]; then
    echo "$line" | tee -a "$out/results.txt"; grep -m3 -E 'FAILED|error:' "$out/build.$k.log" | cut -c1-200 | tee -a "$out/results.txt"
    continue
  fi
  ctest --test-dir build -L host -j8 > "$out/host.$k.log" 2>&1; rc=$?
  echo "$line; host tests $(count $rc "$out/host.$k.log")" | tee -a "$out/results.txt"
  s=$(date +%s); env -u HF_HOME cmake --build build-ci --target host_tests -j > "$out/build.ci.$k.log" 2>&1; b=$?
  env -u HF_HOME ctest --test-dir build-ci -L host -j8 > "$out/host.ci.$k.log" 2>&1; rc=$?
  echo "    as CI builds it (kernels off, no HF_HOME): build exit $b in $(( $(date +%s) - s )) s; host tests $(count $rc "$out/host.ci.$k.log")" | tee -a "$out/results.txt"
  for spec in ${GPU_AT:-}; do
    [ "${spec%%:*}" = "$k" ] || continue
    IFS=',' read -ra ts <<< "${spec#*:}"
    for t in "${ts[@]}"; do
      s=$(date +%s)
      systemd-run --user --scope --quiet --unit="b390-recut-$k-$t" -p OOMPolicy=kill \
          ctest --test-dir build -R "^$t\$" --timeout 1500 > "$out/gpu.$k.$t.log" 2>&1; g=$?
      echo "    GPU $t: exit $g in $(( $(date +%s) - s )) s; $(grep -E 'Test +#[0-9]+:' "$out/gpu.$k.$t.log" | head -1 | sed 's/^ *//')" | tee -a "$out/results.txt"
    done
  done
done
echo "END $(date +%T), battery $(cat /sys/class/power_supply/BAT0/capacity)%" | tee -a "$out/results.txt"
