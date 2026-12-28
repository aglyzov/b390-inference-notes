#!/usr/bin/env bash
# b70-serve on the Qwen3.8-27B export, on 127.0.0.1, for a test: start | stop | mem
#   start: drains the GPU's reclaimable pool, holds the idle inhibitor in a process of its own, starts the server
#          directly (its pid is known from the first moment) and waits for /health.
#   stop:  SIGTERM the server and wait for it to exit - only ever called once it is idle.
set -uo pipefail
SRV=$HOME/local/src/intel-arc-inference-server/build/src/cli/b70-serve
M=$HOME/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ
PORT=${PORT:-8091}; LOG=${LOG:-/tmp/opencode/b390_serve.log}; PIDS=/tmp/opencode/b390_serve.pids
case "${1:-}" in
  start)
    if [ -f "$PIDS" ] && kill -0 "$(cut -d' ' -f1 "$PIDS")" 2>/dev/null; then echo "a server is already running: $(cat "$PIDS")"; exit 3; fi
    ~/local/bin/gpu-reclaim-pressure 2>&1 | tail -1 | cut -c1-100
    systemd-inhibit --what=idle --mode=block --who=opencode-b390-port --why="b70-serve test on the B390 (keep going)" -- sleep 7200 > /dev/null 2>&1 & inh=$!
    HF_HOME="$HOME/local/models/hf-cache" "$SRV" "$M" --host 127.0.0.1 --port "$PORT" "${@:2}" > "$LOG" 2>&1 < /dev/null & srv=$!
    echo "$srv $inh" > "$PIDS"
    for i in $(seq 1 150); do
      c=$(curl -s -o /dev/null -w '%{http_code}' -m 2 "http://127.0.0.1:$PORT/health" 2>/dev/null)
      [ "$c" = 200 ] && break
      kill -0 "$srv" 2>/dev/null || { echo "server pid $srv exited during startup"; tail -3 "$LOG" | cut -c1-200; kill "$inh" 2>/dev/null; rm -f "$PIDS"; exit 1; }
      sleep 1
    done
    echo "health $c after $i s; server pid $srv, inhibitor pid $inh"
    [ "$c" = 200 ] ;;
  stop)
    [ -f "$PIDS" ] || { echo "no server recorded"; exit 1; }
    read -r srv inh < "$PIDS"
    if kill -0 "$srv" 2>/dev/null; then
      kill -TERM "$srv"
      for i in $(seq 1 120); do kill -0 "$srv" 2>/dev/null || break; sleep 0.5; done
      kill -0 "$srv" 2>/dev/null && echo "server $srv still running after 60 s" || echo "server $srv exited within $(( i / 2 )) s of SIGTERM"
    else echo "server $srv is not running"; fi
    kill "$inh" 2>/dev/null; wait "$inh" 2>/dev/null
    rm -f "$PIDS"; echo "inhibitor released: $(pgrep -a systemd-inhibit | grep -v pgrep | wc -l) left" ;;
  mem) grep -E 'MemAvailable|GPUActive|GPUReclaim' /proc/meminfo | awk '{printf "%s %.2f GiB  ", $1, $2/1048576}'; echo ;;
  *) echo "usage: $0 start [b70-serve flags] | stop | mem"; exit 2 ;;
esac
