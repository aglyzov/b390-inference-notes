#!/usr/bin/env bash
# The main build and its host tests, then the kernels-off build (as upstream's CI makes it) and its host tests.
# Logs land beside this script, in ctest/pool/. No GPU work: the GPU tests are run one at a time after this.
set -u
src=$HOME/local/src/intel-arc-inference-server
out=$HOME/local/inference/scripts/b390-port/ctest/pool
export HF_HOME=$HOME/local/models/hf-cache
mkdir -p "$out"
cd "$src" || exit 1
count() { echo "ctest exit $1; $(grep -c -E 'Test +#[0-9]+: .* Passed' "$2") passed, $(grep -c '\*\*\*Skipped' "$2") skipped, $(grep -c -E '\*\*\*(Failed|Timeout)' "$2") failed ($(grep -E 'tests passed' "$2" | head -1))"; }

echo "=== $(date '+%F %T'): $(git rev-parse --abbrev-ref HEAD) at $(git rev-parse --short HEAD), $(git status --porcelain | wc -l) files changed in the tree ==="
s=$(date +%s)
ninja -C build 2>&1 | grep -v -E '^\[[0-9]+/[0-9]+\] (ocloc|cd /)' | tail -12
rc=${PIPESTATUS[0]}
echo "main build: ninja exit $rc after $(( $(date +%s) - s )) s"
[ "$rc" = 0 ] || exit 1
ctest --test-dir build -L host -j8 > "$out/host_main.log" 2>&1
echo "main build, host tests: $(count $? "$out/host_main.log")"
s=$(date +%s)
cmake --build cmake-build-ci --target host_tests -j 2>&1 | tail -3
echo "kernels-off build: exit ${PIPESTATUS[0]} after $(( $(date +%s) - s )) s"
ctest --test-dir cmake-build-ci -L host -j8 > "$out/host_ci.log" 2>&1
echo "kernels-off build, host tests: $(count $? "$out/host_ci.log")"
echo "END $(date '+%F %T'), battery $(cat /sys/class/power_supply/BAT0/capacity)%"
