#!/usr/bin/env python3
"""An OpenAI-compatible server over OpenVINO GenAI, for a folder of an exported model: GET /health, GET /v1/models and
POST /v1/completions, plain or streamed as server-sent events (one data object a piece, a last one with `usage`, then
[DONE]), as the other engines' servers send them. The prompts are raw text: no chat template is applied. One pipeline
serves every request; with --kv-gb it is a continuous-batching pipeline with a cache of that size, and requests that
arrive together are batched by its scheduler (without it, they are served one at a time under a lock). --draft loads the
folder's draft model. The token counts and `timings` of a reply are the pipeline's own (PerfMetrics).
   serve.py MODEL [--port 8000] [--host 127.0.0.1] [--draft] [--kv-gb N] [--max-seqs N] [--prefix-cache]
The model folder is Intel's OpenVINO IR (OpenVINO/Qwen4-35B-A3B-int4-ov: the language model, the text and n-gram
embeddings, an MTP draft model, the vision tower), read with the December 2026 nightlies the model card names.
"""
import argparse
import json
import os
import queue
import signal
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import openvino_genai as ov_genai


def metrics_of(perf):
    mean = lambda pair: round(pair.mean, 3) if pair and pair.mean >= 0 else None
    return {'prompt_tokens': perf.get_num_input_tokens(), 'completion_tokens': perf.get_num_generated_tokens(),
            'timings': {'ttft_ms': mean(perf.get_ttft()), 'tpot_ms': mean(perf.get_tpot()),
                        'throughput_tok_s': mean(perf.get_throughput()), 'generate_ms': mean(perf.get_generate_duration()),
                        'inference_ms': mean(perf.get_inference_duration()), 'load_ms': perf.get_load_time(),
                        'prefix_cache_hit_tokens': perf.get_num_prefix_cache_hit_tokens()}}


class Server(ThreadingHTTPServer):
    # Daemon threads, and a stop that waits for the generations in flight by its own count: with threads that are
    # waited for, one idle keep-alive connection kept the first form of this server alive after its "stopped".
    daemon_threads = True
    allow_reuse_address = True
    inflight = 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('model')
    ap.add_argument('--port', type=int, default=8000)
    ap.add_argument('--host', default='127.0.0.1')
    ap.add_argument('--draft', action='store_true', help="load the folder's draft model")
    ap.add_argument('--kv-gb', type=float, default=0, help='a continuous-batching pipeline with a KV cache of this size in GB')
    ap.add_argument('--max-seqs', type=int, default=4)
    ap.add_argument('--prefix-cache', action='store_true')
    ap.add_argument('--draft-tokens', type=int, default=1, help='with --draft: the tokens the draft proposes a step (the model card: 1)')
    ap.add_argument('--pipeline', choices=['auto', 'llm', 'vlm'], default='auto',
                    help='a folder with a vision tower goes to the VLM pipeline: the text pipeline loads it but cannot run it')
    args = ap.parse_args()
    model = Path(args.model).resolve()
    t0 = time.perf_counter()
    kwargs = {'draft_model': ov_genai.draft_model(str(model), 'GPU')} if args.draft else {}
    config = {}
    if args.kv_gb:
        sc = ov_genai.SchedulerConfig()
        sc.cache_size = int(args.kv_gb)
        sc.max_num_seqs = args.max_seqs
        sc.enable_prefix_caching = args.prefix_cache
        config['scheduler_config'] = sc
    vlm_folder = (model / 'openvino_vision_embeddings_model.xml').exists()
    if args.pipeline == 'vlm' or (args.pipeline == 'auto' and vlm_folder):
        pipe, kind = ov_genai.VLMPipeline(str(model), 'GPU', **config, **kwargs), 'VLMPipeline'   # keywords, not a mapping
    else:
        pipe, kind = ov_genai.LLMPipeline(str(model), 'GPU', config, **kwargs), 'LLMPipeline'
    Server.inflight = 0
    print(f'{kind} loaded {model.name} in {time.perf_counter() - t0:.1f} s; draft model {"on" if args.draft else "off"}; '
          f'{"continuous batching, KV cache " + str(args.kv_gb) + " GB, " + str(args.max_seqs) + " sequences" if args.kv_gb else "one sequence at a time"}',
          flush=True)
    lock = threading.Lock() if not args.kv_gb else None
    model_id = model.name

    def generate(prompt, body):
        cfg = ov_genai.GenerationConfig()
        cfg.apply_chat_template = False
        cfg.max_new_tokens = int(body.get('max_tokens') or 128)
        temperature = float(body.get('temperature') or 0)
        cfg.do_sample = temperature > 0
        cfg.temperature = temperature if temperature > 0 else 1.0
        cfg.top_p = float(body.get('top_p') or 1.0)
        cfg.ignore_eos = bool(body.get('ignore_eos'))
        if args.draft:   # MTP speculative decoding: the model card's settings
            cfg.num_assistant_tokens = args.draft_tokens
            cfg.assistant_confidence_threshold = 0.0
        streamer = body.pop('_streamer', None)
        Server.inflight += 1
        if lock is not None:
            lock.acquire()
        try:
            if kind == 'LLMPipeline':
                return pipe.generate(prompt, cfg, streamer=streamer)
            try:
                return pipe.generate(prompt, [], [], cfg, streamer=streamer)
            except TypeError:
                return pipe.generate(prompt, cfg, streamer=streamer)
        finally:
            if lock is not None:
                lock.release()
            Server.inflight -= 1

    class Handler(BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'
        timeout = 30   # an idle keep-alive connection ends by itself

        def log_message(self, *a):
            pass

        def _send(self, code, payload, content_type='application/json'):
            data = payload if isinstance(payload, bytes) else json.dumps(payload).encode()
            self.send_response(code)
            self.send_header('content-type', content_type)
            self.send_header('content-length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            if self.path == '/health':
                self._send(200, {'status': 'ok'})
            elif self.path == '/v1/models':
                self._send(200, {'object': 'list', 'data': [{'id': model_id, 'object': 'model', 'owned_by': 'openvino'}]})
            else:
                self._send(404, {'error': {'message': 'not found'}})

        def do_POST(self):
            if self.path != '/v1/completions':
                return self._send(404, {'error': {'message': 'not found'}})
            body = json.loads(self.rfile.read(int(self.headers.get('content-length') or 0)) or b'{}')
            prompt = body['prompt'] if isinstance(body.get('prompt'), str) else body['prompt'][0]
            if not body.get('stream'):
                try:
                    res = generate(prompt, body)
                except Exception as e:
                    print(f'generation failed: {e!r}', flush=True)
                    return self._send(500, {'error': {'message': repr(e)}})
                perf = res.perf_metrics
                return self._send(200, {'id': 'openvino', 'object': 'text_completion', 'model': model_id,
                                        'choices': [{'text': res.texts[0], 'index': 0, 'finish_reason': 'stop'}],
                                        'usage': metrics_of(perf)})
            pieces = queue.Queue()

            def on_piece(text):
                pieces.put(text)
                return False

            def run():
                try:
                    pieces.put(('done', generate(prompt, dict(body, _streamer=on_piece))))
                except Exception as e:
                    print(f'generation failed: {e!r}', flush=True)
                    pieces.put(('error', repr(e)))

            threading.Thread(target=run, daemon=True).start()
            self.send_response(200)
            self.send_header('content-type', 'text/event-stream')
            self.send_header('cache-control', 'no-cache')
            self.end_headers()
            try:
                while True:
                    item = pieces.get()
                    if isinstance(item, tuple):
                        kind_, payload = item
                        last = {'id': 'openvino', 'object': 'text_completion', 'model': model_id, 'choices': [],
                                'usage': metrics_of(payload.perf_metrics) if kind_ == 'done' else None}
                        if kind_ == 'error':
                            last['error'] = {'message': payload}
                        self.wfile.write(b'data: ' + json.dumps(last).encode() + b'\n\ndata: [DONE]\n\n')
                        self.wfile.flush()
                        break
                    self.wfile.write(b'data: ' + json.dumps({'id': 'openvino', 'object': 'text_completion', 'model': model_id,
                                                             'choices': [{'text': item, 'index': 0, 'finish_reason': None}]}).encode() + b'\n\n')
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError):
                pass   # the client went: the generation runs to its end and is dropped

    httpd = Server((args.host, args.port), Handler)

    def stop(*_):
        threading.Thread(target=httpd.shutdown, daemon=True).start()   # no new connections are taken
        t = time.time()
        while Server.inflight > 0 and time.time() - t < 600:            # those generating finish (the rule: never a kill mid-work)
            time.sleep(0.2)
        if Server.inflight:
            print(f'stopped with {Server.inflight} generation(s) still in flight after 600 s', flush=True)
    print(f'serving on http://{args.host}:{args.port} (openvino {__import__("openvino").__version__}, genai '
          f'{ov_genai.__version__.split("-")[0] if hasattr(ov_genai, "__version__") else ""})', flush=True)
    httpd.serve_forever()
    print('stopped', flush=True)
    os._exit(0)   # the daemon threads of idle connections do not hold the exit


if __name__ == '__main__':
    sys.exit(main())
