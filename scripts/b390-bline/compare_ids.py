#!/usr/bin/env python3
"""B-Line against the port on the same token ids: figures, texts, token-for-token agreement and teacher forcing
(compare_port.sh).

  compare_ids.py fig-port DIR NAME START END             the port's rates of one b70-decode run, from its log
  compare_ids.py fig-bline DIR VARIANT PROMPT START END  B-Line's generated ids and its /metrics figures of one request
  compare_ids.py fig-serve DIR SPEC PROMPT               the port's generated ids of one server answer (token_ids)
  compare_ids.py lines DIR SPEC LOG                      the port's server figures from its request lines
  compare_ids.py decode DIR URL                          every saved sequence to text through the running server;
                                                       the pairs judged and written to pairs.json (the port's
                                                       server by /detokenize where B-Line's engine cannot echo)
  compare_ids.py xscore DIR URL                          every saved sequence scored under the running server's model
  compare_ids.py report DIR                              the tables
  compare_ids.py passes DIR [DIR...]                      the server steps run once a folder (compare_muse.sh
                                                       PASSES=2): each run's speed and first token in each
                                                       folder, and the median over the folders
DIR is compare_port.sh's compare/<name>: gen/ holds the generated ids of <engine>.<variant>.<prompt>, fig/ the
figures with the requests, answers and metrics around them, log/ the logs, text/ the decoded texts.
"Decoded" is the server's echo of the ids (its own one generated token cut off again).
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from metrics_delta import delta  # noqa: E402

SHORT = ['prose', 'code', 'cjk']
PROMPTS = os.path.expanduser('~/local/src/intel-arc-inference-server/tests/golden/prompts')
# what compare_port.sh compared: its profile.json beside the figures names the long prompts, the stem of B-Line's block
# drafter and the labels; a folder without one is Qwen4's first comparison, with its names
DEFAULTS = {'long': ['q4exp_4k', 'q4exp_32k'], 'block': 'dblaze',
            'labels': {'bline_mtp': 'B-Line MTP 2', 'bline_block': 'B-Line DBlazeV4', 'port_block': 'port DBlazeV4',
                       'port_dflash': 'port DFlash 2', 'port_mtp': 'port b70-dec MTP'}}


def prompts_dir(p):
    """The prompts' folder: the golden one, or the one the profile names (profile.json's "prompts")."""
    return p.get('prompts') or PROMPTS


def profile(d):
    p = dict(DEFAULTS)
    path = os.path.join(d, 'profile.json')
    if os.path.exists(path):
        rec = json.load(open(path))
        # label by label: a folder recorded before a label existed keeps the default for it
        p['labels'].update(rec.get('labels') or {})
        p.update({k: v for k, v in rec.items() if k != 'labels'})
    return p


# which two runs of a prompt are judged against each other
# (the port's server reads the prompts' text, which tokenizes to one token more than the golden ids: its runs are
# judged only against each other)
def pairs(p):
    # the port's own drafter is a DFlash 2 one: where that is the block drafter, its serve.dflash run is that run
    other = [] if p['block'] == 'dflash' else [('serve.off', 'serve.' + p['block'])]
    return [('bline.plain', 'port.off'), ('bline.plain', 'bline.mtp'), ('serve.off', 'serve.mtp'), ('serve.off', 'serve.dflash'),
            ('bline.plain', 'bline.' + p['block'])] + other


# a drafter against the plain run of its own engine: their ids must be the same
def lossless(p):
    other = [] if p['block'] == 'dflash' else [('serve.off', 'serve.' + p['block'])]
    return [('bline.plain', 'bline.mtp'), ('bline.plain', 'bline.' + p['block']), ('serve.off', 'serve.mtp'),
            ('serve.off', 'serve.dflash'), ('port.off', 'port.mtp'), ('port.off', 'port.dflash')] + other
REQUEST = re.compile(r'request: prompt (\d+) ids \((\d+) cached, (\d+) read\), first token after ([0-9.]+) s = '
                     r'([0-9.]+) t/s read; (\d+) ids generated in ([0-9.]+) s = ([0-9.]+) t/s')
# the port's line for a finished speculative request: its drafted rounds, the drafts accepted of those made; the
# rounds at K 0 are plain steps without a draft (they count as steps too; Muse Glimmer 1.5's line has no such count:
# every round is a drafted one); with a prompt lookup (copies out of the prompt, 16 ids a step at most; the MTP head's
# long runs up to 63 drafts in one 64-row verify) its rounds, the drafts and the ids it brought. The lookup's rounds
# stand in a bracket on a dflash line and without one on an mtp line. Inkling 2 Mini names every drafter's line
# "dspark:" and counts its rounds at K as "K 0..7: a/b/c/...": the first is its plain steps. Its iteration count may
# carry its lookup rounds in a bracket ("(3 prompt lookup)").
STEPS = re.compile(r'^(?:dflash|mtp|dspark): K (?:<= )?\d+, (\d+) iterations(?: \(\d+ prompt lookup\))?, (\d+)/(\d+) drafts accepted \([0-9.]+\)'
                   r'(?:, [0-9.]+ ids a verify)?'   # Inkling's own tokens-a-verify figure, before its count
                   r'(?:, iterations at K (?:0/1/2/3|0\.\.\d+): (\d+))?'
                   r'.*?'
                   r'(?:; lookup: (\d+) iterations(?: \([^)]*\))?, \d+/\d+ drafts accepted, (\d+) of \d+ ids.*)?$')


def ids_of(path):
    return [int(x) for x in open(path).read().split()]


def post(url, body, timeout=900):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def get_text(url):
    with urllib.request.urlopen(url, timeout=60) as r:
        return r.read().decode()


def save_json(path, obj):
    with open(path, 'w') as f:
        json.dump(obj, f, indent=1)


def fig_port(d, name, start, end):
    fig = {'wall_s': round(float(end) - float(start), 1), 'lines': []}
    for line in open(os.path.join(d, 'log', 'port.' + name + '.log')).read().splitlines():
        m = re.match(r'generate: (\d+) ids, ([0-9.]+) t/s, ([0-9.]+) ms/token', line)
        if m:
            fig.update(gen_tokens=int(m.group(1)), tok_s=float(m.group(2)), ms_per_token=float(m.group(3)))
        m = re.match(r'tg: (\d+) ids in [0-9.]+ ms \(([0-9.]+) t/s, ([0-9.]+) ms/tok\)', line)   # Muse Glimmer 1.5's line
        if m:
            fig.update(gen_tokens=int(m.group(1)), tok_s=float(m.group(2)), ms_per_token=float(m.group(3)))
        m = re.match(r'Inkling generated (\d+) ids in \d+ iterations, ([0-9.]+) t/s, ([0-9.]+) ms/token', line)   # Inkling 2 Mini's line
        if m:
            fig.update(gen_tokens=int(m.group(1)), tok_s=float(m.group(2)), ms_per_token=float(m.group(3)))
        m = re.match(r'Inkling prompt: (\d+) ids, ([0-9.]+) t/s, ([0-9.]+) ms to first id', line)   # the same model's prompt pass
        if m:
            fig.setdefault('prompt_pass', []).append([int(m.group(1)), float(m.group(2))])
        m = re.match(r'pp: (\d+) ids in ([0-9.]+) ms \(([0-9.]+) t/s\)', line)
        if m:
            fig.setdefault('prompt_pass', []).append([int(m.group(1)), float(m.group(3))])
        if line.startswith(('prefill:', 'card 0:', 'plan at', 'request:', 'memory:', 'Inkling ')) or 'refused' in line or 'does not fit' in line:
            fig['lines'].append(line[:260])
    out = os.path.join(d, 'log', 'port.' + name + '.out')
    if os.path.exists(out):   # Muse Glimmer 1.5's --bench prints a table: | model | backend | pp | pp t/s | tg | tg t/s | ...
        for line in open(out).read().splitlines():
            m = re.match(r'\|[^|]+\| (l0(?:-int8)?) \| (\d+) \| ([0-9.]+) \| \d+ \| [0-9.]+ \|', line)
            if m:
                fig.setdefault('prompt_pass', []).append([int(m.group(2)), float(m.group(3))])
    save_json(os.path.join(d, 'fig', 'port.' + name + '.json'), fig)
    return fig


def fig_bline(d, variant, prompt, start, end):
    stem = os.path.join(d, 'fig', 'bline.%s.%s' % (variant, prompt))
    a = json.load(open(stem + '.answer.json'))
    fig = delta(stem + '.before.metrics', stem + '.after.metrics')
    if 'choices' not in a:
        fig['error'] = json.dumps(a)[:300]
    else:
        toks = (a['choices'][0].get('logprobs') or {}).get('tokens') or []
        gen = [int(re.match(r'token_id:(\d+)', t).group(1)) for t in toks]
        fig['gen_ids'] = len(gen)
        with open(os.path.join(d, 'gen', 'bline.%s.%s.ids' % (variant, prompt)), 'w') as f:
            f.write('\n'.join(map(str, gen)) + '\n')
    fig['wall_s'] = round(float(end) - float(start), 3)
    save_json(stem + '.json', fig)
    return fig


def fig_serve(d, spec, prompt):
    stem = os.path.join(d, 'fig', 'serve.%s.%s' % (spec, prompt))
    a = json.load(open(stem + '.answer.json'))
    if 'choices' not in a:
        print('  serve %-6s %-9s ERROR %s' % (spec, prompt, json.dumps(a)[:200]))
        return
    ch = a['choices'][0]
    gen = ch.get('token_ids') or []
    with open(os.path.join(d, 'gen', 'serve.%s.%s.ids' % (spec, prompt)), 'w') as f:
        f.write('\n'.join(map(str, gen)) + '\n')
    print('  serve %-6s %-9s %s | %d ids kept%s | begins: %r' % (
        spec, prompt, a.get('usage'), len(gen), '' if gen else ' (the answer names no token_ids)', ch.get('text', '')[:60]))


def fig_lines(d, spec, log_path):
    """The measured requests' lines, in order after the first (the warm-up's): the short prompts, then the long ones.
    The port prints a request's speculative line when the next one begins, so the line after a request's is its own."""
    text = open(log_path).read().splitlines()
    lines = [m for m in (REQUEST.search(l) for l in text) if m]
    steps = [m for m in (STEPS.match(l) for l in text) if m]
    names = SHORT + (profile(d)['long'] if spec == 'off' else [])
    for i, (name, m) in enumerate(zip(names, lines[1:])):
        fig = {'prompt_ids': int(m.group(1)), 'read': int(m.group(3)), 'first_token_s': float(m.group(4)),
               'read_tok_s': float(m.group(5)), 'gen_ids': int(m.group(6)), 'tok_s': float(m.group(8)), 'line': m.group(0)[:240]}
        if i + 1 < len(steps):
            s = steps[i + 1]
            plain = int(s.group(4) or 0)                  # the rounds at K 0: a plain step each
            n = int(s.group(1)) + plain + int(s.group(5) or 0)   # the drafted rounds, the plain steps, the lookup's
            fig.update(steps=n, plain_steps=plain, accepted=int(s.group(2)), drafts=int(s.group(3)),
                       lookup_ids=int(s.group(6) or 0), tok_per_step=round(fig['gen_ids'] / n, 2))
        save_json(os.path.join(d, 'fig', 'serve.%s.%s.json' % (spec, name)), fig)
        print('  port server %-9s %-9s %s' % (spec, name, m.group(0)[:200]))


def echo(url, model, ids):
    """The server's text for these ids: its echo, with the one token it must generate cut off again. With echo on,
    B-Line's logprobs.tokens names the prompt's tokens first and the generated one last."""
    try:
        a = post(url + '/v1/completions', {'model': model, 'prompt': ids, 'max_tokens': 1, 'temperature': 0, 'echo': True,
                                           'logprobs': 1})
    except urllib.error.HTTPError as e:
        if e.code != 400:
            raise
        # an engine without the prompt's log-probabilities refuses the echo with them (B-Line on Muse Glimmer 1.5): the
        # port's server turns ids into text itself
        return post(url + '/detokenize', {'model': model, 'tokens': ids})['prompt']
    ch = a['choices'][0]
    text = ch.get('text', '')
    piece = ((ch.get('logprobs') or {}).get('tokens') or [''])[-1]
    if isinstance(piece, str) and piece and not piece.startswith('token_id:') and text.endswith(piece):
        text = text[:-len(piece)]
    return text


def runs_of(d):
    runs = {}
    for f in sorted(os.listdir(os.path.join(d, 'gen'))):
        if f.endswith('.ids'):
            eng, var, prompt = f[:-4].split('.')
            runs.setdefault((eng, var), {})[prompt] = ids_of(os.path.join(d, 'gen', f))
    return runs


def decode(d, url):
    model = json.loads(get_text(url + '/v1/models'))['data'][0]['id']
    p = profile(d)
    pd = prompts_dir(p)
    runs = runs_of(d)
    prompt_text, texts = {}, {}
    for prompt in SHORT + p['long']:
        ids = ids_of(os.path.join(pd, prompt + '.ids'))
        prompt_text[prompt] = echo(url, model, ids)
        if prompt in p['long']:
            open(os.path.join(d, 'text', 'prompt.%s.txt' % prompt), 'w').write(prompt_text[prompt])
    for (eng, var), by_prompt in sorted(runs.items()):
        for prompt, gen in sorted(by_prompt.items()):
            texts[(eng, var, prompt)] = echo(url, model, ids_of(os.path.join(pd, prompt + '.ids')) + gen)
    pairs_ = []
    for prompt in SHORT:
        for a, b in pairs(p):
            ea, va, eb, vb = a.split('.') + b.split('.')
            if prompt not in runs.get((ea, va), {}) or prompt not in runs.get((eb, vb), {}):
                continue
            x, y = runs[(ea, va)][prompt], runs[(eb, vb)][prompt]
            common = 0
            while common < min(len(x), len(y)) and x[common] == y[common]:
                common += 1
            head = prompt_text[prompt] if common == 0 else echo(url, model, ids_of(os.path.join(pd, prompt + '.ids')) + x[:common])
            ta, tb = texts[(ea, va, prompt)], texts[(eb, vb, prompt)]
            pairs_.append({'prompt': prompt, 'a': a, 'b': b, 'common': common, 'n_a': len(x), 'n_b': len(y),
                           'same_positions': sum(1 for i in range(min(len(x), len(y))) if x[i] == y[i]),
                           'head_end': head[-100:],
                           'a_from': ta[len(head):] if ta.startswith(head) else ta, 'b_from': tb[len(head):] if tb.startswith(head) else tb})
    save_json(os.path.join(d, 'pairs.json'), pairs_)
    for (eng, var, prompt), t in sorted(texts.items()):
        open(os.path.join(d, 'text', '%s.%s.%s.txt' % (eng, var, prompt)), 'w').write(t[len(prompt_text[prompt]):])
    print('decoded %d sequences, judged %d pairs' % (len(texts), len(pairs_)))


def lp_value(v):
    return v.get('logprob') if isinstance(v, dict) else float(v)


def context_ids(d, eng, var, prompt):
    """The ids a sequence continues: the server's own prompt ids where it named them, else the golden file."""
    path = os.path.join(d, 'fig', '%s.%s.%s.answer.json' % (eng, var, prompt))
    if os.path.exists(path):
        named = json.load(open(path)).get('prompt_token_ids')
        if named:
            return named
    return ids_of(os.path.join(prompts_dir(profile(d)), prompt + '.ids'))


def xscore(d, url):
    """Every sequence under the server's model, token by token: the model's own first choice against the token the
    sequence has, that token's rank and its log-probability."""
    model = json.loads(get_text(url + '/v1/models'))['data'][0]['id']
    out = []
    for (eng, var), by_prompt in sorted(runs_of(d).items()):
        if var == 'uncapped' or (eng, var) == ('bline', 'mtp'):
            continue
        for prompt, gen in sorted(by_prompt.items()):
            if not gen:
                continue
            p = context_ids(d, eng, var, prompt)
            a = post(url + '/v1/completions', {'model': model, 'prompt': p + gen, 'max_tokens': 1, 'temperature': 0, 'echo': True,
                                               'prompt_logprobs': 5})
            rows = a['choices'][0].get('prompt_logprobs') or []
            agree = in_top = n = 0
            nll = 0.0
            for j, tok in enumerate(gen):
                i = len(p) + j
                if i >= len(rows) or not rows[i]:
                    continue
                entries = {int(k): lp_value(v) for k, v in rows[i].items()}
                first = max(entries, key=entries.get)
                n += 1
                agree += first == tok
                in_top += tok in entries
                nll -= entries.get(tok, -30.0)
            top0 = sorted(((int(k), lp_value(v)) for k, v in (rows[len(p)] or {}).items()), key=lambda e: -e[1])[:5] if len(rows) > len(p) and rows[len(p)] else []
            rec = {'run': '%s.%s' % (eng, var), 'prompt': prompt, 'tokens': n, 'agree': agree, 'in_top5': in_top,
                   'mean_nll': nll / n if n else None,
                   'first_choices': [[t, round(v, 3)] for t, v in top0]}
            out.append(rec)
            print('  %-16s %-9s %3d tokens: the model would have taken %3d of them (%3.0f %%), %3d lie in its top five; %.2f nats a token' % (
                rec['run'], prompt, n, agree, 100.0 * agree / n if n else 0, in_top, rec['mean_nll'] or 0))
    save_json(os.path.join(d, 'xscore.json'), out)


def load(d, name):
    path = os.path.join(d, 'fig', name + '.json')
    return json.load(open(path)) if os.path.exists(path) else None


def cell(f, bline):
    if not f:
        return '-'
    if 'error' in f:
        return 'error'
    if bline:
        tp = f.get('request_time_per_output_token_seconds')
        return '%.1f' % (1 / tp) if tp else '-'
    return '%.1f' % f['tok_s'] if 'tok_s' in f else '-'


def tokens_a_step(f):
    """A drafter's request: the tokens it brought a step, with the steps that had no draft and the ids the port's
    prompt lookup copied beside them. B-Line from its counters (the steps are its drafts); the port's server from its
    own line. None without them."""
    n = f.get('spec_decode_num_drafts_total')
    if n:
        return '%.2f' % (f['request_generation_tokens'] / n)
    if f.get('tok_per_step'):
        return '%.2f%s%s' % (f['tok_per_step'], ' (%d without a draft)' % f['plain_steps'] if f.get('plain_steps') else '',
                             ' (%d ids by lookup)' % f['lookup_ids'] if f.get('lookup_ids') else '')
    return None


def measure(f, run, what):
    """A server run's figure: B-Line's from its metrics, the port's server's from its request lines."""
    if not f or 'error' in f:
        return None
    if run.startswith('bline'):
        v = f.get('time_to_first_token_seconds' if what == 'first' else 'request_time_per_output_token_seconds')
        return None if not v else (v if what == 'first' else 1 / v)
    return f.get('first_token_s' if what == 'first' else 'tok_s')


def passes(dirs):
    """The server steps run once a folder (compare_muse.sh PASSES=2): each run's speed and first token on each prompt in
    each folder, and the median over the folders."""
    p = profile(dirs[0])
    runs = [r for r in ('bline.plain', 'bline.mtp', 'bline.' + p['block'], 'serve.off', 'serve.dflash') if load(dirs[0], r + '.prose')]
    names = [os.path.basename(os.path.normpath(d)) for d in dirs]
    for what, title in (('speed', 'tok/s'), ('first', 'the first token, s')):
        print('=== the passes: %s by the servers (B-Line from its metrics, the port from its request lines), the median last ===' % title)
        print('%-13s %-9s %s  %s' % ('run', 'prompt', '  '.join('%-16s' % n for n in names), 'median'))
        for run in runs:
            for prompt in SHORT + p['long']:
                v = [measure(load(d, '%s.%s' % (run, prompt)), run, what) for d in dirs]
                nums = sorted(x for x in v if x is not None)
                med = None
                if nums:
                    med = nums[len(nums) // 2] if len(nums) % 2 else (nums[len(nums) // 2 - 1] + nums[len(nums) // 2]) / 2
                fmt = '%.3f' if what == 'first' else '%.1f'
                print('%-13s %-9s %s  %s' % (run, prompt, '  '.join('%-16s' % (fmt % x if x is not None else '-') for x in v),
                                             fmt % med if med is not None else '-'))
        print()


def report(d):
    p = profile(d)
    lab, block, long = p['labels'], p['block'], p['long']
    cols = [('bline.plain', 'B-Line plain'), ('bline.mtp', lab['bline_mtp']), ('port.off', 'port b70-decode'),
            ('port.mtp', lab['port_mtp']), ('serve.off', 'port srv plain'), ('serve.mtp', 'port MTP head'),
            ('serve.dflash', lab['port_dflash'])]
    # the block drafter's columns, each where its figures are; the port's own DFlash 2 column stands in for its run
    # where the block drafter is a DFlash 2 one
    cols += [c for c in (('bline.' + block, lab['bline_block']), ('serve.' + block, lab['port_block']))
             if (block != 'dflash' or c[0].startswith('bline')) and load(d, '%s.%s' % (c[0], SHORT[0]))]
    cols = [c for c in cols if load(d, '%s.%s' % (c[0], SHORT[0]))]   # a model without an MTP head: no empty columns
    long = p['long']
    print('=== decode speed, tok/s: greedy ids after the same prompt (the port\'s server reads the same text) ===')
    print('%-10s' % 'prompt' + ''.join('%-18s' % c[1] for c in cols))
    for prompt in SHORT:
        print('%-10s' % prompt + ''.join('%-18s' % cell(load(d, '%s.%s' % (c[0], prompt)), c[0].startswith('bline')) for c in cols))
    print('--- tokens a step: the prompts in the order above ---')
    for prompt in SHORT:
        cells = ['%s %s' % (label, s) for key, label in cols for s in [tokens_a_step(load(d, '%s.%s' % (key, prompt)) or {})] if s]
        if cells:
            print('%-10s %s' % (prompt, ' | '.join(cells)))
    print('--- first token, s ---')
    for prompt in SHORT + long:
        cells = []
        for key, label in cols:
            f = load(d, key + '.' + prompt)
            if not f:
                continue
            v = f.get('time_to_first_token_seconds') if key.startswith('bline') else f.get('first_token_s')
            if v is not None:
                cells.append('%s %.3f' % (label, v))
        if cells:
            print('%-10s %s' % (prompt, ' | '.join(cells)))
    print('--- the prompt pass, tok/s ---')
    for name in ('port.bench.bf16', 'port.bench.int8'):
        f = load(d, name)
        if f:
            print('%-18s %s' % (name, ', '.join('%d: %.0f' % tuple(kv) for kv in f.get('prompt_pass', [])) or (f['lines'][-1] if f['lines'] else 'no row')))
    for prompt in long:
        f = load(d, 'bline.plain.' + prompt)
        if f and f.get('time_to_first_token_seconds'):
            print('%-18s %-10s %d tokens to the first token in %.2f s = %.0f tok/s' % (
                'bline.plain', prompt, f['request_prompt_tokens'], f['time_to_first_token_seconds'],
                f['request_prompt_tokens'] / f['time_to_first_token_seconds']))
        f = load(d, 'serve.off.' + prompt)
        if f:
            print('%-18s %-10s %d ids read, first token after %.2f s = %.0f tok/s' % ('port srv plain', prompt, f['read'], f['first_token_s'], f['read_tok_s']))
        f = load(d, 'port.off.' + prompt)
        if f and f.get('prompt_pass') and f.get('first_token_s') is None:
            n, rate = f['prompt_pass'][-1]
            print('%-18s %-10s %d ids to the first id at %.0f tok/s' % ('port b70-decode', prompt, n, rate))
    print()
    runs = runs_of(d)
    judged = [(a, b) for a, b in lossless(p) if runs.get(tuple(a.split('.'))) and runs.get(tuple(b.split('.')))]
    if judged:
        print('=== a drafter against the plain run of its engine (greedy: every id the same) ===')
        for a, b in judged:
            for prompt in SHORT:
                if prompt not in runs[tuple(a.split('.'))] or prompt not in runs[tuple(b.split('.'))]:
                    continue
                x, y = runs[tuple(a.split('.'))][prompt], runs[tuple(b.split('.'))][prompt]
                common = 0
                while common < min(len(x), len(y)) and x[common] == y[common]:
                    common += 1
                print('  %-12s %-9s against plain: %s' % (b, prompt, 'identical, %d ids' % len(x) if common == len(x) == len(y) else
                                                          'ALIKE ONLY THE FIRST %d of %d and %d' % (common, len(x), len(y))))
    print()
    print('=== the same prompt, token for token: where two runs first differ ===')
    pairs_ = json.load(open(os.path.join(d, 'pairs.json'))) if os.path.exists(os.path.join(d, 'pairs.json')) else []
    if not pairs_:   # a second pass (compare_muse.sh PASSES=2) keeps its ids; its texts are not made
        print('  (no pairs.json in this folder: its texts were not made)')
    for p in pairs_:
        if p['a'].split('.')[0] == 'bline' and p['b'] in ('bline.mtp', 'bline.' + block) or p['a'] == 'serve.off' and p['b'] != 'bline.plain' or p['a'] == 'port.off' and p['b'] == 'serve.off':
            kind = 'drafter against plain' if (p['a'].split('.')[0] == p['b'].split('.')[0]) else 'against B-Line'
        else:
            kind = ''
        print('%-10s %-12s against %-12s: the first %d of %d and %d ids alike' % (p['prompt'], p['a'], p['b'], p['common'], p['n_a'], p['n_b']))
        if p['common'] < max(p['n_a'], p['n_b']):
            print('    ...%s' % p['head_end'][-90:].replace('\n', '\\n'))
            print('    %s: %r' % (p['a'], p['a_from'][:230]))
            print('    %s: %r' % (p['b'], p['b_from'][:230]))
    path = os.path.join(d, 'xscore.json')
    if os.path.exists(path):
        print()
        print('=== every sequence under B-Line\'s model (teacher forcing): its own first choice against the token taken ===')
        for r in json.load(open(path)):
            print('  %-16s %-9s %3d tokens: B-Line would have taken %3d (%3.0f %%), %3d in its top five, %.2f nats a token; first choices: %s' % (
                r['run'], r['prompt'], r['tokens'], r['agree'], 100.0 * r['agree'] / r['tokens'] if r['tokens'] else 0, r['in_top5'],
                r['mean_nll'] or 0, ', '.join('%d %.2f' % (t, v) for t, v in r['first_choices'][:3])))


if __name__ == '__main__':
    cmd, d = sys.argv[1], sys.argv[2]
    if cmd == 'fig-port':
        print(json.dumps({k: v for k, v in fig_port(d, *sys.argv[3:6]).items() if k != 'lines'}))
    elif cmd == 'fig-bline':
        f = fig_bline(d, *sys.argv[3:7])
        tp = f.get('request_time_per_output_token_seconds')
        print('  bline %-5s %-9s first token %.3f s | prompt %d | %s | %d ids kept' % (
            sys.argv[3], sys.argv[4], f.get('time_to_first_token_seconds', 0), f.get('request_prompt_tokens', 0),
            ('%.1f tok/s' % (1 / tp)) if tp else f.get('error', 'no speed'), f.get('gen_ids', 0)))
    elif cmd == 'fig-serve':
        fig_serve(d, *sys.argv[3:5])
    elif cmd == 'lines':
        fig_lines(d, sys.argv[3], sys.argv[4])
    elif cmd == 'decode':
        decode(d, sys.argv[3])
    elif cmd == 'xscore':
        xscore(d, sys.argv[3])
    elif cmd == 'report':
        report(d)
    elif cmd == 'passes':
        passes(sys.argv[2:])
    else:
        raise SystemExit(__doc__)
