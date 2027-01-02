#!/usr/bin/env python3
"""A measured round on an OpenAI-compatible server, through its /v1/completions: this repository's three golden
prompts (intel-arc-inference-server's tests/golden/prompts by default: prose, code, cjk; --golden takes another folder,
as scripts/b390-bline/prompts/inkling, the same three with the model's beginning-of-text mark), the raw text, greedy, 128 tokens each,
one stream after one warm-up; then the same three prompts on several streams at once; then the prompt pass on a long
text at 2,000, 8,000 and 32,000 tokens. Every figure is the client's, from the arrival times of a streamed reply: the
first token's delay; the decode rate from the first token to the last, so the prompt pass is not in it; the prompt's
tokens a second, from the server's own count over the first token's delay. The token counts are the server's (usage
in the stream) where it reports them, else the pieces counted.
Nothing here starts or stops a server: a launcher does (bin/run-*), and the round runs while it serves.
   round.py NAME [--base http://127.0.0.1:8000] [--model ID] [--streams 4] [--lengths 2000,8000,32000]
                 [--golden DIR] [--long FILE] [--flush /flush_cache] [--only golden,streams,long]
   round.py --selftest      the figures checked against a server of this script's own, with known timings
The answers and the figures of each request land in logs/NAME/*.json; the table and its figures in
logs/NAME.summary.out and logs/NAME.summary.json, with the machine's state at both ends.
"""
import argparse
import http.client
import http.server
import json
import random
import sys
import threading
import time
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
GOLDEN = Path.home() / 'local/src/intel-arc-inference-server/tests/golden/prompts'
LONG = HERE.parent / 'b390-bline/prompts/muse/long32k.txt'   # 107,988 characters, about 32K tokens of English
CHUNK = 3.4   # characters a token, to cut a text to a length before the server has counted it


def text_of(piece):
    return piece['choices'][0].get('text', '') if piece.get('choices') else ''


class Server:
    def __init__(self, base):
        self.u = urlsplit(base)
        self.host, self.port = self.u.hostname, self.u.port or 80

    def post(self, path, body, on_piece=None, timeout=900):
        """One POST. Returns (pieces, first, t0, t1): the reply's JSON pieces (one, for a plain reply), the arrival
        time of the first piece with text, and the times the request went out and the reply ended. A streamed reply
        calls on_piece(text, arrival) a piece at a time."""
        c = http.client.HTTPConnection(self.host, self.port, timeout=timeout)
        t0 = time.perf_counter()
        c.request('POST', path, body=json.dumps(body).encode(), headers={'content-type': 'application/json'})
        r = c.getresponse()
        if r.status != 200:
            raise RuntimeError(f'{path}: HTTP {r.status} {r.read()[:300]!r}')
        pieces, first = [], None
        if on_piece is None or 'event-stream' not in (r.getheader('content-type') or ''):
            pieces = [json.loads(r.read())]
            if on_piece and text_of(pieces[0]):
                first = time.perf_counter()
                on_piece(text_of(pieces[0]), first)
        else:
            for line in r:
                line = line.decode('utf-8', 'replace').strip()
                if not line.startswith('data:'):
                    continue
                data = line[5:].strip()
                if data == '[DONE]':
                    break
                t = time.perf_counter()
                piece = json.loads(data)
                if piece.get('error'):   # a server that answers with an error piece says so
                    raise RuntimeError(f'{path}: {json.dumps(piece["error"])[:300]}')
                pieces.append(piece)
                text = text_of(piece)
                if text:
                    first = first or t
                    on_piece(text, t)
        t1 = time.perf_counter()
        c.close()
        return pieces, first, t0, t1

    def complete(self, model, prompt, max_tokens, tag):
        """One streamed completion, greedy; its figures and its text."""
        got = []
        body = {'model': model, 'prompt': prompt, 'max_tokens': max_tokens, 'temperature': 0, 'stream': True,
                'stream_options': {'include_usage': True}}
        pieces, first, t0, t1 = self.post('/v1/completions', body, lambda text, t: got.append((t, text)))
        usage = next((p['usage'] for p in reversed(pieces) if p.get('usage')), {})
        n = usage.get('completion_tokens') or len(got)
        times = [t - t0 for t, _ in got]
        first, last = (times[0], times[-1]) if times else (None, None)
        # The rate is in tokens over the pieces' time: with a draft, one step yields two tokens in one piece.
        decode = (n - 1) / (last - first) if first is not None and n > 1 and last > first else None
        return {'tag': tag, 'prompt_chars': len(prompt), 'prompt_tokens': usage.get('prompt_tokens'),
                'completion_tokens': n, 'pieces': len(got), 'counts': 'usage' if usage else 'pieces',
                'tokens_per_piece': n / len(got) if got else 0,
                'first_s': first, 'e2e_s': t1 - t0, 'decode_tok_s': decode, 'times': times,
                'text': ''.join(text for _, text in got)}

    def flush(self, path):
        c = http.client.HTTPConnection(self.host, self.port, timeout=60)
        c.request('POST', path)
        r = c.getresponse()
        r.read()
        c.close()
        return r.status


def state():
    mem = {}
    for line in open('/proc/meminfo'):   # "MemAvailable:   52287336 kB": the name, a colon, a number, a unit
        name, _, rest = line.partition(':')
        if name in ('MemAvailable', 'GPUActive', 'GPUReclaim'):
            mem[name] = int(rest.split()[0]) / 1048576
    ac = Path('/sys/class/power_supply/AC/online')
    bat = Path('/sys/class/power_supply/BAT0/capacity')
    power = f"{'on mains' if ac.read_text().strip() == '1' else 'on battery'}" + (f", battery {bat.read_text().strip()} %" if bat.exists() else '')
    return f"{power}; GPUActive {mem.get('GPUActive', 0):.2f} GiB, pool {mem.get('GPUReclaim', 0):.2f} GiB, MemAvailable {mem['MemAvailable']:.2f} GiB"


def rows_of(results, title):
    out = [f'--- {title}']
    for r in results:
        out.append('  %-8s prompt %6s tok | gen %3d tok%s (%s) | first token %7.3f s | decode %s | e2e %.2f s | begins: %r' % (
            r['tag'], r['prompt_tokens'] if r['prompt_tokens'] is not None else '?', r['completion_tokens'],
            (' in %d pieces' % r['pieces']) if r['pieces'] != r['completion_tokens'] else '', r.get('error') or r['counts'],
            r['first_s'] if r['first_s'] is not None else -1,
            '%.1f tok/s' % r['decode_tok_s'] if r['decode_tok_s'] else ('no token: ended at once' if not r['pieces'] else 'none'),
            r['e2e_s'], r['text'][:60]))
    return out


def aggregate(results):
    """Two rates for streams at once (arc-ecosystem.md, "What this repository can take from it", item 2): every
    stream's tokens over the window from the first token of any to the last of any, and over the shorter window in
    which every stream is decoding (its tokens apportioned by the pieces that fall in it). A stream that got no
    token (the model ended at once) is left out of both and counted."""
    live = [r for r in results if r['times']]
    if live and max(r['times'][-1] for r in live) == min(r['first_s'] for r in live):
        live = []   # every piece of every stream arrived at once: a server that streams in one lump, nothing to time
    if not live:   # no stream got a token, or none was timed: nothing to rate
        return {'streams': len(results), 'empty_streams': len(results), 'tokens': 0, 'window_s': None, 'aggregate_tok_s': None,
                'all_decoding_s': None, 'tokens_while_all_decode': 0, 'tok_s_while_all_decode': None}
    firsts, lasts = [r['first_s'] for r in live], [r['times'][-1] for r in live]
    base = min(firsts)
    tokens = sum(r['completion_tokens'] for r in live)
    whole = tokens / (max(lasts) - base)
    lo, hi = max(firsts), min(lasts)
    inside = sum(sum(1 for t in r['times'] if lo <= t <= hi) * r['tokens_per_piece'] for r in live)
    return {'streams': len(results), 'empty_streams': results and len(results) - len(live), 'tokens': tokens,
            'window_s': max(lasts) - base, 'aggregate_tok_s': whole,
            'all_decoding_s': hi - lo, 'tokens_while_all_decode': inside,
            'tok_s_while_all_decode': inside / (hi - lo) if hi > lo else None}


def run(name, args):
    srv = Server(args.base)
    out = HERE / 'logs' / name
    out.mkdir(parents=True, exist_ok=True)
    model = args.model
    if not model:
        c = http.client.HTTPConnection(srv.host, srv.port, timeout=30)
        c.request('GET', '/v1/models')
        model = json.loads(c.getresponse().read())['data'][0]['id']
        c.close()
    steps, lines = {}, [f"=== {time.strftime('%F %T')}, {name}: {args.base}, served as {model}; {state()}"]
    golden = {p: (Path(args.golden) / f'{p}.txt').read_text() for p in ('prose', 'code', 'cjk')}
    srv.complete(model, 'Warm-up: reply with the single word ready.', 8, 'warmup')
    if 'golden' in args.only:
        res, since = [], time.strftime('%T')   # the step's start: to find the server's own lines for it
        for p, text in golden.items():
            res.append(srv.complete(model, text, args.max_tokens, p))
            time.sleep(1)
        steps['golden'] = [{k: v for k, v in r.items() if k != 'times'} for r in res]
        lines.append(since + f' --- the golden prompts, one stream (greedy, {args.max_tokens} tokens)')
        lines += rows_of(res, 'the figures')
    if 'streams' in args.only:
        steps['streams'] = []
        for n in args.streams:
            if args.flush:
                srv.flush(args.flush)
            res, bar, since = [None] * n, threading.Barrier(n), time.strftime('%T')   # since: the step's start

            def one(i):
                bar.wait()
                try:
                    res[i] = srv.complete(model, list(golden.values())[i % 3], args.stream_tokens, f'stream{i}')
                except Exception as e:   # the server refused this stream: carried as empty, with what it said
                    res[i] = {'tag': f'stream{i}', 'prompt_tokens': None, 'completion_tokens': 0, 'pieces': 0, 'counts': 'none',
                              'tokens_per_piece': 0, 'first_s': None, 'e2e_s': 0.0, 'decode_tok_s': None, 'times': [], 'text': '',
                              'error': str(e)[:300]}

            ts = [threading.Thread(target=one, args=(i,)) for i in range(n)]
            [t.start() for t in ts]
            [t.join() for t in ts]
            a = aggregate(res)
            a['per_stream'] = [{k: v for k, v in r.items() if k != 'times'} for r in res]
            steps['streams'].append(a)
            together = (f'{a["tok_s_while_all_decode"]:.1f} tok/s while all decode ({a["tokens_while_all_decode"]:.0f} tokens in {a["all_decoding_s"]:.2f} s)'
                        if a['tok_s_while_all_decode'] is not None else 'never decoding together: served one after the other')
            head = (f'{a["aggregate_tok_s"]:.1f} tok/s aggregate over {a["window_s"]:.2f} s; {together}' if a['aggregate_tok_s'] is not None
                    else 'no stream got a token')
            lines.append(since + f' --- {n} streams at once, {args.stream_tokens} tokens each: {head}')
            lines += rows_of(res, 'the figures')
    if 'long' in args.only:
        text, res, at, how = Path(args.long).read_text(), [], 0, 'disjoint slices of the text'
        since = time.strftime('%T')
        for length in args.lengths:
            cut = int(length * CHUNK)
            if at + cut > len(text):   # the text too short for another disjoint slice: its beginning again
                at, how = 0, 'the same text again'
            head = ''
            if not args.flush and how.startswith('the same text'):
                # no route to empty a prefix cache: a head no other prompt shares leaves it nothing to serve
                head = f"Document {length} of {name}, {time.strftime('%F %T')}, {random.getrandbits(64):016x}.\n"
                how = 'the same text again, a head of its own before each prompt'
            if args.flush:
                steps.setdefault('flush_status', []).append(srv.flush(args.flush))
            r = srv.complete(model, head + text[at:at + cut], 8, f'{length}')
            at += cut
            r['prompt_tok_s'] = r['prompt_tokens'] / r['first_s'] if r['prompt_tokens'] and r['first_s'] else None
            res.append({k: v for k, v in r.items() if k != 'times'})
        steps['long'] = res
        if args.flush:
            how += ', the cache flushed before each'
        lines.append(since + f" --- the prompt pass, one stream (the first token's delay; the server's count of the prompt; {how})")
        for r in res:
            lines.append('  %-8s prompt %6s tok | first token %7.3f s | prompt pass %s' % (
                r['tag'], r['prompt_tokens'], r['first_s'], '%.0f tok/s' % r['prompt_tok_s'] if r['prompt_tok_s'] else 'none'))
    lines.append(f"=== {time.strftime('%F %T')}; {state()}")
    summary = {'name': name, 'base': args.base, 'model': model, 'steps': steps}
    (out.parent / f'{name}.summary.json').write_text(json.dumps(summary, indent=1, ensure_ascii=False))
    for step in ('golden', 'streams', 'long'):
        for i, r in enumerate(steps.get(step, [])):
            (out / f'{step}-{i}.json').write_text(json.dumps(r, indent=1, ensure_ascii=False))
    report = '\n'.join(lines) + '\n'
    (out.parent / f'{name}.summary.out').write_text(report)
    print(report, end='')


class Fake(http.server.BaseHTTPRequestHandler):
    """A streamed reply of known timing: the first piece after 0.1 s, the others 0.02 s apart."""
    def do_POST(self):
        n = json.loads(self.rfile.read(int(self.headers['content-length'])))['max_tokens']
        self.send_response(200)
        self.send_header('content-type', 'text/event-stream')
        self.end_headers()
        for i in range(n):
            time.sleep(0.1 if i == 0 else 0.02)
            self.wfile.write(b'data: ' + json.dumps({'choices': [{'text': f'tok{i} '}]}).encode() + b'\n\n')
            self.wfile.flush()
        usage = {'choices': [], 'usage': {'prompt_tokens': 7, 'completion_tokens': n}}
        self.wfile.write(b'data: ' + json.dumps(usage).encode() + b'\n\ndata: [DONE]\n\n')

    def log_message(self, *a):
        pass


def selftest():
    httpd = http.server.HTTPServer(('127.0.0.1', 0), Fake)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    srv = Server(f'http://127.0.0.1:{httpd.server_port}')
    r = srv.complete('m', 'prompt', 6, 't')
    assert r['prompt_tokens'] == 7 and r['completion_tokens'] == 6 and r['counts'] == 'usage', r
    assert 0.08 <= r['first_s'] <= 0.6, r['first_s']
    assert 20 <= r['decode_tok_s'] <= 120, r['decode_tok_s']   # 5 pieces in 0.1 s: 50 tok/s
    row = rows_of([r], 'the figures')[-1]
    assert 'prompt      7 tok | gen   6 tok (usage)' in row and 'tok/s' in row and "begins: 'tok0 tok1" in row, row
    s = state()
    assert 'MemAvailable' in s and 'pool' in s and ('on mains' in s or 'on battery' in s), s
    # a draft: 10 tokens in 5 pieces, both streams' second tokens in the window where both decode
    res = [dict(r, first_s=1.0, times=[1.0, 1.5, 2.0, 2.5, 3.0], completion_tokens=10, tokens_per_piece=2.0),
           dict(r, first_s=2.0, times=[2.0, 2.5, 3.0, 3.5, 4.0], completion_tokens=10, tokens_per_piece=2.0)]
    a = aggregate(res)
    assert 6.4 <= a['aggregate_tok_s'] <= 6.7 and a['tok_s_while_all_decode'] == 12, a   # 20 tokens in 3 s; 12 in the 1 s both decode
    empty = dict(r, first_s=None, times=[], completion_tokens=0, pieces=0, tokens_per_piece=0, decode_tok_s=None)
    with_empty = aggregate([dict(res[0], times=[1.0, 1.5, 2.0, 2.5, 3.0]), empty])
    assert with_empty['empty_streams'] == 1 and 4.9 <= with_empty['aggregate_tok_s'] <= 5.1, with_empty   # the empty one left out
    none = aggregate([empty, empty])
    assert none['aggregate_tok_s'] is None and none['empty_streams'] == 2, none
    failed = dict(empty, error='RuntimeError: refused')
    assert 'refused' in rows_of([failed], 'x')[-1]
    assert 'ended at once' in rows_of([empty], 'x')[-1]
    serial = aggregate([dict(res[0], times=[1.0, 1.5, 2.0, 2.5, 3.0]), dict(res[1], first_s=3.5, times=[3.5, 4.0, 4.5, 5.0, 5.5])])
    assert serial['tok_s_while_all_decode'] is None and 4.0 <= serial['aggregate_tok_s'] <= 4.5, serial   # the second starts when the first is done
    httpd.shutdown()
    print(f'selftest: first token {r["first_s"]:.3f} s, decode {r["decode_tok_s"]:.1f} tok/s, '
          f'two streams {a["aggregate_tok_s"]:.1f} aggregate and {a["tok_s_while_all_decode"]:.0f} while all decode; '
          f'the row and the state read: as designed')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('name', nargs='?')
    ap.add_argument('--base', default='http://127.0.0.1:8000')
    ap.add_argument('--model')
    ap.add_argument('--streams', type=int, nargs='*', default=[2, 4])
    ap.add_argument('--lengths', type=lambda s: [int(x) for x in s.split(',')], default=[2000, 8000, 32000])
    ap.add_argument('--max-tokens', type=int, default=128)
    ap.add_argument('--stream-tokens', type=int, default=256)
    ap.add_argument('--golden', default=str(GOLDEN), help='a folder holding prose.txt, code.txt and cjk.txt')
    ap.add_argument('--long', default=str(LONG))
    ap.add_argument('--flush', help='a POST path that empties the prefix cache, before each long prompt')
    ap.add_argument('--only', type=lambda s: set(s.split(',')), default={'golden', 'streams', 'long'})
    ap.add_argument('--selftest', action='store_true')
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    if not args.name or not args.only <= {'golden', 'streams', 'long'}:
        ap.error('give NAME, and --only values among golden, streams, long')
    run(args.name, args)


if __name__ == '__main__':
    sys.exit(main())
