#!/usr/bin/env bash
# The port's server on Muse-Glimmer-1.5-30B with Meta's DFlash 2 drafter: its speculative settings one by one on the
# three prompts (the defaults are tuned on a B70; here a 16-row verify costs little more than an 8-row one).
# Each setting: one start, a warm-up, prose, code and cjk (128 ids, greedy), the figures from the server's own lines.
# SETTINGS: the settings to try, separated by ";" (ARGS= within one gives the server arguments); by default three.
# Start the whole script inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill). The logs land in
# logs/sweep-muse-<setting>.log. Its result of 2026-12-28: no setting ahead of the default beyond the noise.
set -u
s=$HOME/local/inference/scripts/b390-bline
pdir=$s/prompts/muse
B=http://127.0.0.1:8093
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
t0=$(date '+%F %T')
echo "=== Muse sweep start $t0; $(power); before it $(state) ==="
printf 'Warm-up: reply with the single word ready.' > $s/logs/sweep-muse.warm.txt
ask() {  # text file
  python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[2], "prompt": open(sys.argv[1]).read(), "max_tokens": 128, "temperature": 0, "return_token_ids": True}))' \
      "$1" "$model" > $s/logs/sweep-muse.request.json
  curl -s -m 900 "$B/v1/completions" -H 'content-type: application/json' -d @$s/logs/sweep-muse.request.json > $s/logs/sweep-muse.answer.json
}
# SETTINGS: the settings to try, one a line, separated by ";" (default: the three first of the sweep)
if [ -n "${SETTINGS:-}" ]; then IFS=';' read -r -a list <<< "$SETTINGS"; else list=(default 'B70_CONFIDENCE_CUT=off' 'B70_DFLASH_TREE=off'); fi
for setting in "${list[@]}"; do
  envs=(); args=()
  rest=$setting
  if [[ $setting == *ARGS=* ]]; then read -r -a args <<< "${setting#*ARGS=}"; rest=${setting%%ARGS=*}; fi
  for kv in $rest; do case $kv in default) ;; *) envs+=("$kv") ;; esac; done
  log=$s/logs/sweep-muse-$(echo "$setting" | tr ' =-' '___').log
  env "${envs[@]}" PORT=8093 SPEC=dflash PREFIX=4 MAX_VRAM_GB=36 CTX=40960 "$HOME/local/bin/run-b70-muse" "${args[@]}" > "$log" 2>&1 &
  pid=$!
  for i in $(seq 1 1200); do
    if ! kill -0 "$pid" 2>/dev/null; then echo "[$setting] the server exited before it was ready:"; tail -8 "$log" | cut -c1-230; break 2; fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$B/health")" = 200 ] && break
    sleep 1
  done
  model=$(curl -s -m 10 "$B/v1/models" | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"][0]["id"])')
  ask $s/logs/sweep-muse.warm.txt; sleep 2
  for p in prose code cjk; do ask "$pdir/$p.txt"; sleep 3; done
  ask $s/logs/sweep-muse.warm.txt; sleep 2
  python3 - "$log" "$setting" <<'PYX'
import re, sys
log, setting = open(sys.argv[1]).read().splitlines(), sys.argv[2]
req = [m for m in (re.search(r'request: prompt (\d+) ids .*?first token after ([0-9.]+) s = .*?; (\d+) ids generated in ([0-9.]+) s = ([0-9.]+) t/s', l) for l in log) if m and m.group(3) == '128']
df = [m for m in (re.search(r'dflash: (K <= \d+), (\d+) iterations, (\d+)/(\d+) drafts accepted', l) for l in log) if m]
names = ['prose', 'code', 'cjk']
out = []
for i, m in enumerate(req[:3]):
    d = df[i] if i < len(df) else None
    out.append('%s %5.1f tok/s (first %.2f s%s)' % (names[i], float(m.group(5)), float(m.group(2)),
               '; %s it., %s/%s drafts' % (d.group(2), d.group(3), d.group(4)) if d else ''))
print('[%s] %s' % (setting, ' | '.join(out)))
if df:
    print('        ' + ' | '.join('%s: %s' % (names[i] if i < 3 else '?', df[i].group(0)[:110]) for i in range(min(len(df), 3))))
PYX
  kill -TERM "$pid"; wait "$pid"
  for i in $(seq 1 360); do pgrep -x b70-serve > /dev/null || break; sleep 0.5; done
  echo "        stopped: b70-serve gone within $((i / 2)) s of the signal; $(state)"
done
"$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
echo "kernel GPU fault lines since the start: $(journalctl -k --since "$t0" --no-pager 2>/dev/null | grep -c -E 'PAGEFAULT|CAT error|GPU HANG|GPU reset')"
echo "=== Muse sweep end $(date '+%F %T'), $(power) ==="
