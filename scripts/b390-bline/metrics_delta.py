#!/usr/bin/env python3
"""What one request added to a B-Line server's /metrics (GET /metrics of xenithium-server).

For each histogram the rise of its sum (the request's own value when its count rose by one) and for each counter the
difference. Prints one JSON object.
usage: metrics_delta.py BEFORE AFTER      (two saved answers of GET /metrics, taken around the request)
"""
import json
import re
import sys

HISTOGRAMS = ['vllm:time_to_first_token_seconds', 'vllm:request_time_per_output_token_seconds',
              'vllm:request_prefill_time_seconds', 'vllm:e2e_request_latency_seconds',
              'vllm:request_prompt_tokens', 'vllm:request_generation_tokens']
COUNTERS = ['vllm:spec_decode_num_drafts_total', 'vllm:spec_decode_num_draft_tokens_total',
            'vllm:spec_decode_num_accepted_tokens_total']
LINE = re.compile(r'^([A-Za-z_:][A-Za-z0-9_:]*)(\{[^}]*\})?\s+([-+0-9.eE]+|NaN)$')


def load(path):
    values = {}
    with open(path) as f:
        for line in f:
            m = LINE.match(line.strip())
            if m:
                values[m.group(1)] = float(m.group(3))
    return values


def delta(before, after):
    before, after = load(before), load(after)
    out = {}
    for h in HISTOGRAMS:
        key = h.split(':')[1]
        out[key] = after.get(h + '_sum', 0.0) - before.get(h + '_sum', 0.0)
        out[key + '_n'] = int(after.get(h + '_count', 0) - before.get(h + '_count', 0))
    for c in COUNTERS:
        out[c.split(':')[1]] = int(after.get(c, 0) - before.get(c, 0))
    return out


if __name__ == '__main__':
    print(json.dumps(delta(sys.argv[1], sys.argv[2])))
