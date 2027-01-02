#!/usr/bin/env bash
# Build the image of Sybil Solutions' recipe as their accepted launch pins it (local-ai-registry at 17b1862f, the
# launch's build.commit): the Dockerfile, the entrypoint and the pruned draft vocabulary of
# data/sources/ornith-b390-exl3/, taken from that commit, on the base image by digest. The Dockerfile fetches
# trellis-serve at 0fab6452, installs oneDNN 2026.0.2 and compiles three SYCL libraries in the image (their build:
# 100 s once the base is in). A build context of those three files, laid out at their paths in the registry: all that
# the Dockerfile copies from it. Nothing on the GPU. The build log lands in logs/build.log beside this script.
# The base image comes over the network first (lmsysorg/sglang at the digest below: more than 10 GB).
#   build.sh [--pull-only]
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
pin=17b1862f0ba977c360060b964a8da25ae0022804
base=https://raw.githubusercontent.com/sybil-solutions/local-ai-registry/$pin/data/sources/ornith-b390-exl3
digest=e4e10d66de374e6e8cc88136e8dbfc3182787070df8a48e581fb007cc7a51c36
mkdir -p "$here/logs"
if [ "${1:-}" = --pull-only ]; then
  exec docker pull "lmsysorg/sglang@sha256:$digest"
fi
ctx=$(mktemp -d /tmp/opencode/sglang-build.XXXXXX)
trap 'rm -rf "$ctx"' EXIT
mkdir -p "$ctx/data/sources/ornith-b390-exl3"
for f in Dockerfile entrypoint.sh draft-vocab-256.json; do
  curl -sSfL -o "$ctx/data/sources/ornith-b390-exl3/$f" "$base/$f"
done
grep -q "sha256:$digest" "$ctx/data/sources/ornith-b390-exl3/Dockerfile" || { echo "the pinned Dockerfile does not name the base digest" >&2; exit 1; }
docker build -f "$ctx/data/sources/ornith-b390-exl3/Dockerfile" -t ornith-b390-recipe "$ctx" 2>&1 | tee "$here/logs/build.log"
docker image inspect ornith-b390-recipe --format 'ornith-b390-recipe: {{.Id}}, {{.Size}} bytes'
