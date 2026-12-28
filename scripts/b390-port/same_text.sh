#!/usr/bin/env bash
# The same two prompts through the server on $1 (port): the prose prompt (43 ids) and 665 ids of natural technical
# text, 128 tokens each, greedy. Prints usage and whether the two answers repeat; the servers' own logs hold the times.
port=$1; model=$(curl -s -m 5 "http://127.0.0.1:$port/v1/models" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["data"][0]["id"])')
echo "served as: $model"
ask() {  # name, file
  python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[1], "prompt": open(sys.argv[2]).read(), "max_tokens": 128, "temperature": 0}))' "$model" "$2" > "/tmp/opencode/req_$1.json"
  curl -s -m 400 "http://127.0.0.1:$port/v1/completions" -H 'content-type: application/json' -d @"/tmp/opencode/req_$1.json" > "/tmp/opencode/ans_${port}_$1.json"
  python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
print("%-8s usage %s | begins: %r" % (sys.argv[2], d.get("usage"), (d["choices"][0]["text"] if "choices" in d else d)[:70]))' "/tmp/opencode/ans_${port}_$1.json" "$1"
  sleep 3
}
ask prose /home/smart/local/src/intel-arc-inference-server/tests/golden/prompts/prose.txt
ask text665 /tmp/opencode/prompt_b.txt
