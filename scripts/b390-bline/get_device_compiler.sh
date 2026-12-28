#!/usr/bin/env bash
# The device compiler B-Line's own build recipe uses for the ahead-of-time step (scripts/b70/get-neo-26.44.sh):
# ocloc 26.44.40734.8 with IGC 2.43.9 and gmmlib 22.10.2, unpacked from Intel's packages and never installed.
# This machine's IGC 2.44.5 crashes on one of the engine's kernels for ptl-h ("VISA builder API call failed").
# Only the build uses this copy; the server runs on the system runtime (the same 26.44 release).
# Unpacked with ar and tar, as there is no dpkg-deb here. The sums are those of B-Line's script.
set -euo pipefail
neo=$HOME/local/neo-26.44.40734.8
mkdir -p "$neo/debs" "$neo/root"
cd "$neo/debs"
cat > SHA256SUMS <<'SUMS'
552916f771d8ec69a04e88f7c5a760f29c9cb2302dbf721ebde2144eae94817f  intel-igc-core-2_2.43.9+23453_amd64.deb
aec09bf2e1f30f6bfb79597a42b3f7d9935c5835c5cfbf863f28ceff48fc88d6  intel-igc-opencl-2_2.43.9+23453_amd64.deb
fc73b67627c85682c2f9c47266f30fe20922801a65e62f863923af07fd67617e  intel-ocloc_26.44.40734.8-0_amd64.deb
053fceadb84a1d2f9a30a0d1bc9b16424b3f1a90cc49900fcd80aadcf25c8a4d  libigdgmm12_22.10.2_amd64.deb
SUMS
igc=https://github.com/intel/intel-graphics-compiler/releases/download/v2.43.9
neo_url=https://github.com/intel/compute-runtime/releases/download/26.44.40734.8
get() { [ -f "$2" ] || curl -sS -L --fail --retry 8 --retry-all-errors -o "$2" "$1/$2"; }
for f in intel-igc-core-2_2.43.9+23453_amd64.deb intel-igc-opencl-2_2.43.9+23453_amd64.deb; do get "$igc" "$f"; done
for f in intel-ocloc_26.44.40734.8-0_amd64.deb libigdgmm12_22.10.2_amd64.deb; do get "$neo_url" "$f"; done
sha256sum -c SHA256SUMS
for f in *.deb; do
  member=$(ar t "$f" | grep -E '^data\.tar')
  ar x "$f" "$member" && tar -xf "$member" -C "$neo/root" && rm -f "$member"
done
for p in root/usr/lib/x86_64-linux-gnu/libigdgmm.so.12 root/usr/local/lib/libigc.so.2 root/usr/bin/ocloc-26.44.1; do
  [ -e "$neo/$p" ] || { echo "missing $neo/$p" >&2; exit 1; }
done
echo "unpacked into $neo/root (not installed): $(du -sh "$neo/root" | cut -f1)"
