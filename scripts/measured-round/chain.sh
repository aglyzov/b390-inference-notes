#!/usr/bin/env bash
# One start of an engine's launcher after another, each asked a measured round (scripts/measured-round/round.py): the
# three golden prompts on one stream, on 2 and 4 streams, and the prompt pass at 2,000, 8,000 and 32,000 tokens, each
# prompt cold (a head of its own, where the engine has no route to empty its prefix cache). The driver's pool is drained
# before each start. Readiness is GET /health = 200. The real footprint is read from the kernel after the start and
# after the round (host.sh), since a server's own figures leave the driver's allocations out. The stop is
# bin/stop-engine's: the GPU still for 2 s, then one SIGTERM.
#   chain.sh NAME DIR VARIANT...   DIR: the engine's folder under scripts/, holding variants.txt, one setting a line:
#                                     launcher NAME | port N | engine COMM | golden DIR | variant VARIANT ENV...
#                                  (the launcher is ~/local/bin/NAME; the engine, the name engine-running gives it;
#                                  a variant's ENV goes before the launcher, as VAR=value)
#                                  ONLY (the round's steps, default golden,streams,long), STREAMS (2 4)
# The launcher's log lands in DIR/logs/<name>.<variant>.log; this script's output is yours to redirect.
set -u
name=$1; dir=$(readlink -f "$2"); shift 2
here=$(dirname "$(readlink -f "$0")")
round=$here/round.py
# power, state, drain, tree, gtt: host.sh, shared with the SGLang chain
source "$here/host.sh"
out=$dir/logs; mkdir -p "$out"
declare -A envs
launcher="" port="" engine="" golden=""
while read -r key value rest; do
  case $key in
    launcher) launcher=$HOME/local/bin/$value ;;
    port) port=$value ;;
    engine) engine=$value ;;
    golden) golden=$(eval echo "$value") ;;
    variant) [[ " $* " == *" $value "* ]] && envs[$value]=$rest ;;
  esac
done < "$dir/variants.txt"
for need in "$launcher" "$port" "$engine" "$golden"; do
  [ -n "$need" ] || { echo "chain.sh: $dir/variants.txt lacks a launcher, a port, an engine or a golden folder" >&2; exit 2; }
done
base=http://127.0.0.1:$port
serve() {  # variant
  local v=$1 log=$out/$name.$v.log pid ready=0 i rc t0 t0stop
  if [ "$(cat /sys/class/power_supply/AC/online)" = 0 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -lt 22 ]; then
    echo "$name.$v: on battery under 22 %, not started; $(power)"; exit 3
  fi
  drain
  echo "=== $(date '+%F %T'), $name.$v: $(power); before the start $(state)"
  t0=$(date +%s)
  env ${envs[$v]:-} "$launcher" > "$log" 2>&1 &
  pid=$!
  for i in $(seq 1 1800); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "$name.$v: the launcher exited before the server was ready; its last lines:"; tail -15 "$log" | cut -c1-230; return 1
    fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$base/health")" = 200 ] && { ready=1; break; }
    sleep 1
  done
  if [ "$ready" != 1 ]; then
    echo "$name.$v: not ready after $i s; the stop by the rule"; "$HOME/local/bin/stop-engine" --force; wait "$pid"; tail -4 "$log" | cut -c1-230; return 1
  fi
  echo "ready after $(( $(date +%s) - t0 )) s: $(state); the engine's processes keep $(gtt "$engine") GiB resident on the GPU"
  sleep 5
  echo "5 s idle: $(state); resident $(gtt "$engine") GiB"
  python3 "$round" "$name-$v" --base "$base" --golden "$golden" --streams ${STREAMS:-2 4} --only "${ONLY:-golden,streams,long}"
  echo "after the round $(state); resident $(gtt "$engine") GiB"
  echo "--- the server's lines on memory, the plan and the drafter ---"
  grep -n -i -E 'MemAvailable|headroom|budget|GiB|expert|resident|draft|spec|context|kv|warn|error|task done|tok_s=' "$log" | grep -v -i -E 'deprecat|rusticl' | head -40 | cut -c1-230
  t0stop=$(date +%s)
  "$HOME/local/bin/stop-engine"; rc=$?
  wait "$pid"; lrc=$?
  echo "stopped: stop-engine exit $rc, the launcher's exit $lrc, $(( $(date +%s) - t0stop )) s by the clock"
  echo "the server's last lines:"; tail -5 "$log" | cut -c1-230
  sleep 3
  echo "after the stop $(state)"
  echo "kernel GPU fault lines since the start: $(journalctl -k --since "@$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset|Engine reset')"
}
t0=$(date '+%F %T')
echo "=== $t0, $name: $(basename "$launcher"), port $port, variants $*; $(power)"
for v in "$@"; do
  [ -n "${envs[$v]+x}" ] || { echo "chain.sh: no variant $v in $dir/variants.txt ($(printf '%s ' "${!envs[@]}"))"; exit 2; }
  serve "$v"
done
echo "END $(date '+%F %T'), $(power)"
