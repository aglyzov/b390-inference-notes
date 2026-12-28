#!/usr/bin/env bash
# B-Line for the Arc B390: the oneAPI compiler already on this machine (2026.3), oneDNN 3.15's SYCL build unpacked
# under ~/local/dnnl (the engine drives oneDNN through dnnl::sycl_interop, so the reference build does not do).
# The device code is compiled ahead of time by ocloc 26.44 with IGC 2.43.9 (get_device_compiler.sh), the compiler
# B-Line's own build recipe uses: the system's IGC 2.44.5 crashes on one kernel for ptl-h.
# Stops itself at 20 % battery while not on mains; ninja resumes where it stopped on the next run.
set -euo pipefail
export XEN_DNNL_ROOT=$HOME/local/dnnl/onednn-v3.15-sycl-linux-x64
neo=$HOME/local/neo-26.44.40734.8
cd "$HOME/local/src/b-line"
# a wrapper named ocloc first on PATH: the 2.43.9 compiler with its own libraries
w=build/.ocloc-2439; mkdir -p "$w"
cat > "$w/ocloc" <<WRAP
#!/bin/sh
export LD_LIBRARY_PATH="$neo/root/usr/lib/x86_64-linux-gnu:$neo/root/usr/local/lib:\${LD_LIBRARY_PATH:-}"
exec "$neo/root/usr/bin/ocloc-26.44.1" "\$@"
WRAP
chmod 0755 "$w/ocloc"
export PATH="$PWD/$w:$PATH"
# shellcheck disable=SC1091
source scripts/oneapi-env.sh
command -v icpx > /dev/null || { echo "icpx not found" >&2; exit 1; }
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=icpx -DXENITHIUM_SYCL_DEVICE=ptl-h
ninja -C build -j "${JOBS:-12}" xenithium-server xenithium-bench &
ninja_pid=$!
ac=/sys/class/power_supply/AC/online
cap=/sys/class/power_supply/BAT0/capacity
while kill -0 "$ninja_pid" 2> /dev/null; do
  if [ "$(cat "$ac")" = 0 ] && [ "$(cat "$cap")" -le 20 ]; then
    echo "battery at $(cat "$cap") % and not on mains: build stopped (run again to resume)" >&2
    pkill -TERM -P "$ninja_pid" || true
    kill -TERM "$ninja_pid" 2> /dev/null || true
    wait "$ninja_pid" || true
    exit 75
  fi
  sleep 60
done
wait "$ninja_pid"
echo "build.sh: done at $(date '+%F %T'), battery $(cat "$cap") %, AC $(cat "$ac")"
