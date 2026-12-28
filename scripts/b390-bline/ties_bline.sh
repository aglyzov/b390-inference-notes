#!/usr/bin/env bash
# Where B-Line's two paths on a model part: the top alternatives and their log-probabilities at every generated position
# of its plain run and of its drafted one (its /v1/completions with logprobs 5 on the comparison's prompt ids).
# Made for Muse-Glimmer-1.5-30B, whose drafted run departs from the plain one (compare/<FOLDER>/ties/ holds the answers);
# PROFILE=inkling does the same for Inkling-2-Mini, with its own head (the profile's bmtp) as a third run.
# The servers are started here through the profile's launcher and stopped with one SIGTERM; start the whole script
# inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill).
# usage: [FOLDER=<compare folder>] [PROFILE=muse] ties_bline.sh
set -u
echo 1000 > /proc/self/oom_score_adj 2>/dev/null || true   # out of memory, the kernel kills this engine first, not the desktop (2026-12-28 12:07: memory.md)
s=$HOME/local/inference/scripts/b390-bline
folder=${FOLDER:-muse-1228-0244}
here=$(dirname "$(readlink -f "$0")")
source "$here/profiles/${PROFILE:-muse}.sh"
plain_env=${plain_env:-MTP_DEPTH=0}   # the launcher's plain start, as compare_port.sh's
variants="plain $block"; [ -n "${bmtp:-}" ] && variants="plain mtp $block"
B=http://127.0.0.1:${PORT:-8092}
out=$s/compare/$folder/ties; mkdir -p "$out"
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k ":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
drain() {
  local pass
  for pass in 1 2 3; do
    awk '/^GPUReclaim:/ { exit !($2 < 1048576) }' /proc/meminfo && return
    "$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
  done
}
t0=$(date '+%F %T')
echo "=== ties start $t0, $folder; $(power); before it $(state) ==="
for v in $variants; do
  drain
  log=$out/server.$v.log
  case $v in
    plain) envs=($plain_env) ;;
    mtp)   envs=(MTP_DEPTH="$bmtp" DRAFTER=) ;;
    *)     envs=(MTP_DEPTH=0 DRAFTER="$block_model") ;;
  esac
  env "${envs[@]}" "$bline_launcher" > "$log" 2>&1 &
  pid=$!
  for i in $(seq 1 1200); do
    kill -0 "$pid" 2>/dev/null || { echo "$v: the server exited before it was ready:"; tail -8 "$log" | cut -c1-230; exit 1; }
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$B/health")" = 200 ] && break
    sleep 1
  done
  model=$(curl -s -m 10 "$B/v1/models" | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"][0]["id"])')
  echo "--- $v: ready after $((i + 1)) s at $(date '+%T'); drafter: $(grep -m1 -o -E 'DFlash-2 drafter [^:]+: block [0-9]+|DFlare drafter loaded \([^,]+, depth=[0-9]+|no drafter' "$log" | sed 's#/home/smart/local/models/##')"
  for p in prose code cjk; do
    python3 - "$pdir/$p.ids" "$model" "$out/$v.$p.json" "$B" <<'PY'
import json, sys, urllib.request
ids, model, out, base = [int(x) for x in open(sys.argv[1]).read().split()], sys.argv[2], sys.argv[3], sys.argv[4]
body = {'model': model, 'prompt': ids, 'max_tokens': 128, 'temperature': 0, 'logprobs': 5, 'return_tokens_as_token_ids': True}
req = urllib.request.Request(base + '/v1/completions', data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
json.dump(json.load(urllib.request.urlopen(req, timeout=900)), open(out, 'w'))
PY
    sleep 3
  done
  kill -TERM "$pid"; wait "$pid"
  echo "    stopped with exit $? at $(date '+%T'); $(state)"
done
python3 - "$out" $variants <<'PY'
import json, os, sys
out = sys.argv[1]
others = [v for v in sys.argv[2:] if v != 'plain']   # the drafted runs' names, from the shell
def toks(a):
    lp = a['choices'][0]['logprobs']
    return [int(t.split(':')[1]) for t in lp['tokens']], lp
print('the shape of one top_logprobs entry:', json.dumps((lambda lp: lp['top_logprobs'][1])(toks(json.load(open(os.path.join(out, 'plain.prose.json'))))[1]))[:400])
for p in ('prose', 'code', 'cjk'):
    x = toks(json.load(open(os.path.join(out, 'plain.%s.json' % p))))[0]
    for v in others:
        y = toks(json.load(open(os.path.join(out, '%s.%s.json' % (v, p)))))[0]
        k = 0
        while k < min(len(x), len(y)) and x[k] == y[k]:
            k += 1
        print('%-6s the plain run and the %s one are alike through id %d of 128; they part at id %d' % (p, v, k, k + 1))
PY
echo "kernel GPU fault lines since the start: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "=== ties end $(date '+%F %T'), $(power) ==="
