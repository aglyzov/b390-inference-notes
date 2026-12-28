#!/usr/bin/env bash
# B-Line against the port (intel-arc-inference-server) on one model: one period, the same token ids. Qwen4-35B-A3B by
# default, Qwen3.8-27B with PROFILE=qwen38 (profiles/), Muse-Glimmer-1.5-30B with PROFILE=muse, Inkling-2-Mini with
# PROFILE=inkling (a profile's pspecs names the specs its server can run where "off mtp dflash" does not fit it).
# Prompts: the port's golden prose, code and cjk (tests/golden/prompts/*.ids, 128 ids each, greedy) and two long ones
# of the profile's (16 ids each). A profile names another prompts folder (pdir: Muse's tokenizer, prompts/muse/).
# A model without an MTP head on either engine (bmtp empty in the profile) leaves the MTP runs out.
#   port       b70-decode --ids, one run per file: ids in, ids out, the rates on its stderr. Plain, the MTP head and
#              the DFlash 2 drafter on the short prompts; the long prompts plain; its --bench rows for both prompt
#              passes at 2,000, 8,000 and 32,000 tokens. PORT_SPECS="dflash" (space-separated) runs some of the three
#              alone; the rest comes with the plain runs.
#   bline      B-Line's server (the profile's launcher) with the same ids as the prompt, the figures from /metrics: plain
#              (and the long prompts), then the MTP head at the profile's depth; then every saved sequence is decoded to
#              text and the pairs judged.
#   portserve  the port's server (the profile's launcher, port 8093; a 4 GiB prefix cache, a 36 GiB cap and the context
#              the profile names; SPECS="off mtp dflash" (space-separated), default all) on the three prompts as text
#              with --spec off, mtp and dflash, the ids from its token_ids; plain also on the two long prompts as text
#              (B-Line's echo of the ids, so after the bline step; or the profile's own text, where its prompts folder
#              has one). DRAFT= names another --spec dflash drafter's folder
#              and LABEL= its name in the figures (serve.<LABEL>.*).
#   bline2     B-Line's server again: every saved sequence decoded to text and the pairs judged, then every sequence
#              scored under B-Line's model token by token (compare_ids.py).
#   ptexts     the port's server, plain: every saved sequence decoded to text (compare_ids.py decode, by /detokenize),
#              for a model whose B-Line engine has no prompt log-probabilities and so can neither echo nor score
#              (the profile's texts=port: Muse Glimmer 1.5).
#   blinedblaze B-Line's server with a block drafter in place of the MTP head, on the three prompts as the bline step
#              asks them: the profile's (B-Line's DBlaze-V4 on Qwen4, z-lab's DFlash 2 on Qwen3.8-27B), through the
#              launcher's DRAFTER=; DBLAZE= (BLOCK_MODEL=) names another folder.
#   report     the tables (compare_ids.py).
# Everything lands in compare/<name>/: gen/ (ids), fig/ (figures, requests, answers, metrics), log/, text/.
# A folder remembers its profile (profile.json, from profiles/*.sh: the models, the launchers, the long prompts, the
# drafter names): PROFILE=qwen38 names it at the folder's first step, and the report reads it; given again it overrides.
# Start each step inside a unit of its own (systemd-run --user --scope -p OOMPolicy=kill), on mains; the pool is
# drained before every start. usage: [PROFILE=qwen38] compare_port.sh NAME STEP
set -u
echo 1000 > /proc/self/oom_score_adj 2>/dev/null || true   # out of memory, the kernel kills this engine first, not the desktop (2026-12-28 12:07: memory.md)
name=$1; step=$2
here=$(dirname "$(readlink -f "$0")"); cmp=$here/compare/$name
mkdir -p "$cmp/gen" "$cmp/fig" "$cmp/log" "$cmp/text"
recorded=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["profile"])' "$cmp/profile.json" 2>/dev/null || true)
profile=${PROFILE:-${recorded:-qwen4}}
source "$here/profiles/$profile.sh"
pdir=${pdir:-$g}                       # the prompts' folder: <name>.ids, and the short ones' text <name>.txt
texts=${texts:-bline}                   # whose server turns the ids into text: B-Line's echo, or the port's (step ptexts)
plain_env=${plain_env:-MTP_DEPTH=0}    # the launcher's plain start; B-Line's Muse launcher is switched by DRAFTER=0
extra=(); [ -n "${port_mtp_label:-}" ] && extra+=("port_mtp=$port_mtp_label")   # a label for b70-decode's run with the model's head
python3 - "$cmp/profile.json" "$profile" "$long" "$block" "$pdir" "$texts" "bline_mtp=$mtp_label" "bline_block=B-Line $block_label" \
    "port_block=port $block_label" "port_dflash=$port_draft_label" ${extra[@]+"${extra[@]}"} <<'PY'
import json, sys
path, profile, long, block, prompts, texts = sys.argv[1:7]
json.dump({'profile': profile, 'long': long.split(), 'block': block, 'prompts': prompts, 'texts': texts,
           'labels': dict(kv.split('=', 1) for kv in sys.argv[7:])}, open(path, 'w'))
PY
g=$HOME/local/src/intel-arc-inference-server/tests/golden/prompts
cli=$HOME/local/src/intel-arc-inference-server/build/src/cli
export HF_HOME=$HOME/local/models/hf-cache
base=http://127.0.0.1:${PORT:-8092}          # B-Line's server
pbase=http://127.0.0.1:${PPORT:-8093}        # the port's server
py=$here/compare_ids.py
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
if [ "$(cat /sys/class/power_supply/AC/online)" = 0 ] && [ "$(cat /sys/class/power_supply/BAT0/capacity)" -lt 22 ]; then
  echo "$name $step: on battery under 22 %, not started; $(power)"; exit 3
fi
# wait_for URL LOG PID: ready is GET /health = 200
wait_for() {
  local i ready=0
  for i in $(seq 1 1200); do
    if ! kill -0 "$3" 2>/dev/null; then echo "the server exited before it was ready; its last lines:"; tail -8 "$2" | cut -c1-230; return 1; fi
    [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$1/health")" = 200 ] && { ready=1; break; }
    sleep 1
  done
  if [ "$ready" != 1 ]; then echo "not ready after $i s; one SIGTERM"; kill -TERM "$3"; wait "$3"; tail -4 "$2" | cut -c1-230; return 1; fi
  echo "ready after $((i + 1)) s; then $(state)"
}
served() { curl -s -m 10 "$1/v1/models" | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"][0]["id"])'; }

run_port() {  # name, arguments...: one b70-decode run
  local n=$1; shift; local s e rc out=$cmp/gen/port.$n.ids
  case $n in bench.*) out=$cmp/log/port.$n.out ;; esac
  drain; s=$(date +%s.%N)
  "$cli/b70-decode" "$snap" --max-len "$maxlen" --max-vram-gb "$cap" "$@" > "$out" 2> "$cmp/log/port.$n.log"
  rc=$?; e=$(date +%s.%N)
  echo "port $n: exit $rc in $(awk -v a="$s" -v b="$e" 'BEGIN { printf "%.0f", b - a }') s; $(grep -E '^generate:|^tg:' "$cmp/log/port.$n.log" | cut -c1-100); $(state)"
  [ "$rc" = 0 ] || tail -4 "$cmp/log/port.$n.log" | cut -c1-230
  python3 "$py" fig-port "$cmp" "$n" "$s" "$e" | cut -c1-220
}

ask() {  # variant, prompt, max tokens: the ids as the prompt; B-Line's ids and figures kept
  local v=$1 p=$2 n=$3 stem=$cmp/fig/bline.$1.$2 s e
  python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[4], "prompt": [int(x) for x in open(sys.argv[1]).read().split()], "max_tokens": int(sys.argv[2]), "temperature": 0, "logprobs": 1, "return_tokens_as_token_ids": True}))' \
      "$pdir/$p.ids" "$n" x "$model" > "$stem.request.json"
  curl -s -m 60 "$base/metrics" > "$stem.before.metrics"
  s=$(date +%s.%N)
  curl -s -m 900 "$base/v1/completions" -H 'content-type: application/json' -d @"$stem.request.json" > "$stem.answer.json"
  e=$(date +%s.%N)
  curl -s -m 60 "$base/metrics" > "$stem.after.metrics"
  python3 "$py" fig-bline "$cmp" "$v" "$p" "$s" "$e"
}

port_step() {
  local spec p a specs=${PORT_SPECS:-off ${bmtp:+mtp }dflash}
  echo "=== $(date '+%F %T'), the port by b70-decode on $snap: $(power); before it $(state)"
  for spec in $specs; do
    # off said outright: Inkling's b70-decode drafts with its own head unless told not to
    a=(); case $spec in off) a=(--spec off) ;; mtp) a=(--spec mtp) ;; dflash) a=(--spec dflash --draft-model "$draft") ;; esac
    for p in prose code cjk; do run_port "$spec.$p" --ids "$pdir/$p.ids" --n 128 --prefill "${a[@]}"; done
  done
  # the plain engine's other figures (once without the cap, the long prompts, both prompt passes) only with its runs
  case " $specs " in *" off "*) ;; *) echo "END $(date '+%F %T'), $(power)"; return ;; esac
  # once without the cap: what the room the plan then has buys, and what it leaves the host
  "$cli/b70-decode" "$snap" --max-len "$maxlen" --ids "$pdir/prose.ids" --n 128 --prefill --spec off > "$cmp/gen/port.uncapped.prose.ids" 2> "$cmp/log/port.uncapped.prose.log"; echo "port uncapped.prose: exit $?; $(grep -E '^generate:|^plan at' "$cmp/log/port.uncapped.prose.log" | cut -c1-200 | tr '\n' ' '); $(state)"
  for p in $long; do run_port "off.$p" --ids "$pdir/$p.ids" --n 16 --prefill --spec off; done
  run_port bench.bf16 --bench --prefill-length 2000,8000,32000 --tg 128 --spec off   # --spec off: Inkling's --bench drafts by default
  run_port bench.int8 --bench --prefill-length 2000,8000,32000 --tg 128 --prefill-backend l0-int8 --spec off
  echo "--- the bench rows ---"; cut -c1-200 "$cmp/log/port.bench.bf16.out" 2>/dev/null | grep -E 'l0 pp|\| l0 \| [0-9]' | head -4
  cut -c1-200 "$cmp/log/port.bench.int8.out" 2>/dev/null | grep -E 'l0-int8 pp|\| l0-int8 \| [0-9]' | head -4
  echo "END $(date '+%F %T'), $(power)"
}

bline_step() {
  local p pid model
  echo "=== $(date '+%F %T'), B-Line: $(power); before the start $(state)"
  drain
  env "$plain_env" "$bline_launcher" > "$cmp/log/bline.plain.log" 2>&1 &
  pid=$!
  wait_for "$base" "$cmp/log/bline.plain.log" "$pid" || exit 1
  model=$(served "$base")
  ask plain prose 8; sleep 3
  for p in prose code cjk; do ask plain "$p" 128; sleep 3; done
  for p in $long; do ask plain "$p" 16; sleep 2; done
  echo "after the plain requests $(state)"
  # the port's server reads the long prompts as B-Line's text for the ids: decoded here, whatever follows
  [ "$texts" != bline ] || python3 "$py" decode "$cmp" "$base"
  kill -TERM "$pid"; wait "$pid"; echo "stopped with exit $?"
  [ -n "$bmtp" ] || { echo "END $(date '+%F %T'), $(power)"; return; }
  drain
  echo "=== $(date '+%F %T'), B-Line, MTP depth $bmtp: $(power); before the start $(state)"
  env MTP_DEPTH="$bmtp" DRAFTER= "$bline_launcher" > "$cmp/log/bline.mtp.log" 2>&1 &
  pid=$!
  wait_for "$base" "$cmp/log/bline.mtp.log" "$pid" || exit 1
  model=$(served "$base")
  ask mtp prose 8; sleep 3
  for p in prose code cjk; do ask mtp "$p" 128; sleep 3; done
  echo "after the MTP requests $(state)"
  kill -TERM "$pid"; wait "$pid"; echo "stopped with exit $?"
  echo "END $(date '+%F %T'), $(power)"
}

portserve_step() {
  local spec p pid model log stem label
  for spec in ${SPECS:-${pspecs:-off ${bmtp:+mtp }dflash}}; do
    local extra=(); [ "$spec" = dflash ] && extra=(--draft-model "$draft")
    label=$spec; [ "$spec" = dflash ] && label=${LABEL:-dflash}   # a run with another drafter keeps its own figures
    log=$cmp/log/serve.$label.log
    drain
    echo "=== $(date '+%F %T'), the port's server, --spec $spec${LABEL:+ ($LABEL)}: $(power); before the start $(state)"
    env PORT="${PPORT:-8093}" "SPEC=$spec" "PREFIX=$pprefix" "MAX_VRAM_GB=$pcap" ${pctx:+"CTX=$pctx"} "$port_launcher" "${extra[@]}" > "$log" 2>&1 &
    pid=$!
    if ! wait_for "$pbase" "$log" "$pid"; then tail -3 "$log" | cut -c1-230; continue; fi
    model=$(served "$pbase"); echo "served as: $model"
    grep -n -E 'b70-serve: .* on http|spec|drafter' "$log" | head -4 | cut -c1-240
    curl -s -m 300 "$pbase/v1/completions" -H 'content-type: application/json' \
      -d '{"prompt": "Warm-up: reply with the single word ready.", "max_tokens": 8, "temperature": 0}' > /dev/null
    sleep 2
    for p in prose code cjk; do
      stem=$cmp/fig/serve.$label.$p
      python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[3], "prompt": open(sys.argv[1]).read(), "max_tokens": int(sys.argv[2]), "temperature": 0, "return_token_ids": True}))' \
          "$pdir/$p.txt" 128 "$model" > "$stem.request.json"
      curl -s -m 900 "$pbase/v1/completions" -H 'content-type: application/json' -d @"$stem.request.json" > "$stem.answer.json"
      python3 "$py" fig-serve "$cmp" "$label" "$p" | cut -c1-260
      sleep 3
    done
    if [ "$spec" = off ]; then
      for p in $long; do
        stem=$cmp/fig/serve.$spec.$p
        src=$cmp/text/prompt.$p.txt; [ -r "$pdir/$p.txt" ] && src=$pdir/$p.txt   # the profile's own text where it has one
        python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[3], "prompt": open(sys.argv[1]).read(), "max_tokens": int(sys.argv[2]), "temperature": 0, "return_token_ids": True}))' \
            "$src" 16 "$model" > "$stem.request.json"
        curl -s -m 900 "$pbase/v1/completions" -H 'content-type: application/json' -d @"$stem.request.json" > "$stem.answer.json"
        python3 "$py" fig-serve "$cmp" "$spec" "$p" | cut -c1-260
        sleep 2
      done
    else
      # the port prints a request's speculative line when the next one begins: one more small request closes the last
      curl -s -m 300 "$pbase/v1/completions" -H 'content-type: application/json' \
        -d '{"prompt": "Warm-up: reply with the single word ready.", "max_tokens": 8, "temperature": 0}' > /dev/null
    fi
    echo "after the requests $(state)"
    kill -TERM "$pid"; wait "$pid"
    # the signal reaches b70-serve through systemd-inhibit, which ends first: wait for the engine itself
    local i; for i in $(seq 1 360); do pgrep -x b70-serve > /dev/null || break; sleep 0.5; done
    echo "stopped: b70-serve gone within $((i / 2)) s of the signal; $(state)"
    python3 "$py" lines "$cmp" "$label" "$log"
  done
  echo "END $(date '+%F %T'), $(power)"
}

blinedblaze_step() {
  # the drafter through the launcher's DRAFTER= (run-bline adds the flags its drafter needs), the stem from the profile
  local p pid model log=$cmp/log/bline.$block.log
  drain
  echo "=== $(date '+%F %T'), B-Line, the $block_label drafter ($block_model) in place of the MTP head: $(power); before the start $(state)"
  env MTP_DEPTH=0 DRAFTER="$block_model" "$bline_launcher" > "$log" 2>&1 &
  pid=$!
  wait_for "$base" "$log" "$pid" || exit 1
  model=$(served "$base")
  grep -n -i -E 'drafter|dflash|blk' "$log" | head -6 | cut -c1-240
  ask "$block" prose 8; sleep 3
  for p in prose code cjk; do ask "$block" "$p" 128; sleep 3; done
  echo "after the $block_label requests $(state)"
  kill -TERM "$pid"; wait "$pid"; echo "stopped with exit $?"
  echo "END $(date '+%F %T'), $(power)"
}

bline2_step() {
  local pid model log=$cmp/log/bline.decode.log
  if [ "$texts" != bline ]; then echo "bline2: the profile's texts come from the port's server (step ptexts): nothing to do"; return; fi
  drain
  echo "=== $(date '+%F %T'), B-Line for the decoding and the scoring: $(power); before the start $(state)"
  env "$plain_env" "$bline_launcher" > "$log" 2>&1 &
  pid=$!
  wait_for "$base" "$log" "$pid" || exit 1
  python3 "$py" decode "$cmp" "$base"
  python3 "$py" xscore "$cmp" "$base"
  echo "after it $(state)"
  kill -TERM "$pid"; wait "$pid"; echo "stopped with exit $?"
  echo "END $(date '+%F %T'), $(power)"
}

ptexts_step() {
  # the port's server turns every saved sequence into text (the profile's texts=port: an engine without the prompt's
  # log-probabilities cannot echo, B-Line's on Muse Glimmer 1.5); neither engine scores a sequence on that model
  local pid log=$cmp/log/serve.texts.log i
  drain
  echo "=== $(date '+%F %T'), the port's server for the texts: $(power); before the start $(state)"
  env PORT="${PPORT:-8093}" SPEC=off "PREFIX=$pprefix" "MAX_VRAM_GB=$pcap" ${pctx:+"CTX=$pctx"} "$port_launcher" > "$log" 2>&1 &
  pid=$!
  wait_for "$pbase" "$log" "$pid" || exit 1
  python3 "$py" decode "$cmp" "$pbase"
  echo "after it $(state)"
  kill -TERM "$pid"; wait "$pid"
  for i in $(seq 1 360); do pgrep -x b70-serve > /dev/null || break; sleep 0.5; done
  echo "stopped: b70-serve gone within $((i / 2)) s of the signal; $(state)"
  echo "END $(date '+%F %T'), $(power)"
}

case $step in
  port) port_step ;;
  bline) bline_step ;;
  portserve) portserve_step ;;
  bline2) bline2_step ;;
  blinedblaze) blinedblaze_step ;;
  ptexts) ptexts_step ;;
  report) python3 "$py" report "$cmp" ;;
  *) echo "unknown step $step (port | bline | portserve | bline2 | blinedblaze | ptexts | report)"; exit 2 ;;
esac
