#!/usr/bin/env bash
# One start of run-sglang after another, each asked a measured round (scripts/measured-round/round.py): the three
# golden prompts on one stream, on 2 and 4 streams, and the prompt pass at 2,000, 8,000 and 32,000 tokens.
# The driver's pool is drained before each start (memory.md). Readiness is GET /health = 200. The real footprint is
# read from the kernel after it and after the round: MemAvailable, GPUActive and the pool (state), and what the
# engine's processes keep resident on the GPU (drm-resident-gtt of their DRM clients, in their fdinfo), since the
# server's own figures leave the driver's allocations out. Then the server's own lines for each step of the round
# (its decode and prefill throughput, its draft's acceptance), and the stop by bin/stop-engine: the GPU still for
# 2 s, then one SIGTERM, as the recipe's rule asks (no request in flight).
# The launcher's log lands in logs/<name>.<variant>.log and this script's output is yours to redirect.
#   round.sh NAME VARIANT...    VARIANT: mtp (the recipe's one draft) | plain (DRAFT=0: the control) | recipe (the
#                               recipe as pinned: the draft and MAX_TOKENS=1048576, 37-38 GiB on their machine)
#                               PORT (8000), ONLY (the round's steps, default golden,streams,long), STREAMS (2 4)
set -u
name=$1; shift
port=${PORT:-8000}
base=http://127.0.0.1:$port
here=$(dirname "$(readlink -f "$0")")
round=$here/../measured-round/round.py
out=$here/logs; mkdir -p "$out"
# power, state, drain, tree, gtt: scripts/measured-round/host.sh, shared with the Strata chain
source "$here/../measured-round/host.sh"
served() {  # the server's own lines for each step of the round: its decode and prefill throughput and the draft's
            # acceptance, by the step's start times in the round's report; medians, with the least and the most
  python3 - "$1" "$2" <<'PY'
import re, statistics, sys
log, report = sys.argv[1], sys.argv[2]
ticks = re.findall(r'^(\d\d:\d\d:\d\d) --- (.*)', open(report).read(), re.M)
assert ticks, 'no step times in the round\'s report'
rows = []
for line in open(log, errors='replace'):
    line = re.sub(r'\x1b\[[0-9;]*[A-Za-z]', '', line)   # the server's colors, if any
    m = re.match(r'\[([\d\-]+ (\d\d:\d\d:\d\d))\] (\w+) batch, (.*)', line)
    if m:
        g = re.search(r'gen throughput \(token/s\): ([\d.]+)', line)
        i = re.search(r'input throughput \(token/s\): ([\d.]+)', line)
        a = re.search(r'accept len: ([\d.]+)', line)
        rows.append((m.group(2), m.group(3), float(g.group(1)) if g else None, float(i.group(1)) if i else None,
                     float(a.group(1)) if a else None))
assert rows, 'no batch lines in the server\'s log'
print('--- the server\'s own lines for each step of the round (medians; the least and the most in brackets) ---')
for n, (t, title) in enumerate(ticks):
    end = ticks[n + 1][0] if n + 1 < len(ticks) else '99'
    w = [r for r in rows if t <= r[0] < end]
    med = lambda k: ('%.0f [%.0f..%.0f]' % (statistics.median(v), min(v), max(v))) if (v := [r[k] for r in w if r[k] is not None]) else 'none'
    acc = ('%.2f' % statistics.median(v)) if (v := [r[4] for r in w if r[4] is not None]) else 'none'
    print('  %s  %s' % (t, title[:150]))
    print('      decode %s tok/s in %d lines, accept len %s; prefill %s tok/s in %d lines' % (
        med(2), sum(1 for r in w if r[2] is not None), acc, med(3), sum(1 for r in w if r[3] is not None)))
PY
}
serve() {  # variant, environment for the launcher...
  local v=$1; shift
  local log=$out/$name.$v.log pid ready=0 i rc t0
  if [ "$(cat /sys/class/power_supply/AC/online)" = 0 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -lt 22 ]; then
    echo "$name.$v: on battery under 22 %, not started; $(power)"; exit 3
  fi
  drain
  echo "=== $(date '+%F %T'), $name.$v: $(power); before the start $(state)"
  t0=$(date +%s)
  env "$@" "$HOME/local/bin/run-sglang" > "$log" 2>&1 &
  pid=$!
  for i in $(seq 1 1800); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "$name.$v: the launcher exited before the server was ready; its last lines:"; tail -15 "$log" | cut -c1-230; return 1
    fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$base/health")" = 200 ] && { ready=1; break; }
    sleep 1
  done
  if [ "$ready" != 1 ]; then
    echo "$name.$v: not ready after $i s; the stop by the rule"; "$HOME/local/bin/stop-engine"; wait "$pid"; tail -4 "$log" | cut -c1-230; return 1
  fi
  echo "ready after $(( $(date +%s) - t0 )) s: $(state); the engine's processes keep $(gtt sglang-serve) GiB resident on the GPU"
  echo "--- the server's lines on memory, the pool and the draft ---"
  grep -n -E 'avail mem|KV Cache is allocated|Mamba Cache|max_total_num_tokens|fired up|exl3xpu: /models|pruned head|device slots|torch XPU allocator' "$log" | grep -v 'layers\.' | head -16 | cut -c1-230
  sleep 5
  echo "5 s idle: $(state); resident $(gtt sglang-serve) GiB"
  python3 "$round" "$name-$v" --base "$base" --flush /flush_cache --streams ${STREAMS:-2 4} --only "${ONLY:-golden,streams,long}"
  echo "after the round $(state); resident $(gtt sglang-serve) GiB"
  served "$log" "$here/../measured-round/logs/$name-$v.summary.out"
  t0stop=$(date +%s)
  "$HOME/local/bin/stop-engine"; rc=$?
  wait "$pid"; lrc=$?
  left=$(docker ps -a --filter name=sglang-ornith --format '{{.Names}} {{.Status}}')
  echo "stopped: stop-engine exit $rc, the launcher's exit $lrc, $(( $(date +%s) - t0stop )) s by the clock; the container now: ${left:-gone (--rm)}"
  echo "the server's last lines:"; tail -4 "$log" | cut -c1-230
  sleep 3
  echo "after the stop $(state)"
  echo "kernel GPU fault lines since the start: $(journalctl -k --since "@$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
}
t0=$(date '+%F %T')
echo "=== $t0, $name: run-sglang (the image $(docker image inspect ornith-b390-recipe --format '{{.Id}}' 2>/dev/null | cut -c8-19)), port $port, variants $*; $(power)"
for v in "$@"; do
  case "$v" in
    mtp)    serve "$v" DRAFT=1 ;;
    plain)  serve "$v" DRAFT=0 ;;
    recipe) serve "$v" DRAFT=1 MAX_TOKENS=1048576 ;;
    *) echo "unknown variant $v (mtp | plain | recipe)"; exit 2 ;;
  esac
done
echo "END $(date '+%F %T'), $(power)"
