#!/usr/bin/env bash
# B-Line's own quick benchmark (xenithium-bench --suite quick, 15-25 min: every headline number once) against one
# B-Line server started here through its launcher and stopped with one SIGTERM after the run. Model-card sampling
# (T 0.7, top-p 0.95, top-k 20, seed 1), the conditions of the engine's B390 page (docs/ptl-b390.md, "Measured").
# The run lands in bench-runs/<time>-<variant>/ (results.json, the tables); the console in logs/bench-<variant>.out;
# the server's log in logs/bench-<variant>.server.log.
# Start the whole script inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill); the driver's pool is
# drained first. usage: bench_quick.sh VARIANT [bench arguments...]
#   VARIANT: qwen4-plain | qwen4-mtp | qwen4-dblaze | muse-plain | muse-dblaze (B-Line) | port-qwen4 (the port's b70-serve on Qwen4-35B-A3B)
#   qwen38-plain | qwen38-mtp | qwen38-dflash | qwen38-dspine (B-Line on Qwen3.8-27B: no drafter, its MTP layer, z-lab's
#   DFlash 2 drafter, Tencent's DSpine b16 drafter)
#   port-qwen38 (the port's b70-serve on Qwen3.8-27B, its DFlash 2 drafter by SPEC) | port-muse (the port's on
#   Muse-Glimmer-1.5-30B, Meta's DFlash 2 drafter by SPEC, off for plain)
#   inkling-plain | inkling-dflare (the release's own head, "DFlare", depth 5) | inkling-dblaze (B-Line's DBlaze-FT-V4)
#   (B-Line on Inkling-2-Mini) | port-inkling (the port's on it, upstream's DFlash 2 drafter by SPEC, off for plain)
#   qwen4-dblaze: B-Line's DBlaze-V4 drafter in place of the MTP head (docs/ptl-b390.md, "DFlash2")
set -u
echo 1000 > /proc/self/oom_score_adj 2>/dev/null || true   # out of memory, the kernel kills this engine first, not the desktop (2026-12-28 12:07: memory.md)
variant=$1; shift
port=${PORT:-8092}
base=http://127.0.0.1:$port
here=$(dirname "$(readlink -f "$0")")
out=$here/logs; mkdir -p "$out" "$here/bench-runs"
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
drain() {
  local pass
  for pass in 1 2 3; do
    awk '/^GPUReclaim:/ { exit !($2 < 1048576) }' /proc/meminfo && return
    "$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
  done
}
if [ "$(cat /sys/class/power_supply/AC/online)" = 0 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -lt 22 ]; then
  echo "$variant: on battery under 22 %, not started; $(power)"; exit 3
fi
export CONTEXT=${CONTEXT:-40960}   # B-Line's context (its launchers' default is the trained one since 2026-12-29)
case "$variant" in
  qwen4-plain)  set -- "$HOME/local/bin/run-bline" MTP_DEPTH=0 DRAFTER= -- "$@" ;;
  qwen4-mtp)    set -- "$HOME/local/bin/run-bline" MTP_DEPTH=2 DRAFTER= -- "$@" ;;   # DRAFTER=: the MTP head, not the launcher's default drafter
  qwen4-dblaze) set -- "$HOME/local/bin/run-bline" MTP_DEPTH=0 \
                  DRAFTER="${DBLAZE:-$HOME/local/models/b-line/Qwen4-35B-A3B-B-Line-DBlaze-V4}" -- "$@" ;;
  muse-plain)   set -- "$HOME/local/bin/run-bline-muse" DRAFTER=0 -- "$@" ;;
  muse-dblaze)  set -- "$HOME/local/bin/run-bline-muse" DRAFTER=1 -- "$@" ;;
  port-qwen4)   set -- "$HOME/local/bin/run-b70-qwen4" SPEC=auto PREFIX=4 MAX_VRAM_GB=36 PORT=8093 -- "$@"; port=8093; base=http://127.0.0.1:$port ;;   # the address is built from the port: rebuild it here
  qwen38-plain)  set -- "$HOME/local/bin/run-bline-qwen38" MTP_DEPTH=0 DRAFTER= -- "$@" ;;
  qwen38-mtp)    set -- "$HOME/local/bin/run-bline-qwen38" DRAFTER= -- "$@" ;;
  qwen38-dflash) set -- "$HOME/local/bin/run-bline-qwen38" DRAFTER="${DRAFTER:-$HOME/local/models/Qwen3.8-27B-DFlash2}" -- "$@" ;;
  qwen38-dspine) set -- "$HOME/local/bin/run-bline-qwen38" DRAFTER="${DSPINE:-$HOME/local/models/b-line/Qwen3.8-27B-DSpine-b16}" -- "$@" ;;
  port-qwen38)   set -- "$HOME/local/bin/run-b70-qwen38" PREFIX=4 MAX_VRAM_GB=36 CTX=40960 PORT=8093 -- "$@"; port=8093; base=http://127.0.0.1:$port ;;
  port-muse)     set -- "$HOME/local/bin/run-b70-muse" SPEC="${SPEC:-dflash}" PREFIX=4 MAX_VRAM_GB=36 CTX=40960 PORT=8093 -- "$@"; port=8093; base=http://127.0.0.1:$port ;;   # CTX as B-Line's Muse launcher's, so both skip the same needles
  inkling-plain)  set -- "$HOME/local/bin/run-bline-inkling" MTP_DEPTH=0 CONTEXT=40960 -- "$@" ;;   # CONTEXT as the port's, so both skip the same needles
  inkling-dflare) set -- "$HOME/local/bin/run-bline-inkling" DRAFTER= CONTEXT=40960 -- "$@" ;;   # the release's own head, B-Line's depth 5
  inkling-dblaze) set -- "$HOME/local/bin/run-bline-inkling" DRAFTER="${DBLAZE:-$HOME/local/models/b-line/B-Line-Mini-Inkling-2-Mini/DBlaze-FT-V4}" CONTEXT=40960 -- "$@" ;;
  port-inkling)   set -- "$HOME/local/bin/run-b70-inkling" PREFIX=4 MAX_VRAM_GB=36 CTX=40960 PORT=8093 -- "$@"; port=8093; base=http://127.0.0.1:$port ;;   # CTX as the comparison's on both engines
  *) echo "unknown variant $variant (qwen4-plain | qwen4-mtp | qwen4-dblaze | muse-plain | muse-dblaze | port-qwen4 | qwen38-plain | qwen38-mtp | qwen38-dflash | qwen38-dspine | port-qwen38 | port-muse | inkling-plain | inkling-dflare | inkling-dblaze | port-inkling)"; exit 2 ;;
esac
launcher=$1; shift
name=$variant${TAG:+-$TAG}   # TAG: a variant's other configuration under its own name (its log, output and run)
envs=()
while [ "${1:-}" != "--" ]; do envs+=("$1"); shift; done
shift
log=$out/bench-$name.server.log
drain
echo "=== $(date '+%F %T'), $variant: $(power); before the start $(state)"
env "${envs[@]}" "$launcher" > "$log" 2>&1 &
pid=$!
ready=0; answered=0
for i in $(seq 1 1200); do
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "$variant: the server exited before it was ready; its last lines:"; tail -8 "$log" | cut -c1-230; exit 1
  fi
  code=$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$base/health")
  [ "$code" = 000 ] || answered=1
  [ "$code" = 200 ] && { ready=1; break; }
  # a server that is up does answer something within 5 minutes: a closed port all along is the wrong address
  if [ "$i" = 300 ] && [ "$answered" = 0 ]; then
    echo "$variant: nothing answers on $base after 300 s while the server is up: is this its port?"; kill -TERM "$pid"; wait "$pid"; exit 1
  fi
  sleep 1
done
if [ "$ready" != 1 ]; then
  echo "$variant: not ready after $i s; one SIGTERM"; kill -TERM "$pid"; wait "$pid"; tail -4 "$log" | cut -c1-230; exit 1
fi
echo "ready after $((i + 1)) s; then $(state)"
# what drafts: the server's own line, so a variant that meant a drafter is seen to have one
# (B-Line names a block drafter "DFlash 2 drafter <folder> (block 8)" or "(block 16, ...)", DSpine included, and on Muse
#  "DFlash-2 drafter <folder>: block 16, ..."; on Inkling "native DFlare drafter loaded (<folder>/mtp.safetensors,
#  depth=5, ...", the same line for its DBlaze-FT-V4; the port's own line)
d=$(grep -m1 -o -E 'MTP drafter \(depth [0-9]+[,)]|DFlash 2 drafter [^ ]+ \(block [0-9]+[,)]|DFlash-2 drafter [^:]+: block [0-9]+|DFlare drafter loaded \([^,]+, depth=[0-9]+|no drafter|speculative decoding [a-z]+(, K <= [0-9]+)?' "$log")
echo "drafter: ${d:-none named in the server log}"
suite=(--suite "${SUITE:-quick}"); [ -z "${SCENARIOS:-}" ] || suite=(--scenario "$SCENARIOS")   # SCENARIOS=prefill,deep-decode: these alone
s=$(date +%s)
"$HOME/local/src/b-line/build/xenithium-bench" run --url "$base" "${suite[@]}" --name "$name" --out "$here/bench-runs" "$@" \
  > "$out/bench-$name.out" 2>&1
rc=$?
echo "xenithium-bench exit $rc after $(( $(date +%s) - s )) s; $(state)"
echo "--- the tables ---"
grep -v -E '^\s*$' "$out/bench-$name.out" | cut -c1-260 | tail -n "${LINES_TO_SHOW:-70}"
kill -TERM "$pid"
wait "$pid"
echo "stopped with exit $? at $(date '+%F %T'): $(tail -1 "$log" | cut -c1-200)"
# the port's engine outlives its launcher by a few seconds, and every launcher refuses while it runs: wait it out
for i in $(seq 1 360); do pgrep -x b70-serve > /dev/null || break; sleep 0.5; done
echo "kernel GPU fault lines since the start: $(journalctl -k --since "@$((s - 120))" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
exit "$rc"   # the benchmark's own status, so a chain can stop on it
