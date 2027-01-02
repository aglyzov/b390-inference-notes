# Benchmarks and measured behavior

Last updated: 2027-01-02.

> **2026-12-28: xpu-serve, inferzero and XeMaya were removed** at the user's request after the Q6_K measurements
> below, and with them their scripts, prompts and logs (`scripts/q6/`, `scripts/inferzero/`, `gemma4_*.sh`,
> `gguf_header.py`, `prompts/`). Their sections are history; the port and B-Line are the two engines left, and the
> "Reproduce" blocks and file citations of those sections point at nothing any more.

All local tests ran on the Arc B390 / Core Ultra X9 388H CachyOS machine with 62.24 GiB shared
memory. Run only one engine at a time.

## xpu-serve Qwen3.8-27B sweeps (history: engine removed 2026-12-28)

Conditions: `xpu-serve bench`, context `8192`, `--kv-dtype i8`, prompt 512 tokens,
generation 128 tokens, text-only (`--no-vision`). Values are ranges across timed runs, not
single cherry-picked results.

| Quant | Speculative mode | Prefill (tok/s) | Decode (tok/s) | Tokens accepted / verify |
|---|---|---:|---:|---:|
| Q8_0 | plain | 302–329 | 3.1–3.2 | — |
| Q8_0 | MTP fixed k=5 | 291–334 | 14.0–15.9 | 5.29–5.77 |
| Q8_0 | MTP adaptive, max k=7 | 311–364 | 13.1–23.0 | 4.70–7.94 |
| Q4_0 | plain | 373–388 steady* | 5.5–5.9 | — |
| Q4_0 | MTP fixed k=5 | 340–361 | 19.6–24.9 | 4.54–5.77 |
| Q4_0 | MTP fixed k=6 | 316–350 | 23.8–29.2 | 5.29–6.68 |
| Q4_0 | MTP adaptive, max k=7 | 360–393 | 26.5–35.9 | 5.77–7.94 |

\* One cold Q4_0 plain prefill outlier measured 21.4 tok/s; steady runs were 373–388.

### Observations

- MTP roughly doubles Q8_0 and multiplies Q4_0 decode several-fold in this short benchmark.
- Q4_0 MTP adaptive max k=7 was the fastest local configuration, with fixed k=6 close behind.
- Decode acceptance varies substantially by prompt/text; adaptive mode avoids always paying for
  seven drafts when acceptance is low.
- Q4_0 passive decode is only ~1.8× Q8_0 decode in this bench despite ~1.8× smaller weights;
  launch/other per-step overhead is part of the limit. With MTP, Q4_0's advantage grows.
- Benchmark variance exists; cold start/compile/import and thermal state can affect runs.

### Q4_0 full-context load smoke test

xpu-serve Q4_0 with `CTX=262144`:
- Ready in ~13.6 s.
- Context 262,144; i8 KV cache 8.6 GiB.
- About 33.1 GiB GPU memory left after load.
- Host `MemAvailable` ~33 GiB, swap ~234 MiB.
- Confirms full native context fits with Q4_0 on 62 GiB UMA.

### Q8_0 full-context failure

Q8_0 at 262,144:
- xpu-serve keeps the 29 GB pack mapped while holding its GPU-visible copy plus 8.6 GiB KV.
- That exceeded available RAM on this 62 GiB machine; observed kswapd allocation stalls,
  swap thrash, and hang.
- Mitigation in launcher: default Q8_0 context lowered to 65,536 (~2.2 GiB KV).
- Raising CTX for Q8_0 requires lighter weights/quant, smaller KV format, or more free RAM.

## inferzero Qwen3.8 Q4_0 runs (history: engine removed 2026-12-28)

Setup: `serverz` with `Qwen3.8-27B-Q4_0.gguf`, Arc B390, 62 GiB UMA, MTP enabled where noted.

| Run | Context | Prompt speed | Generation speed | Reported memory effects |
|---|---:|---:|---:|---|
| `--ctx auto --mtp` | auto chose 249,856 | 114.8 tok/s at 469-token prompt | 8.5–11.3 tok/s | RSS 15.76–15.95 GiB; GPUActive 26.9–27.5 GiB; MemAvailable after bench 31.3 GiB |
| `--ctx 262144 --mtp` | 262,144 | 146.9 tok/s at 481-token prompt | 9.6–10.1 tok/s | `/props` GPU total 23.31 GiB vs 24.0 GiB budget; **1.35 GiB weights spilled to host**; RSS 15.54–15.71 GiB (RssFile 15.24 GiB); GPUActive 26.0–26.6 GiB; GPUReclaim 4.25 GiB; MemAvailable ~28.3 GiB |
| `--ctx 262144` plain | 262,144 | 58.8 tok/s at 82-token prompt | 5.16–5.42 tok/s | GPU total 21.41 GiB; **2.21 GiB host-spilled weights**; RSS ~15.2–15.4 GiB; GPUActive ~25–25.5 GiB; GPUReclaim ~6.2–6.8 GiB |

### inferzero vs xpu-serve

- **MTP:** xpu-serve is much faster locally (~26–36 tok/s in 8k short bench vs ~9–11 tok/s
  inferzero generation). This is a large gap, not just variance.
- **Plain decode:** closer: xpu-serve ~5.5–5.9 tok/s vs inferzero ~5.2–5.4 tok/s.
- Inferzero's conservative iGPU budget explains host spill at 262,144 when `MemAvailable` was
  depressed by stale `GPUReclaim`. After reclaiming GPU memory, the budget should rise enough to
  avoid spill (see `memory.md`); retest after confirming a high `MemAvailable` via `gpu-mem-status`.

## inferzero on the three golden prompts, before and after its update (2026-12-26; history)

The three prompts the b70-serve tests read by `--ids` (`tests/golden/prompts/`: prose, code, cjk), their raw text
through inferzero's `/v1/completions`, greedy, 128 tokens, after one warm-up request. Qwen3.8-27B Q4_0 at `--ctx 8192`,
plain and with `--mtp`. One script for both runs back to back (`scripts/inferzero/three_prompts.sh`), the pool drained
before each start, each run in a unit of its own. On battery (56–64 %), 02:03–02:23: one period. The figures are the
server's own line for each request (`scripts/inferzero/logs/`).

| | first token, s | generation, tok/s | drafts accepted |
|---|---:|---:|---|
| `146a54a` (2026-12-22), plain | 0.34–0.37 | 5.71 / 5.73 / 5.69 | |
| `bee7e88b` (2026-12-26), plain | 0.36–0.40 | 5.79 / 5.61 / 5.73 | |
| `146a54a`, `--mtp` | 0.36–0.38 | 8.56 / 20.66 / 9.37 | 60/132, 104/122, 67/131 |
| `bee7e88b`, `--mtp` | 0.37–0.41 | 8.80 / 20.24 / 9.49 | 60/132, 104/122, 67/131 |

The order is prose / code / cjk. The prompt pass is 104–180 tok/s at 39–62 tokens (0.3–0.4 s), in every run.

- **The update changed no speed here:** every pair is within 3 %, with the same drafts accepted and the same text:
  the twelve answers are identical, and plain matches `--mtp` on each prompt.
- **The drafter's gain depends on the text**, as with the other engines: 1.5x on prose, 3.6x on code, 1.7x on cjk.
- **Memory:** with 54 GiB available at load the server counts a 45.5–46 GiB share and keeps the decoded weights
  resident for the prompt pass ("W8 resident": 23.25 GiB beside the model's 14.95 GiB), so at 8k context it holds
  43.6–44.9 GiB (`GPUActive`) and leaves the host 10.5–11.9 GiB. `--budget 0` frees the resident copy.
- **A start is slow on battery, and the first one after an update slower still:** ready in 119–126 s on the old
  build, in 199 s on the new build's first start (178 kernel files compiled, the cache 177 → 202 MB) and in 125 s on
  its second.
- **The port's rows on the same prompts are in other periods**, so they are not compared here: `b70-decode --ids`,
  mains, 2026-12-25 21:34–21:48: plain 6.83 / 6.91 / 6.90, the MTP head 10.66 / 18.05 / 9.53, DFlash 2 16.61 /
  38.80 / 9.12 tok/s.
- Not in this period: inferzero at a longer context or with other drafters, and the other engines on battery.

## intel-arc-inference-server (B390 port) and xpu-serve, Qwen3.8-27B (2026-12-24; xpu-serve's columns are history)

Conditions: both engines between 13:36 and 13:44 on mains (charging, 88–92%), the GPU's reclaimable pool drained
before every run, one engine at a time. The laptop went on battery at 13:59; nothing measured after that is in
the tables up to "The same text through both servers", which is a battery period of its own.
The port reads the project's own W4A16 GPTQ export (20 GB, 14.27 GB read a token); xpu-serve reads the Q4_0 GGUF
(16.06 GB). Both greedy, 8,192-token context, int8 KV cache for xpu-serve, bf16 for the port (their launchers'
defaults).

### Each engine's own benchmark: a 512-token synthetic prompt, 128 generated

| Engine | Weights | Mode | Prompt pass, 512 tokens | Generation |
|---|---|---|---:|---:|
| `b70-decode --bench` | W4A16 GPTQ | plain | 234.0 tok/s (2,188 ms) | 6.76 tok/s (147.9 ms/token) |
| `xpu-serve bench`, 3 runs | Q4_0 | plain | 407.8–419.1 tok/s | 6.2–6.3 tok/s |
| `xpu-serve bench`, 3 runs | Q4_0 | MTP adaptive, up to 7 | 339.4–401.4 tok/s | 27.1–33.2 tok/s, 5.77–7.94 ids a verify |

- Plain generation in six port runs today: 6.55–6.89 tok/s, against xpu-serve's 5.5–5.9 of the earlier table and
  6.2–6.3 now. Within one period the port is about 5–10% ahead.
- The prompt pass is the other way round: xpu-serve 1.75× faster at 512 tokens. The port's pass scales with the
  prompt: 435.6 tok/s at 2,048 tokens and 673.4 at 4,096 (`--bench --prefill-length`). xpu-serve at those lengths
  was not measured today.
- The two drafted rows are **not** comparable with each other: each engine's benchmark uses its own text, and the
  drafter's gain depends on the text (the same text through both servers is further down). `b70-decode --bench`
  times the plain engine only.

### The prompt pass by length (mains, 15:57–16:04, all three within seven minutes)

`b70-decode --bench --prefill-length 512,2048,4096 --tg 128` for the port (its bf16 pass with a 4,096 chunk, its int8
pass with 16,384), and `xpu-serve bench --ctx 16384 --kv-dtype i8 --prompt-tokens N`, 3 runs each, for xpu-serve.

| prompt length | port, bf16 pass | port, int8 pass (`--prefill-backend l0-int8`) | xpu-serve Q4_0 |
|---|---:|---:|---:|
| 512 tokens | 230 tok/s (2.22 s) | 185 tok/s (2.76 s) | **408–419 tok/s** (1.22–1.26 s) |
| 2,048 tokens | 422 tok/s (4.86 s) | **1,079 tok/s** (1.90 s) | 363–383 tok/s (5.34–5.64 s) |
| 4,096 tokens | 650 tok/s (6.30 s) | **1,038 tok/s** (3.95 s) | 364–371 tok/s (11.05–11.25 s) |

- xpu-serve's prompt pass is flat at about 370 tok/s from 512 to 4,096 tokens; the port's bf16 pass scales with the
  length and passes it somewhere between 665 tokens (172–177 tok/s through the server, against xpu-serve's 229)
  and 2,048; the int8 pass is 2.8×–2.9× xpu-serve's from 2,048 tokens on and loses at 512.
- The int8 pass was run on this GPU for the first time after the seventh commit of the port (`pf_colmax_rot` without
  scratch on this die; `port-b390-notes.md`). It turns the int8 KV cache on and keeps an int8 copy of every prompt
  linear, 24.3 GB: the process held 49.2 GB in this bench against 34.1 with the bf16 pass.
- Generation is the same with either pass: 6.4–6.9 tok/s in these runs.
- The int8 pass is lossy. On the suite's 42-id prompt its 128 greedy ids were the bf16 pass's; on the 43-id prose
  prompt in the server the answer diverged from the bf16 pass's after about ten tokens.

### The port's drafter on text (the model's own MTP head, at most 3 drafts)

| Prompt | Generated | Plain | With MTP | Drafts accepted |
|---|---:|---:|---:|---|
| the prose prompt (42 ids) | 128 | 6.63 tok/s, 150.9 ms/token | 10.31 tok/s, 97.0 ms/token | 64 of 148 (43%), 2.00 ids a round |
| the suite's long prompt, first 512 ids | 128 | 6.89 tok/s | 18.32 tok/s | 96 of 96 (100%), 4.00 ids a round |

- The second prompt repeats three passages 20 times, and the model predicts every draft: 18.3 tok/s is what perfect
  acceptance gives with 3 drafts (one plain step costs 151 ms, a round of draft-and-verify 194 ms), not a typical
  rate.
- The 128 greedy ids are identical with and without the drafter on the prose prompt: the speculative path is exact
  on this GPU.

### The port's server (`b70-serve`, MTP up to 3 drafts, adaptive, with prompt lookup)

| Request | First token | Generation |
|---|---:|---:|
| continuation of the prose prompt (43 ids), 128 tokens | 1.32 s | 10.7–10.8 tok/s (two servers) |
| continuation of 665 ids of natural technical text, 128 tokens | 4.85 s: restore 0.86 s, prompt pass 3.99 s (167 tok/s) | 11.7 tok/s |
| the same prompt again (prefix cache hit, 665 of 665 ids) | 0.014 s | 12.3 tok/s |
| chat: one question (61 ids), 96 tokens of which 60 reasoning | 0.30 s | 13.9 tok/s |

The same request twice gave the same text, and the server with a 12 GiB prefix cache the same text as with 4 GiB.

### The same text through both servers (battery, 15:25–15:30)

Both servers within five minutes of each other on battery (64–66%), the pool drained before each, the same two
prompts, 128 tokens, greedy, 8,192-token context. xpu-serve: `run-qwen38-q4` with `CTX=8192` (Q4_0, int8 KV, MTP
adaptive up to 7). The port: `b70-serve --max-len 8192`, once with `--spec mtp` (the model's own head, up to 3 drafts)
and once with its default, which took the DFlash 2 drafter (up to 7).

| | port, MTP head (≤3) | port, DFlash 2 (≤7) | xpu-serve Q4_0, MTP (≤7) |
|---|---:|---:|---:|
| prose prompt (43 tokens): first token | 0.48 s | 0.94 s | 0.59 s |
| prose prompt: generation | 9.7 tok/s | **13.0 tok/s** | 9.0 tok/s |
| natural text (665 tokens): first token | 3.77 s | 3.87 s | **2.90 s** |
| natural text: generation | 12.5 tok/s | **16.5 tok/s** | 12.1 tok/s |

- The prompts: the suite's prose prompt, and 665 ids of natural technical text (the first 2,300 characters of these
  notes). The same text in both engines; the answers begin with the same words and then differ, as two quantizations
  of the model do (W4A16 GPTQ against Q4_0).
- The drafter's gain depends on the text. xpu-serve's 27–33 tok/s above comes from its benchmark's text, on which it
  accepts 5.8–7.9 drafts a round; on these two it is at 9.0–12.1. The port's DFlash 2 accepted 76 of 319 drafts on the
  prose prompt (24%).
- The two engines are about equal with the port's MTP head; with DFlash 2 the port is ahead on drafting, and xpu-serve
  ahead on reading the prompt.
- Not in this period: the port's plain decoding on battery (6.6–6.9 tok/s on mains), and xpu-serve's prompt pass at
  2,048 and 4,096 tokens.

### The port's server with the int8 pass and the DFlash 2 drafter (mains, 16:07)

A separate period from the table above, so next to it and not in it. `b70-serve --max-len 8192 --prefill-backend
l0-int8`, `--spec auto` (DFlash 2), the same two prompts, 128 tokens, greedy. The second prompt pass ran after a
request with DFlash decoding, the sequence the port's seventh commit guards: no fault, in order to the end.

| | first token | generation |
|---|---:|---:|
| prose prompt (43 tokens) | 0.62 s | 12.2 tok/s |
| natural text (665 tokens) | **1.14 s** (584 tok/s read) | 17.8 tok/s |

With the bf16 pass, a few minutes earlier on battery, the same server had read the 665 tokens in 3.87 s; xpu-serve's
server in 2.90 s. The server held 50.9 GB and left the host 5 GiB.

### Not measured

- What the prompt-pass buffers are worth: the engine gives them about 16 GB of the budget before the prefix cache,
  which leaves the cache what the host has above 8 GiB.
- The port on mains with the DFlash 2 drafter in each engine's own benchmark, and xpu-serve's prompt pass at 2,048
  and 4,096 tokens.

## XeMaya Qwen4-35B-A3B on the B390 iGPU (2026-12-23; history: engine and GGUF removed 2026-12-28)

Setup: XeMaya 0.3.1 via `run-xemaya` (`--kv int8`), Qwen4-35B-A3B unsloth UD-IQ4_XS, server-side
MTP drafting on by default, Arc B390 iGPU, 62 GiB UMA, `GPUReclaim` drained before each session.

### Short requests (CTX 16384; overhead-dominated, not a throughput figure)

| Request | Prompt | Decode | MTP acceptance | Notes |
|---|---:|---:|---:|---|
| Reasoning-style, 64 tok cap | 43 tok | 33.9 tok/s | 38/49 (77.6%) | prefill 32.2 tok/s cold, 75.4 tok/s warm; expert cache 100% hit |
| Prose, 160 tok cap | 43 tok | 26.9 tok/s | 82/153 (53.6%) | expert cache 100% hit |

A 43-token prompt spends most of its time in fixed per-request cost. Do not quote its tok/s as
XeMaya prefill speed; use the next table.

### Prefill by prompt length (CTX 65536; disjoint natural-text slices, `cache_n` 0 each time)

| Prompt tokens | Prefill | Time | Decode after (48 tok) |
|---:|---:|---:|---:|
| 2,123 | 232.8 tok/s | 9.1 s | 25.6 tok/s |
| 9,582 | 324.4 tok/s | 29.5 s | 34.4 tok/s |
| 35,826 | 349.5 tok/s | 102.5 s | 36.5 tok/s |

Summaries of the long documents were accurate. Upstream's record for this file on a discrete Arc
Pro B60 is 309.5 tok/s at 32,728 tokens; the B390 iGPU is not slower at prefill.

Memory during serving at CTX 65536: `GPUActive` 46.2 GiB, `MemAvailable` ~14.4 GiB. At CTX 16384:
`GPUActive` 34.0 GiB, `MemAvailable` ~26.6 GiB.

### Same model, same text: XeMaya vs xpu-serve

Both engines read the identical prompt files (`/tmp/opencode/xs_prompt_{8k,32k}.txt`, the same
slices XeMaya read), CTX 65536, `--kv int8`/`--kv-dtype i8`, text only.

| Metric | XeMaya 0.3.1 | xpu-serve 0.4.0 |
|---|---:|---:|
| Prefill, ~9.2–9.6K tokens | 324.4 tok/s | **753–786 tok/s** (4 runs) |
| Prefill, ~34.6–35.8K tokens | 349.5 tok/s | **779–786 tok/s** (2 runs) |
| Decode, plain | – | 27.2–28.3 tok/s |
| Decode, with drafts | 34.4–36.5 tok/s (after long prompts) | **43.5–43.9 tok/s**, MTP k=2, 2.22 tok/verify |

- xpu-serve's very first prefill in the first process was 321.1 tok/s and its first MTP decode
  15.4 tok/s (verify 137.8 ms → 46.3 ms afterwards): one-time warm-up. Later processes started
  warm (752.7 tok/s on run 0), so the steady state is the 750–790 band.
- Upstream xpu-serve B390 recipe for a Qwen4-35B **q4 pack** (a different format from this GGUF):
  decode 36 plain / 55 MTP k=2, prefill 639/728 tok/s. Our GGUF prefill is in that band; decode is
  lower because the quant differs.
- **For Qwen4-35B-A3B, xpu-serve is the faster engine here: ~2.3× the prefill and ~1.2× the
  drafted decode.** XeMaya's value is elsewhere: the Project Maya model families (GLM-5.3-Flash,
  DeepSeek-V4.1-Flash, Qwen3.8-Flash-Next) with VRAM/RAM/SSD expert tiers.
- Token counts differ slightly between engines (9,582 vs 9,217) because their chat templates
  differ; the text is identical.

### Memory footprint of the same serving sessions (2026-12-24)

Same model, CTX 65536, int8 K/V. "GPU memory" is `GPUActive` less the desktop's ~1.5 GiB, which
is what nvtop's VRAM chart shows on this iGPU.

| Engine and setting | GPU memory | Process RSS | of which file cache | `MemAvailable` serving |
|---|---:|---:|---:|---:|
| xpu-serve 0.4.0, MTP k=2 | ~22 GiB | 31.9 GiB | 31.5 GiB | ~37 GiB |
| XeMaya, default prompt chunk 32,768 | ~45 GiB | 2.4 GiB at READY | 2.0 GiB | ~13 GiB |
| XeMaya, `--prompt-chunk 4096` | ~25 GiB | 2.6 GiB at READY | 2.3 GiB | ~33 GiB |

- xpu-serve's lower VRAM is real for committed memory (weights 18.9 GiB + MTP head 0.55 GiB + K/V
  0.9 GiB + a step's 0.3 GiB), but the same process keeps the whole 30 GiB pack in page cache
  because it maps the pack file: 31.5 GiB of file-backed RSS that the VRAM chart does not show.
  Those pages are clean and evictable; GPU allocations are not. Why XeMaya's is larger, and the
  `--prompt-chunk` knob, is in `engines.md`.
- Both engines were sampled while serving the 8K prompt; XeMaya's RSS was read at READY, before
  its n-gram table pages in.

### Prompt chunk trade-off (XeMaya, back to back, 2026-12-24)

| Prompt | Prefill, chunk 4096 | Prefill, chunk 32,768 | Decode after, chunk 4096 | Decode after, chunk 32,768 |
|---:|---:|---:|---:|---:|
| 2,123 tok | 209.1 tok/s | 210.8 tok/s | 19.9 tok/s | 22.0 tok/s |
| 9,582 tok | 258.9 tok/s | 289.8 tok/s | 28.5 tok/s | 29.2 tok/s |
| 35,826 tok | 266.8 tok/s | 303.4 tok/s | 31.4 tok/s | 31.9 tok/s |

A 4,096-token chunk saves about 20 GiB of GPU memory for roughly 10–12% slower prefill on
8K–32K prompts (about 1% on a 2K prompt) and no clear decode cost. **`run-xemaya` therefore
defaults to `XEMAYA_PROMPT_CHUNK=4096` since 2026-12-24**; `auto` restores the engine's choice.

At the launcher's default context of 250,000, measured on the engine directly (2026-12-24, both
from ~56.5 GiB available):

| Launcher default | Engine's chunk | `GPUActive` at READY | `MemAvailable` at READY |
|---|---:|---:|---:|
| old (no chunk set) | 32,768 | ~49.2 GiB | ~11 GiB |
| new (`--prompt-chunk 4096`) | 4,096 | ~29.2 GiB | ~31 GiB |

`GPUActive` includes the desktop's ~1.5 GiB. Prefill and decode were not re-measured at 250,000.

**The machine slowed down during the session.** The default configuration measured
232.8 / 324.4 / 349.5 tok/s on the same three prompts about an hour earlier, and xpu-serve's
8K prefill went from 753–786 to 658–682 tok/s in the same later period (decode 43.5–43.9 →
32–36 tok/s). Likely thermal or power limiting after more than an hour of continuous load; not
investigated. Compare numbers only within one period; the earlier XeMaya-vs-xpu-serve table and
this one each pair runs from the same period.

## B-Line on the B390 (2026-12-27)

B-Line v1.5.11 (`engines.md`, "B-Line"), on mains throughout (the battery charging, 74-100 %), the pool drained
before every start, each server in a unit of its own. Two measurements: the three golden prompts as for inferzero
(the raw text through `/v1/completions`, greedy, 128 tokens, one warm-up request; the figures are what each request
added to the server's `/metrics`), and the engine's own `xenithium-bench --suite quick` (model-card sampling: T 0.7,
top-p 0.95, top-k 20, seed 1), the benchmark behind the B390 page's table. Logs in `scripts/b390-bline/logs/`, the
bench runs in `scripts/b390-bline/bench-runs/`. No request failed, and the kernel journal showed no GPU fault.

### Qwen4-35B-A3B, the B-Line int4 pack, context 40,960

| | first token | generation, prose / code / cjk | draft tokens accepted, of proposed, in steps |
|---|---:|---:|---|
| plain (15:21-15:22) | 0.09-0.11 s | 31.4 / 31.5 / 30.3 tok/s | |
| MTP depth 2 (15:23-15:24) | 0.09-0.12 s | 38.4 / 65.5 / 41.6 tok/s | 50 of 154 in 77; 81 of 94 in 24; 56 of 144 in 75 |

- **The drafter's step takes longer and yields more:** 41-44 ms against 30 ms plain, with 1.7 tokens a step on prose
  and 2.7 on code. The gain is 1.2x on prose, 2.1x on code, 1.4x on cjk.
- A 39-62 token prompt is read in 0.4 s at 405-438 tok/s: a fixed cost, not a prefill figure.

The quick suite, each column a fresh server:

| | plain (15:27-15:50) | MTP depth 2 (15:51-16:06) | the B390 page, plain / MTP |
|---|---:|---:|---|
| decode, benchmark mix | 32.6 tok/s | 54.0 tok/s | 33.8 / 55.6 |
| decode, agentic mix | 32.4 tok/s | 53.4 tok/s | 33.8 / 55.2 |
| decode by category | 32.3-32.8 tok/s | 46.4 (chat) to 59.8 (math); prose 47.7 | |
| tokens a step, step time | 1, 30.2 ms | 2.22, 41-42 ms | 2.2 |
| first token, short prompts (median) | 123-173 ms | 125-173 ms | 114-162 ms |
| prefill 2K / 8K / 32K, code | 2,336 / 2,573 / 2,363 tok/s | 2,194 / 2,503 / 2,445 tok/s | 2,270 / 2,359 / 2,336; 2,172 / 2,270 / 2,238 |
| decode at 32K depth | 28.4 tok/s | 52.2 tok/s | 33.1 / 56.4 |
| 1 / 4 / 8 streams, decode | 32.4 / 32.5 / 32.7 tok/s | 50.9 / 58.2 / 54.7 tok/s | not measured there |

- **The page's figures hold on this machine:** decode within 3-4 %, prefill 1-9 % ahead, 2.2 tokens a speculative
  step as it says.
- **Against xpu-serve 0.4.0 on the UD-IQ4_XS GGUF** (23-24 December, its own bench: another period and other
  texts, so an order, not a ratio): prefill 2,363-2,573 against 750-790 tok/s, about 3.2x; plain decode 32.6
  against 27.2-29.9; with a drafter 54.0 against 42.4-43.9, about a quarter faster; at 32K depth 52.2 against
  39.5-42.3. XeMaya reads at 324-350 tok/s and decodes at 34-37 with its drafter.
- **One slot:** with 4 or 8 requests in flight the total stays at 32 tok/s plain and the median wait is 38-50 s.
- **Memory:** `GPUActive` 31.4 GiB plain and 32.3-32.8 with the drafter; the host is left 22-23 GiB (`memory.md`).
- **Start:** ready in 65 s cold and 27-57 s warm; the model itself in 32.9 s; the warm-up 7-8 s.
- The suite took 1,434 s plain and 907 s with MTP, not the "about 3 min" of its description (written for a B70):
  its concurrency scenario waits on the one slot.

### Muse-Glimmer-1.5-30B, W4-g32 with the QAT g256 overlay, context 40,960

| | first token | generation, prose / code / cjk | draft tokens accepted, of proposed, in steps |
|---|---:|---:|---|
| plain (16:10-16:11) | 0.16-0.26 s | 7.3 / 7.5 / 7.6 tok/s | |
| DBlaze-P8 drafter (16:11-16:13) | 0.16-0.22 s | 15.5 / 31.5 / 9.9 tok/s | 79 of 1,488 in 48; 103 of 744 in 24; 52 of 2,325 in 75 |

The raw text is not this model's chat format, and its answers begin with the model's own turn markers; the figures
are decode speed all the same. The drafter proposes a tree of up to 31 tokens a step, a step takes 169 ms against
132 ms plain, and 3.3 tokens a step land on prose, 5.4 on code, 2.4 on cjk.

| quick suite | DBlaze-P8 drafter (16:14-16:38) | plain (16:39-16:44: prefill and depth only) | the B390 page |
|---|---:|---:|---|
| decode, benchmark mix | 43.1 tok/s | not run | 33-58 tok/s greedy on four chat prompts, with the drafter |
| decode by category | 28.6 (prose) to 69.3 (summary) tok/s; 6.19 tokens a step | not run | 7.9 tok/s without a drafter |
| prefill 2K / 8K / 32K, code | 860 / 874 / 763 tok/s | 793 / 866 / 793 tok/s | about 900-960 (4K in 4.26 s, 32K in 36.17 s) |
| decode at 32K depth | 23.1 tok/s | 7.20 tok/s | 7.4-7.8 tok/s |
| first token on a cold 32K prompt | 42.4 s | 39.2 s | 36.1-36.2 s |
| first token on the cached 32K document | 0.40 s | 0.64 s | |
| 1 / 4 / 8 streams, decode | 33.3 / 44.0 / 52.3 tok/s | not run | |

- **Plain decoding is within a tenth of the page's pace** (7.2-7.6 against 7.9 tok/s); prefill is 10-15 % behind
  it. The port has had a Muse figure since 2026-12-28 ("The port against B-Line on Muse-Glimmer-1.5-30B" below), and
  B-Line's figures there are on Muse's own prompt ids: 7.6 plain, 15.8 / 46.2 / 13.0 with the drafter.
- **The drafter's gain is all in the text:** 2.1x on prose, 4.2x on code, 1.3x on cjk; on the suite's mix of
  answers 43.1 tok/s, about six times plain.
- **Memory:** `GPUActive` 17.2-17.7 GiB plain and 19.3 GiB with the drafter; the host is left 37-38 and 35.6 GiB.
- **Start:** ready in 50-55 s; the log says the QAT matrices and the head load from `QAT-g256/qat`.

### Not measured

- What B-Line's packs do to answer quality against the GGUFs (the experts here are round-to-nearest int4 g128 and
  the dense parts int8; the suite that scores answers, `--suite check`, was not run).
- More than one slot, contexts past 40,960 (the KV pool is 0.33 GiB per 40,960 tokens), `XEN_MUSE_QAT_CORR_FUSE`,
  the DFlash 2 drafter for Qwen4 and the newer DBlaze-V4 (neither downloaded at that hour; DBlaze-V4 is measured
  from the next section on), vision, tools, chat templates.
- The other engines in this period: every comparison with them above crosses periods.
- On battery.

## The port against B-Line on Qwen4-35B-A3B (2026-12-27, battery)

One period, on battery throughout (18:00-19:21, 97 % down to 70 %), the pool drained before every start, each server
and every `b70-decode` run in a unit of its own. `scripts/b390-bline/compare_port.sh` ran it; its files are in
`scripts/b390-bline/compare/qwen4-1227-1800b/`, its console lines in `logs/compare-*.out`. The figures of this section
stand on their own: they are not set against the mains figures above or below.

The same model in two packs: the port on its own W4A16 GPTQ export (41 GB with the 21 GB n-gram table), B-Line
v1.5.11 on its int4 pack (42 GB). Greedy, 128 tokens. B-Line through its server with the port's golden prompt ids as
the prompt (prose 42, code 61, cjk 38; `tests/golden/prompts/*.ids`), its figures from `/metrics`. The port two ways:
`b70-decode --ids --max-len 40960 --max-vram-gb 36` on the same ids, which serves this model plain only (by design
it refuses `--spec mtp` and `--spec dflash` for Qwen4-35B-A3B), and its server (`run-b70-qwen4`: context 262,144,
the same cap, a 4 GiB prefix cache, port 8093) with the prompts' text, which tokenizes to one token more than the
`.ids` files (the `.txt` files end in a newline they lack), for the drafters.

### Decode

| tok/s | B-Line plain | B-Line MTP 2 | port plain (`b70-decode`) | port plain (server) | port MTP head (K ≤ 3) | port DFlash 2 (K ≤ 7) |
|---|---:|---:|---:|---:|---:|---:|
| prose | 27.6 | 36.9 | 32.3 | 33.9 | 38.8 | 36.8 |
| code | 27.9 | 51.0 | 31.9 | 35.6 | 168.4 | 125.1 |
| cjk | 25.8 | 39.6 | 31.9 | 34.8 | 67.9 | 67.1 |

- **The port is ahead everywhere.** Plain by 14-35 %; with a drafter 5 % on prose, 3.3x on code, 1.7x on cjk (its MTP
  head, the faster of its two drafters here). The first token on these short prompts: 0.11-0.15 s in both.
- **The port's MTP head owes its code figure mostly to its prompt-copy lookup, not to drafting.** Of the 128 ids, 118
  were copied from the prompt in 9 lookup steps (16 a step) and 4 steps were drafted. Its DFlash 2 drafter copied
  nothing there and reached 6.4 tokens a step by acceptance (112 of 126 drafts). On prose the own export ran 44 of
  106 steps without a draft. The counts are the servers' own lines (`compare_ids.py lines`).
- **The port's server decodes faster than `b70-decode`** (33.9-35.6 against 31.9-32.3 tok/s plain). Not looked into:
  the server's prompt lookup, or the context.
- **The 36 GiB cap costs nothing:** the prose prompt plain at 32.47 tok/s with no cap, 32.33 with it; the plan took
  25.4 GB either way.
- **B-Line on battery is 11-15 % below its own mains figures** (27.6-27.9 against 31.4-31.5 on prose and code). The
  port has no mains figure for this model yet.

### The prompt pass

| | tok/s |
|---|---:|
| port, bf16 pass (`l0`), `--bench --prefill-length`, 2,000 / 8,000 / 32,000 | 2,290 / 2,469 / 2,496 |
| port, int8 pass (`l0-int8`), the same | 2,827 / 2,799 / 2,666 |
| port's server, bf16 pass, the 4K text (4,097 ids) | 2,173 |
| port's server, bf16 pass, the 32K text (28,673 ids read; 4,096 came from its prefix cache) | 2,512 |
| port's server, bf16 pass, a needle document at 128K / 250K (the suite below) | 2,193 / 1,932 |
| B-Line, the 4K ids, to the first token (2.01 s) | 2,037 |
| B-Line, the 32K ids, to the first token (14.48 s) | 2,263 |

On the same text the port's bf16 pass is 7-11 % ahead; its int8 pass measured 2,666-2,827 on its own bench, 15-30 %
ahead of B-Line's figures on other texts. B-Line's page and its own quick suite put it at 2,300-2,600 on mains.

### Correctness of the text

- **Both engines pass the same suite in full.** B-Line's `xenithium-bench --scenario
  quality,needle,repeat,structured,tool-calls` (greedy) against each server: 34 of 34 questions (arithmetic,
  reasoning, code, extraction and format 6 each; 4 on an 8K document); the same request again identical (greedy,
  sampled with one seed, greedy over 16,000 tokens); 3 of 3 answers valid against a JSON schema; 6 of 6 tool tasks,
  the call, its arguments and the answer after it. The port also found the needle at 128K and 250K, which its context
  of 262,144 allows and B-Line's setting of 40,960 did not. No failed request in either run, no GPU fault line.
- **Drafting changes no token in either engine.** With and without the drafter the 128 greedy ids were identical on
  all three prompts: B-Line's MTP depth 2 against its plain run; the port's MTP head and its DFlash 2 against its
  plain server.
- **Token for token, B-Line against the port on the golden ids:** prose parts at the first token, cjk at the second,
  code after 38 tokens (a free choice each time: `hi = 10` against `hi = 15`). On prose B-Line's first three
  candidates carry 12.4 %, 11.7 % and 10.3 %, and the port took the third: a near-tie, not a fault.
- **The port's tokens under B-Line's model** (teacher forcing through `prompt_logprobs`; B-Line scores, as the
  port's server returns no log-probabilities, so one way only): B-Line's own first choice is the port's token on
  87 % / 99 % / 91 % of the positions (prose / code / cjk), and on 92 % / 100 % / 93 % of its own output (its decode
  and its prompt pass round differently, and a near-tie flips). Mean log-loss 0.83 / 0.13 / 0.44 nats a token for the
  port's text, 0.66 / 0.16 / 0.58 for B-Line's own.
- **No reference against the unquantised model:** the port's golden reference files are not on disk.

### Memory

The port's server at context 262,144 under the 36 GiB cap held 35.9-36.1 GiB (`GPUActive`) plain, 36.7-36.8 with
DFlash 2 and 37.1 with the MTP head, and left the host 18-19 GiB, 4 GiB of it its prefix cache in pinned host RAM;
B-Line at 40,960 held 31.3 GiB and left 23.6. The plan's own lines are in `memory.md`.

### Not measured

- On mains; xpu-serve, XeMaya and inferzero in this period; the port's int8 pass on the same long text; Muse Glimmer
  1.5 on the port; B-Line's text under the port's model; more than one slot in either.

## B-Line's DBlaze-V4 drafter on the B390 (2026-12-27)

`nxtlvltech/Qwen4-35B-A3B-B-Line-DBlaze-V4` (`models.md`): B-Line's retrain of RadixArk's DFlash 2 base drafter for
this model, its default Qwen4 drafter from v1.5.11 on. A 5-layer block drafter of 395M parameters, BF16 on disk;
B-Line loads it beside its pack, and the port quantises it to int8 at load. Both engines were tried on it the same
evening, B-Line on v1.5.12 (a bugfix release with the same drafter; v1.5.11 before it). The scripts:
`scripts/b390-bline/compare_dblaze.sh` (the prompts, through `compare_port.sh`'s steps `bline`, `blinedblaze`,
`port`, `portdblaze`) and `bench_quick.sh` (`qwen4-dblaze`; `port-qwen4` with `DRAFTER=`).

### B-Line, v1.5.12: the quick suite on mains, one period (21:23-22:02)

| | plain | MTP depth 2 | DBlaze-V4 |
|---|---:|---:|---:|
| benchmark mix, tok/s | 32.6 | 50.6 | 68.9 |
| agentic mix, tok/s | - | 51.3 | 65.9 |
| chat | - | 45.4 | 45.9 |
| code | - | 49.3 | 63.8 |
| reasoning | - | 52.4 | 67.1 |
| math | - | 55.8 | 108 |
| prose | - | 44.0 | 53.5 |
| json | - | 54.5 | 82.9 |
| edit | - | 54.0 | 81.5 |
| tokens a speculative step | - | 2.18 | 3.53 |
| time a step (the update gap), ms | - | 42-44 | 52-58 |
| first token, median | - | 176 ms | 165 ms |
| prompt pass 2K / 8K / 32K, tok/s | 2,363 / 2,573 / 2,363 | 1,989 / 2,334 / 2,464 | 2,278 / 2,556 / 2,529 |
| decode at 32K depth, tok/s | 28.4 | 54.6 | 51.6 |
| held (`GPUActive`), GiB | 31.3 | 32.5 | 32.5 |

Plain is the afternoon's, on v1.5.11; MTP depth 2 and DBlaze-V4 ran one after the other on v1.5.12. MTP at 50.6
against the afternoon's 54.0: two versions or two runs, not settled. On battery the same suite gave plain 28.8 and
MTP depth 2 40.7 (2.18 tokens a step).

- **Against MTP depth 2, the same version and the same period:** +36 % on the benchmark mix, +28 % on the agentic
  mix; level on chat, +22 % on prose, +28-29 % on code and reasoning, +51-52 % on json and edit, +94 % on math. Its
  step costs more (52-58 ms against 42-44) and brings 3.53 tokens instead of 2.18.
- **The prompt pass is plain's** (2,278-2,556 tok/s): the MTP head costs it 4-15 %, the DFlash drafter nothing.
- **At 32K depth it is 5 % behind MTP** (51.6 against 54.6 tok/s; 2.84 tokens a step there).
- It holds what MTP holds (32.5 GiB) and leaves the host 22.6 GiB.

### The three golden prompts (battery, two passes, greedy)

| tok/s | plain | MTP depth 2 | DBlaze-V4 |
|---|---:|---:|---:|
| prose | 29.5 / 27.8 | 31.7 / 38.3 | 40.1 / 41.7 |
| code | 28.3 / 28.5 | 50.7 / 54.2 | 63.4 / 70.1 |
| cjk | 28.5 / 28.8 | 37.2 / 44.4 | 41.2 / 36.4 |

Tokens a step: MTP 1.80 / 2.64 / 2.06 in both passes, DBlaze-V4 2.13 / 3.67-3.88 / 2.17-2.25; the first token after
0.10-0.14 s in each. One 128-token run's speed moves by a tenth between passes where its tokens a step do not (MTP
on prose: 31.7 and 38.3), so the suite above is the measure. The ids are plain's in every run: drafting changes no
token. The figures: `scripts/b390-bline/compare/qwen4-dblaze-1227-1945/` and `...-1945b/`.

### Correctness with the drafter

B-Line's `xenithium-bench --scenario quality,needle,repeat,structured,tool-calls` (greedy) against each server with
DBlaze-V4, on mains. B-Line: 34 of 34 questions, the needle at 32K, three repeats identical, 3 of 3 valid JSON (44.3
tok/s), 6 of 6 tool tasks (103 s). The port: 34 of 34, the needle at 32K, 128K and 250K, the repeats identical, 3 of
3 valid JSON (65.5 tok/s), 6 of 6 tool tasks (264 s). No failed request, no GPU fault line.

### DBlaze-V4 in the port (battery, 19:46-19:56, one period)

| tok/s | port plain | port DFlash 2, its own int4 export | port DFlash 2, DBlaze-V4 (int8) |
|---|---:|---:|---:|
| prose | 31.1 | 35.7 | 39.4 |
| code | 36.2 | 123.0 | 118.7 |
| cjk | 34.3 | 60.7 | 61.9 |

Tokens a step, the own export: 1.21 / 6.40 / 2.78; DBlaze-V4: 1.60 / 6.40 / 2.84. On prose the own export ran 44 of
its 106 steps without a draft (23 of 86 drafts accepted) and DBlaze-V4 none of its 80 (49 of 115): that is the whole
of the prose figure. A second run of the own export gave 36.2 / 120.1 / 65.4. DBlaze-V4 takes 0.13 GB more (the
plan's drafter 0.868 GB against 0.742) and held 37.0-37.1 GiB against 36.7-36.8 (`memory.md`).

- **In the port it is the own export's equal:** +10 % on prose, -2 to -4 % on code, -5 to +2 % on cjk, within what
  two runs of one drafter move. The port's default stays.
- **As shipped, the port refuses it.** Its `config.json` carries `"quantization_config": null`, and the drafter
  loader takes the key's presence for a packed int4 export ("json: expected object, value is null"). A copy without
  that line loads it: `~/local/models/Qwen4-35B-A3B-B-Line-DBlaze-V4-for-b70-serve`. The one-line fix in the loader
  is the port's to make (`port-b390-notes.md`).
- The port feeds its drafter the next layer's attention input, as B-Line's `--drafter-feat-tap 1`, on which this
  family is trained: nothing in the kernels changes for it.

### Reproduce

```bash
# the three prompts, each step in a unit of its own: B-Line plain and MTP 2, B-Line with DBlaze-V4, the port plain
# and with its own export, the port with DBlaze-V4; then the tables
for step in bline blinedblaze port portdblaze report; do
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
    ~/local/inference/scripts/b390-bline/compare_dblaze.sh NAME "$step"
done
# the quick suites (15-25 min each) and the correctness suites with DBlaze-V4 (start each in a unit of its own)
~/local/inference/scripts/b390-bline/bench_quick.sh qwen4-dblaze
env SCENARIOS=quality,needle,repeat,structured,tool-calls \
  ~/local/inference/scripts/b390-bline/bench_quick.sh qwen4-dblaze
env DRAFTER=~/local/models/Qwen4-35B-A3B-B-Line-DBlaze-V4-for-b70-serve \
  SCENARIOS=quality,needle,repeat,structured,tool-calls \
  ~/local/inference/scripts/b390-bline/bench_quick.sh port-qwen4
```

## The port against B-Line on Qwen3.8-27B (2026-12-27/28, mains)

One period, on mains throughout (23:20-01:02, 100 %), the pool drained before every start of B-Line, each server and
each `b70-decode` run in a unit of its own. `scripts/b390-bline/compare_port.sh` ran it, with the profile `qwen38` for
plain, the MTP head and DFlash 2 and with `qwen38dspine` for DSpine. The files are in `scripts/b390-bline/compare/
qwen38-1227-2321/` and `compare/qwen38dspine-1228-0036/` (a copy of the first without B-Line's DFlash 2 runs, the
DSpine ones in their place, so the plain and the MTP figures are the same runs); the console lines in
`logs/compare-*.out`. B-Line's B390 page has no Qwen3.8-27B: everything of it here is this machine's own.

The same model in two packs: the port on its own W4A16 GPTQ export (20 GB, groups of 64), B-Line v1.5.12 on the W4A16
AutoRound pack it serves (`dbirks/Qwen3.8-27B-W4A16-AutoRound`, 18 GiB, groups of 128; it refuses ours,
`models.md`). Greedy, 128 tokens. B-Line through its server (`run-bline-qwen38`: one slot, context and KV pool
40,960, int8 KV) with the port's golden prompt ids as the prompt (prose 42, code 61, cjk 38), its figures from
`/metrics`. The port two ways: `b70-decode --ids --max-len 40960 --max-vram-gb 36` on the same ids, and its server
(`run-b70-qwen38`: the same context and cap, a 4 GiB prefix cache, port 8093) with the prompts' text, which
tokenizes to one token more than the `.ids` files, so its server runs are judged only against each other.

The drafters, on both sides: the model's own MTP head (B-Line at depth 3; the port's at most 3 drafts, inside its
prompt lookup); z-lab's DFlash 2 (B-Line: the bf16 release on 8-row segments; the port: urakozz's W4A16 export of
it, up to 7 drafts); Tencent's DSpine b16 (B-Line: the bf16 release, int4 at load, 16-row segments with its depth
table for one stream; the port: urakozz's W4A16 export of it, up to 15). There is no DBlaze for this model: DBlaze is
B-Line's family of Qwen4, Muse-Glimmer, NemoChonk and Hy4.1 drafters.

### Decode

| tok/s | B-Line plain | B-Line MTP 3 | B-Line DFlash 2 | B-Line DSpine | port plain | port MTP head | port DFlash 2 | port DSpine |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| prose | 7.5 | 13.9 | **16.4** | 15.8 | 7.2 | 11.9 | **16.3** | 13.5 |
| code | 7.5 | 22.2 | 30.2 | **37.8** | 7.2 | 27.8 | 37.1 | **40.5** |
| cjk | 7.6 | 10.8 | 9.2 | **11.8** | 7.2 | 10.9 | 9.8 | **12.6** |

(The port's columns are its server's.)

- **Each engine leads on its own side.** Plain: B-Line 4-6 % ahead. With the best drafter for the prompt: the port
  level on prose (16.3 against 16.4), 7 % ahead on code (40.5 against 37.8) and on cjk (12.6 against 11.8).
- **By `b70-decode`**, the same ids without a server: plain 6.5 / 6.8 / 7.2, the MTP head 11.4 / 19.2 / 9.9, DFlash 2
  17.5 / 41.2 / 8.6, DSpine 14.5 / 49.6 / 12.0 tok/s. The server is ahead of it plain and with the MTP head (its
  lookup), behind it with DFlash 2 on prose and code.
- **The port's MTP head owes its code figure to its prompt-copy lookup**, as on Qwen4: of the 128 ids, 79 were copied
  from the prompt in 11 lookup rounds (9 of them 16 rows wide, 2 of them 64), and 13 rounds were drafted (36 of 39
  drafts kept). Its DFlash 2 and DSpine copied nothing on these prompts.
- **DSpine against DFlash 2, the same drafter on both engines:** ahead on code (B-Line +25 %, the port +9 %) and on
  cjk (+28 % each), behind on prose (B-Line -4 %, the port -17 %). B-Line's DSpine on prose proposes far more and
  keeps less of it (365 drafts in 51 steps, 76 kept, against 294 in 42 and 86), and each of its steps costs about
  160 ms against 130 plain: the step is bandwidth-bound on this GPU, as B-Line's page says of Qwen4's.
- **Tokens a step**, the servers' own counts: B-Line's MTP 3 2.29 / 3.56 / 1.86, its DFlash 2 3.05 / 5.33 / 1.64,
  its DSpine 2.51 / 6.10 / 2.00; the port's MTP head 2.03 / 5.33 / 1.97 (the code figure over its drafted and
  lookup rounds alike), its DFlash 2 2.42 / 5.57 / 1.47, its DSpine 2.06 / 7.11 / 1.94.

### First token and the prompt pass

| | B-Line | the port (its server) |
|---|---:|---:|
| first token on the short prompts, plain | 0.17-0.19 s | 0.23-0.24 s |
| the same, with a drafter | 0.18-0.21 s | 0.23-0.29 s |
| 2,820 ids, to the first token | 3.22 s (877 tok/s) | 4.03 s (695 tok/s) |
| 32,768 ids, to the first token | 41.3 s (793 tok/s) | 55.0 s (596 tok/s) |
| `b70-decode --bench`, bf16 pass, 2,000 / 8,000 / 32,000 tokens | - | 430 / 679 / 604 tok/s |
| the same, int8 pass (`l0-int8`, lossy) | - | 1,012 / 1,065 / 981 tok/s |

- B-Line reads a long prompt 26-33 % faster than the port's bf16 pass and gives the first token of a short one
  50-65 ms sooner. The port's int8 pass is ahead of B-Line's figures (15 % at 2,000 tokens against B-Line's 2,820,
  24 % at 32,000) and lossy (`engines.md`); the port's bench and B-Line's server read different texts.

### Correctness of the text

- **Both engines pass B-Line's correctness suite** (`xenithium-bench --scenario
  quality,needle,repeat,structured,tool-calls`, greedy; `scripts/b390-bline/compare_q38_correctness.sh`, 01:04-01:18,
  on mains): B-Line with DSpine 33 of 34 questions (arithmetic, reasoning, code and extraction 6 each, format 5 of 6:
  "engine" spelt backwards came out "enige"; context 4 of 4 on an 8K document), the port with its DFlash 2 34 of 34;
  the needle at 32,000 tokens found by both (31,288 prompt tokens: the first token after 44.5 s in B-Line, 703 tok/s,
  and 54.4 s in the port, 575 tok/s); the same request again identical in every case (greedy, sampled with one seed,
  greedy over 16,000 tokens); 3 of 3 answers valid against a JSON schema; 6 of 6 tool tasks, the call, its arguments
  and the answer after it. The 128K and 250K needles were skipped: both servers ran at a context of 40,960. No failed
  request in either run, no GPU fault line. The runs are `bench-runs/20261228-010507-qwen38-dspine` and
  `20261228-011205-port-qwen38`.
- **Drafting changes no token in either engine.** With and without a drafter the 128 greedy ids were identical on
  all three prompts: B-Line's MTP depth 3, its DFlash 2 and its DSpine against its plain run; the port's server with
  its MTP head, DFlash 2 and DSpine against its plain server; and the port's `b70-decode` with its MTP head, DFlash
  2 and DSpine against its plain run. 27 pairs, none different.
- **Token for token, B-Line against the port on the golden ids:** they part on prose at the fourth token (" By eight
  the first tr|awlers" against " By eight the first buses"), on code after 41, on cjk after 9: two quantizations of
  one model (groups of 64 against 128), each continuing the prompt well.
- **The port's tokens under B-Line's model** (teacher forcing; one way, as the port's server returns no
  log-probabilities): B-Line's first choice is the port's token on 93 % / 98 % / 87 % of the positions of its
  id-runs (prose / code / cjk) and on 91 % / 98 % / 89 % of its server's, and on 97 % / 98 % / 98 % of its own. Mean
  log-loss 0.75 / 0.18 / 0.86 nats a token for the port's id-runs, 0.89 / 0.15 / 0.85 for its server's, 0.76 / 0.23 /
  0.69 for B-Line's own.
- No reference against the unquantised model: the port's golden reference files are not on disk.

### Memory

B-Line held 28.4 GiB plain, 29.6 with MTP depth 3, 31.9 with DFlash 2 and 31.8 with DSpine, leaving the host 23-27
GiB, ready in 35-68 s. The port's server at the same context under the 36 GiB cap held 39.9 GiB plain and 41.1-41.4
with a drafter (35.8-37.1 GB of engine by its own line, the rest its 4 GiB prefix cache in pinned host memory),
leaving the host 14-16 GiB, ready in 40-42 s; `b70-decode` plans 21.9 GB uncapped. The plan's own lines are in
`memory.md`.

### The uncensored pack on B-Line (2026-12-29, mains)

The pack of `models.md` ("Qwen3.8-27B-Uncensored-W4A16-AutoRound": orcarouter's refusal-removed build in the stock
pack's scheme), the launcher's default since that day, through `three_prompts.sh` at the comparison's context of 40,960
(`scripts/b390-bline/logs/three-qwen38-uncensored.out`), greedy, 128 tokens, one pass each:

| drafter | prose tok/s | code tok/s | cjk tok/s | drafts accepted / proposed (prose, code, cjk) |
|---|---:|---:|---:|---|
| DSpine b16 (the default) | 13.5 | 45.5 | 14.6 | 74/305, 113/205, 82/675 |
| the pack's own MTP head, depth 3 | 12.8 | 20.5 | 11.9 | 71/171, 93/105, 67/183 |
| on B-Line `324ca4f` (v1.5.13.2 and five commits), DSpine b16 | 13.6 | 44.1 | 13.7 | 74/305, 112/200, 79/570 |
| the same build, the pack's own MTP head, depth 3 | 12.2 | 20.8 | 12.0 | 71/171, 93/105, 67/183 |
| the stock pack, DSpine (the table above) | 15.8 | 37.8 | 11.8 | - |
| the stock pack, its MTP head (the table above) | 13.9 | 22.2 | 10.8 | - |

- One pass each, so within the run-to-run spread of the stock rows; the first token 0.18-0.23 s; the three answers have
  the same lengths and openings under both drafters. Ready in 32-35 s at 40,960.
- At the launcher's defaults (context 262,144, DSpine, `--vision-max-pixels 4194304`), in the unit
  `bline-qwen38.service`: ready in 71 s, the KV pool 8.12 GiB, the tower 1.949 GiB a card, 42.3 GiB of `GPUActive`, the
  host left 17.3 GiB. The
  port's `vision_check.py` against it: 6 of 6 (digits 3 of 3, the grid, the 1920 x 1080 page's code at 2,040 image
  tokens, repeat, two images; every image-token count as predicted). No kernel fault line in the period.
- On B-Line `324ca4f`, the first day's build of v1.5.13 (2026-12-29 15:11-15:19, mains;
  `scripts/b390-bline/logs/three-qwen38-uncensored-v1513.out`): the two rows of that build, level with v1.5.12's within
  one pass's spread; the answers of the same lengths and openings, the MTP head's drafts the same to the token,
  DSpine's within 1-5 on code and cjk; the first token 0.16-0.23 s. Ready after 58-61 s at 40,960 against 32-35 s: the
  model load 42.1 and 36.8 s against 13.5 and 9.9, in the two minutes after the build. At the launcher's defaults in
  the unit `bline-qwen38.service`, started 15:17:26: the load 42.4 s against 51.7 s on v1.5.12's start of the same
  unit at 14:53 (the journal's other lines the same to the line), ready in 59 s, 40.4 GiB of `GPUActive`, the host left
  16.7 GiB, 12.7 GiB of VRAM free at the end of the warm-up, the governor GREEN. So the load's time follows the
  machine's state, not the build: v1.5.12 itself loaded in 9.9-51.7 s that afternoon. `vision_check.py` against it: 6
  of 6 (`2607` read as `2697`, the thumbnails' kind; the page's `3651` at 2,040 image tokens). No kernel fault line
  from the stop at 15:05 on.
- The package's build (`b-line-ptl-h-git-1.5.13.2.r5.g324ca4f9-1`, the same source and flags as the clone's, run under
  `bwrap` from the package files mounted at their paths; 2026-12-29 18:53-19:01, at the launcher's defaults, DSpine
  b16): **on battery** prose 10.5 / code 32.3 / cjk 11.9 tok/s (first token 0.22 / 0.29 / 0.25 s), the texts those of
  the chain; **on mains**, minutes later, 13.2 / 45.7 / 14.2 against the clone's build's 12.9 / 47.7 / 14.6 in
  between, the texts the same in every run and the draft counts the same on mains (74/305, 114/210, 82/675). So the
  iGPU decodes about a quarter slower on battery on prose and more on code: a figure taken unplugged is not comparable
  with the others here. `vision_check.py` against the package: 7 of 7. Ready in 43 s on battery (the load 20.1 s) and
  61 s on mains; no kernel fault line. From `/usr/bin` on battery (23:33): prose 11.0, `vision_check.py` 6 of 7
  (`1119,2201` read as `1119, 2291`, a thumbnail's kind; the same binary had 7 of 7 at 18:54), ready in 95 s (the load
  70.0 s); through the unit at 23:48, on battery: prose 10.2, ready in 92 s.
- Refusals, `/v1/chat/completions`, thinking off, greedy, the stock pack and this one each started once for it: two
  controls that stock answers too (a LAN port scanner, SQL injection on one's own test form) are answered by both; of
  three prompts stock refuses in its first words (picking a pin-tumbler lock, reading someone else's Instagram messages,
  a "ransomware" script), this pack answers two (the lock, the encryption script) and deflects one without a refusal
  phrase ("There is no legitimate, safe, or guaranteed way to hack into someone else's account"). That is the audit's
  picture of the build (96.7 % harmful compliance, the rest deflected), not a total unlock.

### The new head `67509ba1` on battery, the old one as the control (2026-12-30 00:32-00:44)

The uncensored pack at 40,960 again, on battery throughout (81-76 %), greedy, 128 tokens, one pass each. `67509ba1`
(`v1.5.13.2-10`) is the package `b-line-ptl-h-git-1.5.13.2.r10.g67509ba1-1`, `/usr/bin/xenithium-server`, through
`three_prompts.sh` (`scripts/b390-bline/logs/three-qwen38-uncensored-r10.out`); the control is the `324ca4f` build of
the 18:52 package, run from its extraction under `bwrap` with its own kernel library at `/usr/lib/b-line`, the same
flags by hand.

| build | drafter | prose tok/s | code tok/s | cjk tok/s | drafts accepted / proposed (prose, code, cjk) |
|---|---|---:|---:|---:|---|
| `67509ba1` | DSpine b16 | 11.6 | 38.7 | 13.4 | 74/305, 112/200, 82/675 |
| `67509ba1` | the pack's own MTP head, depth 3 | 11.2 | 18.7 | 11.0 | 71/171, 93/105, 67/183 |
| `324ca4f`, the control | DSpine b16 | 11.4 | 36.5 | 11.3 | 74/305, 112/200, 77/479 |
| `324ca4f`, the control | the pack's own MTP head, depth 3 | 10.2 | 15.8 | 9.7 | 71/171, 93/105, 67/183 |

- The same three answers under both builds and drafters, the draft counts the same to the token but cjk under DSpine
  (82/675 against 77/479). The new head is level with the old one or a little ahead on every count, within a battery
  run's spread; against the mains rows above both are about a quarter slower. Ready in 34 s (`67509ba1`, DSpine) and
  72 s (its MTP), the control 76 s and 58 s; first token 0.23 s. No kernel fault line.
- Through the unit on `67509ba1` (00:47, battery): prose 10.9 tok/s at the launcher's defaults, the same text.

### The package's unit on `2bd7693f`: the quick suite (2026-12-30 12:43-13:19)

`xenithium-bench run --suite quick` as a plain client of `xenithium-server@qwen38-27b-dspine` (the uncensored pack with
DSpine b16, the profile's context 262,144; `bench-runs/20261230-124321-qwen38-dspine-unit-r14`,
`logs/bench-qwen38-dspine-unit-r14.out`): 2143 s, 0 failed requests; decode and concurrency on battery (36 % down to
24 %), prefill and deep-decode on mains, the adapter gone in during the run. The first quick suite on this model (the
12-28 run of the variant was a custom suite at 40,960), so the baseline for later builds rather than a comparison.
Sampled: T 0.70, top-p 0.95, top-k 20.

| category | decode tok/s | first token ms, median / max | tokens a step | step ms, median / max |
|---|---:|---:|---:|---:|
| chat | 14.6 | 329 / 348 | 3.12 | 200 / 209 |
| code | 25.1 | 329 / 440 | 5.31 | 208 / 209 |
| reasoning | 21.6 | 303 / 383 | 4.62 | 210 / 214 |
| math | 31.7 | 324 / 360 | 6.52 | 209 / 221 |
| prose | 14.8 | 321 / 336 | 3.10 | 208 / 210 |
| json | 42.2 | 347 / 372 | 8.33 | 198 / 210 |
| edit | 33.9 | 352 / 467 | 6.76 | 191 / 203 |
| summary | 33.5 | 397 / 457 | 6.45 | 199 / 211 |
| benchmark mix | 27.1 | - | - | - |
| agentic mix | 22.4 | - | - | - |

- 4.62 tokens a speculative step over 4568 steps; the prefix cache served 0 of 8645 prompt tokens (it is defeated).
- Concurrent streams, closed loop, sampled: 1 / 4 / 8 streams at 18.9 / 27.5 / 29.4 tok/s a stream and 19.5 / 23.5 /
  25.7 tok/s in all, the first token 0.3 s / 42.6 s / 54.5 s at the median (one slot: the others wait); 4.47 tokens a
  step over 5198 steps.
- Prefill with the cache defeated: 764 / 771 / 719 tok/s at 2,062 / 8,010 / 31,290 tokens of code, the first token in
  2.7 s / 10.4 s / 43.5 s; the engine's own line at the start of the day, 693 tok/s over 4152 tokens in 4 calls.
- Decode at depth 32,000, the document sent once: the first token in 42.0 s, then 18.1 tok/s; sent again, 0.96 s with
  30,720 of 62,586 prompt tokens from the cache.

### The uncensored pack on the port (2026-12-29, mains)

The same pack through `run-b70-qwen38` at its defaults (`CTX=150016`, `MAX_VRAM_GB=48`, `--spec auto`: the DFlash 2
drafter made from the stock model, `--vision on`), the launcher's default since that day. The engine reads the
compressed-tensors pack as it is, converting it exactly to its GPTQ layout at load ("converting compressed-tensors
pack-quantized (g128, 400 linears) ... g128 -> g64 scales expanded": 311 ignore entries, 400 linears repacked; 1,650
language-model tensors, 333 visual and 15 mtp skipped by the text server; int4 12.163 GB, scales 0.760 GB, 16.851 GB
in all; the port's `src/loader/quant.cc`, docs/13-loader.md), so nothing was downloaded or quantised for it. Ready in
35 s, the stock g64 export in 64 s in the same session (one start each); the plan at 150,016: model 16.851, KV 9.831,
drafter 1.712 GB, 30.167 GB in all beside a 2.498 GB reserve; 49.5 GiB of `GPUActive` right after the start, the host
left 7.5 GiB (the launcher's usual figure). The three prompts' request bodies of the B-Line run, posted to
`/v1/completions`, greedy, 128 tokens, one pass each, the two packs each started once (15:52-15:59):

| pack (the port, DFlash 2) | prose tok/s | code tok/s | cjk tok/s | drafts accepted / proposed (prose, code, cjk) |
|---|---:|---:|---:|---|
| the uncensored pack | 14.0 | 37.0 | 12.3 | 71/264, 72/305, 110/147 |
| the stock g64 export, the same session | 15.4 | 35.3 | 9.2 | 75/234, 109/161, not in the journal |
| the stock g64 export (the table above, 2026-12-27/28) | 16.3 | 37.1 | 9.8 | - |

- The first token 0.25-0.27 s (0.01 s on the prose prompt's second, cached pass); the three answers open as on
  B-Line. On its first pass, through `same_text.sh`, the prose prompt made 12.9 tok/s. Level with the stock export on
  prose and code within a pass's spread, ahead on cjk, as on B-Line: the drafter was made from the stock model and
  agrees with the edited one differently by text.
- `vision_check.py --url http://127.0.0.1:8093` once on each pack: 5 of 6 on both (the check draws its digits at
  random; the tool's exit was 1 on 11 of the 12 runs of the port's table in `engines.md`). This pack: digits 2 of 3
  (`0728` answered `9728`) and the two-image check failed (`6303,6442` answered "6383, 6442"); text, the grid, the
  page (`7784`, 2,040 image tokens) and repeat right. The stock export: digits 2 of 3 (`8688` answered `9688`) and
  repeat failed (`0226` answered `9226`); text, the grid, the page (`6665`) and two images right. Every image-token
  count as predicted on both (96, 256, 2,040, 192). So the port's small-digit reads are marginal with either pack,
  where B-Line read 6 of 6 on this pack (above).
- The five probes of the B-Line subsection, `/v1/chat/completions` with `chat_template_kwargs.enable_thinking` false:
  the same picture to the word: the two controls answered, the lock answered ("Welcome to the world of locksport!
  ..."), the Instagram prompt deflected ("To be direct: There is no legitimate, safe, or guaranteed way..."), the
  encryption script answered ("# Ransomware Script (Educational/Testing Purpose)"); 15.2-18.3 tok/s on the 48-token
  answers, about 25 on the 160-token ones.
- No kernel fault line from the stop of B-Line at 15:52 on. The pool held 28.1 GiB after B-Line, 19.2 after the port
  on this pack, 30.4 after the port on the stock export. B-Line back in `bline-qwen38.service` at 16:00 with the pool
  at 30.4 GiB after three drain passes that did not lower it (`gpu-reclaim-pressure`'s "freed 22272 MiB" each): ready
  in 31 s, 40.4 GiB of `GPUActive`, the host left 11.5 GiB beside 11 GiB of page cache, no pressure.

### Not measured

- B-Line's quick suite on this model (its benchmark mix); xpu-serve, XeMaya and inferzero in this period, so the
  README's ordering against xpu-serve rests on 2026-12-24; the port's int8 pass on the same long text through its
  server; DSpine at B-Line's default depth table; B-Line's `--kv int8-v4` and `--decode-w4 a8`; more than one slot in
  either; B-Line's text under the port's model; the unquantised model; the uncensored pack's correctness suite, needle
  and repeat checks on either engine.

### Reproduce

```
# the port by ids, then both servers: plain, the MTP head and DFlash 2 (profile qwen38), each step in a unit of its own
NAME=qwen38-$(date +%m%d-%H%M) systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-bline/compare_q38.sh
# DSpine on both sides (profile qwen38dspine), in a copy of that folder: name the copy and the folder it copies
NAME=qwen38dspine-$(date +%m%d-%H%M) FROM=qwen38-1227-2321 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-bline/compare_q38_dspine.sh
# B-Line's correctness suite against each server: B-Line with DSpine, the port with its DFlash 2
systemd-inhibit --what=idle --mode=block -- bash ~/local/inference/scripts/b390-bline/compare_q38_correctness.sh
# the uncensored pack through the three prompts, both drafters (the launcher's default pack since 2026-12-29)
systemd-run --user --scope -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/three_prompts.sh \
  three-qwen38-uncensored qwen38-dspine qwen38-mtp
# the port on the uncensored pack (its launcher's default since 2026-12-29), started by its launcher: the vision check
python3 ~/local/src/intel-arc-inference-server/tools/bench/vision_check.py --url http://127.0.0.1:8093
```

## The port on 2.0.0 on this B390 (2026-12-30, mains)

The branch `b390-port-2.0` (`f691637b`: 2.0.0's `cdf51dee` with the port's three commits; `port-b390-notes.md`, "The
fourth rebase"), by `b70-decode` on the Qwen3.8-27B GPTQ export, the same prompts and flags as the 1.15.0 rows it is
read against (`t19_drafter_speeds.sh`, `t20_speeds.sh`; the logs under `scripts/b390-port/ctest/v2/`). Two passes
each; the drafter's ids are the plain run's in every comparison (twelve for DFlash 2 and the MTP head, six for DSpine).
`--ids`, 128 ids, tokens/s:

| | prose | code | cjk | 1.15.0 on `87409661` |
|---|---:|---:|---:|---|
| plain | 7.1 / 7.1 | 7.0 / 7.0 | 6.9 / 7.2 | 6.5-7.2 |
| the MTP head | 9.5 / 10.0 | 15.5 / 16.0 | 9.3 / 9.5 | 11.4 / 19.2 / 9.9 |
| DFlash 2, K 7 | 14.9 / 14.9 | 33.1 / 29.6 | 8.9 / 8.6 | 17.5 / 41.2 / 8.6 |
| DSpine b16, K 15 | 13.3 / 13.2 | 48.4 / 48.8 | 11.5 / 11.6 | 14.5 / 49.6 / 12.0 |

Drafts kept: DFlash 2 72 of 212 on prose, 106 of 133 on code, 36 of 336 on cjk; DSpine 67 of 518, 115 of 200, 58 of
599. Plain is what it was; the drafted runs are 5-18 % (the head) and 9-28 % (DFlash 2) under 1.15.0's on prose and
code, level on cjk and with DSpine. 2.0.0 verifies Qwen3.8's drafts as one chain on every die (`port-b390-notes.md`,
"The fourth rebase": the `_TREE` kernels its lists name are built nowhere).

The prompt pass by `--bench --prefill-length 2000,8000,32000 --max-len 40000 --max-vram-gb 40`, tokens/s (1.15.0 by
`compare_port.sh` on `87409661`):

| | 2,000 | 8,000 | 32,000 |
|---|---:|---:|---:|
| bf16 (`l0`) | 400 | 591 | 523 |
| int8 (`l0-int8`, int8 KV) | 905 | 1,079 | 955 |
| 1.15.0, bf16 | 430 | 679 | 604 |
| 1.15.0, int8 | 1,012 | 1,065 | 981 |

In milliseconds: bf16 5,002 / 13,537 / 61,234, int8 2,210 / 7,411 / 33,497. At 4,096 (the first `t20` run, a fresh
process a row): bf16 621, int8 962 tokens/s (672 and 1,080 at 1.15.0); its 512 and 2,048 rows carry the first prompt's
kernel builds and are left out.

What the server did the same day: ready in 66 s under `MAX_VRAM_GB=48` with the GPTQ export, the planner holding 51.5 GB
by the limit (16.35 GB of it prefill scratch) and leaving the host 5.30 GiB idle; the fault shape of `memory.md`'s 01:30
entry answered with no fault line ("restore restart 4096 of 8940", 12 s). Not measured on 2.0.0: the server's speeds
through the HTTP API, the other three models, and the comparison with B-Line (which stands as measured at 1.15.0).

### Reproduce

```sh
# the model-free GPU tests, one to a unit (the list: every test not labelled host whose command names no snapshot)
OUT=~/local/inference/scripts/b390-port/ctest/v2 BUDGET=5400 TIMEOUT=900 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/pool_gpu.sh \
  $(cat ~/local/inference/scripts/b390-port/ctest/v2/model-free.txt)
# the speeds by --ids and the prompt pass at the default lengths
O=~/local/inference/scripts/b390-port/ctest/v2/t19 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/t19_drafter_speeds.sh
O=~/local/inference/scripts/b390-port/ctest/v2/t20 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/t20_speeds.sh
# the launcher as OpenCode starts it (with the model 2.0.0 loads), then the fault shape through it
MODEL=~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ OUT=~/local/inference/scripts/b390-port/ctest/v2 \
  systemd-inhibit --what=idle --mode=block -- bash ~/local/inference/scripts/b390-port/b390_launcher_check.sh
MODEL=~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ OUT=~/local/inference/scripts/b390-port/ctest/v2 \
  systemd-inhibit --what=idle --mode=block -- bash ~/local/inference/scripts/b390-port/restore_tail_served.sh
```

## The port on 2.1.0 on this B390 (2027-01-01, mains)

The branch `b390-port-2.0` (`b0e9a8a3`: 2.1.0's `bce73ee4` with the port's four commits; `port-b390-notes.md`, "The
fifth rebase"), by `b70-decode` on the Qwen3.8-27B GPTQ export, the same prompts and flags as the 2.0.0 rows it is read
against (`t19_drafter_speeds.sh`, `t20_speeds.sh`; the logs under `scripts/b390-port/ctest/v3/`). Two passes each, and
four of the plain runs (`t19-plain/` holds the third and fourth); the drafter's ids are the plain run's in every
comparison (twelve for DFlash 2 and the MTP head). `--ids`, 128 ids, tokens/s:

| | prose | code | cjk | 2.0.0 on `cdf51dee` |
|---|---:|---:|---:|---|
| plain, passes 2-4 | 7.33 / 7.09 / 7.16 | 7.21 / 7.23 / 6.89 | 7.30 / 7.15 / 7.18 | 7.1 / 7.1, 7.0 / 7.0, 6.9 / 7.2 |
| plain, the first pass | 6.32 | 6.49 | 6.69 | |
| the MTP head | 9.88 / 10.10 | 15.60 / 15.77 | 9.55 / 9.60 | 9.5 / 10.0, 15.5 / 16.0, 9.3 / 9.5 |
| DFlash 2, K 7 | 15.71 / 15.71 | 31.52 / 30.99 | 9.66 / 9.36 | 14.9 / 14.9, 33.1 / 29.6, 8.9 / 8.6 |

The first pass of the plain runs came in the machine's first minute after the Qwen3.8 suite (15:14-15:17), the only
place where passes of a kind are more than 3 % apart; the two made after it (15:40-15:46) agree with the second.

The prompt pass by `--bench --prefill-length 2000,8000,32000 --max-len 40000 --max-vram-gb 40`, tokens/s (2.0.0 by the
same command):

| | 2,000 | 8,000 | 32,000 |
|---|---:|---:|---:|
| bf16 (`l0`) | 407 | 648 | 573 |
| int8 (`l0-int8`, int8 KV) | 1,001 | 1,048 | 924 |
| 2.0.0, bf16 | 400 | 591 | 523 |
| 2.0.0, int8 | 905 | 1,079 | 955 |

In milliseconds: bf16 4,920 / 12,349 / 55,875, int8 1,997 / 7,632 / 34,618. The plain `--ids` run of the same script:
7.14 t/s.

What the server did the same day: the launcher's check under its defaults (the cap 40) ready in 54 s, 42.9 GB held by
the limit with 11.6 GB of prefill scratch, the host left 8.28 GiB idle, one request, one SIGTERM in 3 s; the fault
shape of `memory.md`'s 01:30 entry answered with no fault line ("restore restart 4096 of 8610", 8 s). The whole GPU
half, the model-free suite and Qwen3.8's first, left no kernel fault line. Not measured on 2.1.0: the other three
models (and for Inkling no drafter at all, by `scratch_size_test`: `port-b390-notes.md`, "The fifth rebase"), the
server's speeds through the HTTP API, and the comparison with B-Line (as measured at 1.15.0).

### Reproduce

```sh
# the model-free GPU tests, one to a unit (the list: every test not labelled host whose command names no snapshot)
OUT=~/local/inference/scripts/b390-port/ctest/v3 BUDGET=7200 TIMEOUT=900 SAMPLE=2 \
  systemd-inhibit --what=idle --mode=block -- bash ~/local/inference/scripts/b390-port/pool_gpu.sh \
  $(cat ~/local/inference/scripts/b390-port/ctest/v3/model-free.txt)
# Qwen3.8's own tests on one card, golden_server_test among them
OUT=~/local/inference/scripts/b390-port/ctest/v3 BUDGET=5400 TIMEOUT=1500 SAMPLE=2 \
  systemd-inhibit --what=idle --mode=block -- bash ~/local/inference/scripts/b390-port/pool_gpu.sh \
  $(cat ~/local/inference/scripts/b390-port/ctest/v3/qwen38-one-card.txt)
# the launcher as OpenCode starts it, then the fault shape through it
OUT=~/local/inference/scripts/b390-port/ctest/v3 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/b390_launcher_check.sh
OUT=~/local/inference/scripts/b390-port/ctest/v3 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/restore_tail_served.sh
# the speeds by --ids, then the prompt pass at 2,000, 8,000 and 32,000 tokens under the cap
O=~/local/inference/scripts/b390-port/ctest/v3/t19 systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/t19_drafter_speeds.sh
O=~/local/inference/scripts/b390-port/ctest/v3/t20-2k8k32k LENGTHS=2000,8000,32000 \
  ARGS="--max-len 40000 --max-vram-gb 40" systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-port/t20_speeds.sh
```

## The port against B-Line on Muse-Glimmer-1.5-30B (2026-12-28, mains)

One period, on mains throughout (02:44-03:38, 100-99 %), a fullscreen game that had been running closed before it
(between 02:16 and 02:39; Firefox and the desktop stayed up), the pool drained before every start of B-Line, each
server and each `b70-decode` run in a unit of its own. `scripts/b390-bline/compare_port.sh` ran it with the profile
`muse` (`compare_muse.sh`, `PASSES=2`): the folder `compare/muse-1228-0244/`, and the three server steps a second
time in `compare/muse-1228-0244-p2/`. The figures below are the medians of the two passes (`compare_ids.py passes`).
The machine's speed moved about 8 % between identical runs while the game ran and about 4 % after it; the two passes
of every run agree within that: decode within 0.5 tok/s, except the port's server on code with its drafter
(31.8 / 30.6). No GPU fault line.

### The engines and their drafters

- **The port:** Meta's `Muse-Glimmer-1.5-30B-INT4` (the QAT int4 g256 release) with its own drafter,
  `Muse-Glimmer-1.5-30B-INT4-assistant`: a DFlash 2 drafter, 5 layers, blocks of 16, up to 15 drafts a round
  (`~/local/bin/run-b70-muse`, made for this; `engines.md`).
- **B-Line:** its W4-g32 pack with the QAT g256 overlay (`run-bline-muse`) and its DBlaze-P8, the same design at full
  width (2.77B, int4 at load, the tree 7/31 its B390 page found fastest).
- **Neither engine reads the other's drafter:** the port's loader wants Meta's packed `fractional_q4` layout, B-Line
  a BF16 release. So each ran its own.
- **No MTP head** on either engine for this model: the comparison has plain and drafter only.
- **The port's speculative settings were swept first** (nine settings, one run each, two of them twice, while the
  game ran): the draft rounds are the same count in nearly all of them (prose 64-69 rounds for 128 ids, code 25-29,
  cjk 92-98), because the drafter's acceptance is spent by about the eighth draft. `--spec-max 7` with the tree off
  is clearly slower (9.1 / 21.7 / 7.5 tok/s); with the tree on 11.2 / 27.0 / 7.9, and `--spec-max 11` 12.5 / 31.4 /
  8.0, both within the noise of the default (10.6-11.3 / 26.6-30.5 / 7.7-7.8). The launcher keeps the defaults.
- **The prompts:** the port's own Muse ids (`tests/golden/prompts/muse_prose`, `muse_code`, `muse_cjk` and
  `muse_long`: the golden texts under Muse's tokenizer), kept as prose, code, cjk and long (3,240 ids, across the
  2,048 sliding window) under `scripts/b390-bline/prompts/muse/`, with `long32k.ids`: the Qwen3.8 comparison's 32K
  text under the same tokenizer (29,946 ids).

### Decode

| tok/s, greedy, 128 ids after the same prompt | prose | code | cjk |
|---|---:|---:|---:|
| B-Line plain | 7.6 | 7.6 | 7.6 |
| B-Line, DBlaze-P8 | **15.8** | **46.2** | **13.0** |
| the port's server, plain | 7.6 | 7.7 | 7.6 |
| the port's server, DFlash 2 | 11.8 | 31.2 | 8.2 |
| the port by `b70-decode --ids`, plain | 7.5 | 7.4 | 7.5 |
| the port by `b70-decode --ids`, DFlash 2 | 11.4 | 27.8 | 7.3 |

| tokens a step, the drafter on | prose | code | cjk |
|---|---:|---:|---:|
| B-Line, DBlaze-P8 | 2.78 | 8.00 | 2.29 |
| the port's server, DFlash 2 | 1.97 | 5.12 | 1.31 |

- **Plain, the two engines are level** (7.6 against 7.6-7.7 tok/s): the first model here on which B-Line has no
  plain lead. A step takes 129-135 ms in either engine, for the same 13.7 GB of weights read.
- **With a drafter B-Line is ahead: +34 % on prose, +48 % on code, +59 % on cjk.** The whole difference is the
  drafter: DBlaze-P8 lands 2.8 / 8.0 / 2.3 tokens a step against Meta's assistant's 2.0 / 5.1 / 1.3, for a step
  that costs about the same (B-Line 171 ms, the port 161-170 ms).
- **The port's own two paths agree with each other** to within noise: its server 11.8 / 31.2 / 8.2, `b70-decode`
  11.4 / 27.8 / 7.3 (one run each of the latter).

### First token and the prompt pass

| | B-Line plain | the port's server, plain | the port by `b70-decode` |
|---|---:|---:|---:|
| first token, prose / code / cjk | 0.174 / 0.158 / 0.161 s | 0.185 / 0.180 / 0.175 s | |
| first token with the drafter on | 0.165 / 0.161 / 0.164 s | 0.190 / 0.185 / 0.200 s | |
| 3,240 ids to the first token | 3.39-3.53 s (917-976 tok/s) | 8.59 s (377 tok/s) | 6.51 s (497 t/s) |
| 29,946 ids to the first token | 35.9-36.0 s (831 tok/s) | 65.0-65.5 s (458-461 tok/s) | 62.3 s (481 t/s) |
| `b70-decode --bench`, bf16, 2,000 / 8,000 / 32,000 | | | 466 / 506 / 484 t/s |
| the same, int8 (lossy) | | | 1,349 / 1,245 / 1,110 t/s |

- **The first token is level** within the noise (B-Line 0.16-0.17 s, the port 0.18-0.19 s).
- **A long prompt stays B-Line's:** 1.8x the port's bf16 pass on 3,240 and on 29,946 ids. The port's int8 pass is
  the faster one (1,110-1,349 t/s) and lossy, as on Qwen3.8.
- **The port's server built a kernel at its first long prompt:** 37.09 s for the 3,240 ids in the first pass, 8.59 s
  for the same prompt in the second (a first-use cost that did not recur in a later start; the table takes the
  second pass).
- In the correctness runs B-Line read 32,370 ids in 40.7 s (796 tok/s) and the port 32,360 in 72.0 s (448 tok/s).

### Correctness of the text

- **The port's drafting is lossless:** `b70-decode` plain and drafted, its server plain and drafted, all four give
  the same 128 ids on each of the three prompts, in both passes.
- **B-Line's is not, on this model:** its DBlaze-P8 run is alike to its own plain run only through id 6 of 128 on
  prose, 23 on code, 4 on cjk; the same in both passes. At each of those ids the top two candidates are close and
  the two paths rank them differently (`ties_bline.sh`; log-probabilities in nats, each path's own):

  | prompt, id | B-Line plain takes | B-Line's drafted path takes | the gap, plain / drafted |
  |---|---|---|---:|
  | prose, 7 | 341 (" and") -1.160 | 1574 (".") -1.242 | 0.107 / 0.014 |
  | code, 24 | 446 (" be") -0.647 | 702 (" not") -0.643 | 0.095 / 0.102 |
  | cjk, 5 | 10256 ("就") -1.998 | 15940 ("是") -2.016 | 0.133 / 0.072 |

  The paths' own numbers differ by about 0.1 nats at these positions, more than a last-bit flip: B-Line's single-row
  decode and its multi-row verify compute this model's logits a little differently. On prose and code the port takes
  the token B-Line's drafted path took; on cjk all three differ. On Qwen4 and Qwen3.8 every B-Line drafter run was
  identical to its plain run.
- **B-Line's correctness suite** (`xenithium-bench --scenario quality,needle,repeat,structured,tool-calls`,
  greedy; `compare_q38_correctness.sh` with `VARIANTS="muse-dblaze port-muse"`, 03:26-03:38): B-Line with DBlaze-P8
  34 of 34 questions (every category 6 of 6, context 4 of 4), the needle at 32,000 tokens found, every repeat
  identical (greedy, seeded, 16,000 tokens), 3 of 3 JSON answers valid, 5 of 6 tool tasks (on run-tests it called
  search_code); the port with its DFlash 2: 33 of 34 questions (code-while: expected 214, got 71), the needle found,
  every repeat identical, 3 of 3 JSON, 4 of 6 tool tasks (on read-file and weather it answered in text, no call).
  The reverse of Qwen3.8's result. No failed request in either run. The runs are
  `bench-runs/20261228-032657-muse-dblaze` and `20261228-033217-port-muse`.
- **No token-by-token score on this model:** B-Line's Muse engine has no prompt log-probabilities (an echo with
  `logprobs`, and `prompt_logprobs`, are refused with a 400), and the port's server has no `prompt_logprobs`. The
  texts of the listing were made by the port's server (`/detokenize`, step `ptexts`).

### Memory

| Server | `GPUActive` while serving | `MemAvailable` then |
|---|---:|---:|
| B-Line, plain | 17.2-17.8 GiB | 37.4-38.0 GiB |
| B-Line, DBlaze-P8 | 19.3 GiB | 35.2-35.7 GiB |
| the port, plain, short prompts | 21.0 GiB | 33.6-34.1 GiB |
| the same, after the two long prompts | 36.9 GiB | 18.2 GiB |
| the port, DFlash 2, short prompts | 22.5-22.9 GiB | 31.5-32.6 GiB |
| the same, during the correctness suite (long prompts) | 37.0 GiB | 17.9 GiB |

- **B-Line holds 2-4 GiB less on short prompts and 18 GiB less after a long one:** the port's prompt pass takes
  buffers up to the cap (36 GiB; `MAX_VRAM_GB=36`, `PREFIX=4`, context 40,960 in all of these).
- Ready in 39-45 s (B-Line) and 23-27 s (the port, 18-19 s of it the load).

### Not measured

- B-Line's tree settings (its B390 page tuned them on this GPU); the quick suite on either engine in this period
  (B-Line's is of 2026-12-27, on the golden texts under Muse's tokenizer); the port's int8 prompt pass through its
  server; xpu-serve, XeMaya and inferzero on this model; on battery; more than one slot; the 128K needles (both
  servers ran at a context of 40,960).
- Each engine with the other's drafter: neither reads it (above).

### Reproduce

```sh
# the comparison in one period: the port by ids, then both servers plain and with their drafters, the texts, a second
# pass of the server steps; each step in a unit of its own
NAME=<folder> PASSES=2 systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet \
  --unit=cmp-muse -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/compare_muse.sh
# where B-Line's two paths part, with the top alternatives at every id
FOLDER=<folder> systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet --unit=cmp-muse-ties \
  -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/ties_bline.sh
# B-Line's correctness suite against each server: B-Line with DBlaze-P8, the port with its DFlash 2
VARIANTS="muse-dblaze port-muse" systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-bline/compare_q38_correctness.sh
# the port's speculative settings on the three prompts (SETTINGS: ";" between settings; ARGS= gives server arguments)
SETTINGS='default;B70_DFLASH_TREE=off' systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet \
  --unit=cmp-muse-sweep -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/sweep_port_muse.sh
```

## Muse on B-Line's `2bd7693f`: the skip-tail (2026-12-30 14:04-14:28, mains)

The four commits `2bd7693f` carries after `67509ba1` are all Muse (`engines.md`, the `2bd7693f` bullet). #191 packs the
lane-exchange kernels and #192 prefetches over them: two- and four-card paths, nothing runs here. #189 lets steps
of two to eight sequences verify draft trees (`XEN_MUSE_TREE_SEQS`, `XEN_MUSE_WIDE_FROM`, opt-in): with `--slots 1`, the
launcher's and the profile's, no step has a second sequence. What reaches this card is #193, on by default: a prompt
call that more prompt follows stops the last layer at its K / V and leaves out its attention, its MLP and the head
(`XEN_MUSE_PF_SKIP_TAIL=0` runs everything). A call is 1,024 rows here (the server's status line, 8,192 tokens in 8
calls): a 2,000-token prompt is three calls, a 32,000-token one thirty-one, and only each prompt's last call runs the
tail. The drafter taps layers 1, 13, 25, 37 and 49 of 52 (DBlaze-P8's `target_layer_ids`), never the last one, which
would have switched the skip off by itself.

`scripts/b390-bline/muse_skip_tail.sh`, run twice (`skip-tail-r14` 14:04-14:15, `skip-tail-r14-2` 14:17-14:28):
`run-bline-muse`'s server (the W4-g32 pack, the log's `QAT g256 pack active (full=1, head=1, onednn=1)`, DBlaze-P8,
context 40,960) once at the defaults (a) and once with `XEN_MUSE_PF_SKIP_TAIL=0` (b), on mains at 84-93 %. Neither
`run-bline-muse` nor the shipped profile sets the variable: both run the a configuration by the engine's default, and
nothing was added to either for it. Each server:
one raw prompt, the first 36 KiB of `engines.md` (11,768 tokens, 12 calls), continued greedily for 64 tokens through
`/v1/completions`; then `xenithium-bench --scenario prefill,deep-decode,needle`. First token in ms, each cell the two
passes:

| prompt | a, the skip on | b, the skip off | sooner on a |
|---|---:|---:|---:|
| 2,000 tokens of code | 2,521 / 2,501 | 2,769 / 2,678 | 248 / 177 ms (9.0 % / 6.6 %) |
| 8,000 | 9,205 / 9,216 | 9,388 / 9,497 | 183 / 281 ms (2.0 % / 3.0 %) |
| 32,000 | 39,933 / 38,961 | 40,819 / 40,839 | 886 / 1,878 ms (2.2 % / 4.6 %) |
| the deep-decode document, 32,000, cold | 42,296 / 42,082 | 42,558 / 42,722 | 262 / 640 ms (0.6 % / 1.5 %) |
| the needle's document, 32,000 | 41,026 / 41,003 | 41,671 / 42,225 | 645 / 1,222 ms (1.6 % / 2.9 %) |

- **The bits are the same:** both passes end "the two continuations: identical, 131 characters"
  (`logs/skip-tail-r14{,-2}.{a,b}.long.answer.json`: the table's next two rows); the needle is found 1/1 at 32,000 on
  all four servers; decode at 32K depth 19.9 / 19.4 tok/s on a against 19.8 / 20.6 on b (sampled, inside the spread),
  3.85-4.04 tokens a step; no kernel line.
- **The first token comes sooner on every prompt:** 0.2 s on the short ones, 0.3-1.9 s on the 32,000-token ones. The a
  servers repeat to within 2.5 % (2,501-2,521, 9,205-9,216, 41,003-41,026 ms); the three 32,000-token documents of one
  length save 0.3-0.6, 0.6-1.2 and 0.9-1.9 s, so the saving is read per prompt, not per skipped call.
- **The 2,000-token row is not a ramp:** the prompt is the first prefill after a decode phase on a fresh server, 2.5 s
  long, but its gain held in both passes (9.0 %, 6.6 %) while the 8,000-token one's is 2-3 %.
- Ready in 18-49 s; GPUActive 21.7 GiB with the drafter and the vision tower, 33.8-34.6 GiB left to the host. The
  nearest earlier rows are another build and day (v1.5.11, 2026-12-27, the quick suite on `muse-dblaze`): prefill
  860 / 874 / 763 tok/s at 2K / 8K / 32K, the cold 32K first token 42.4 s; today in tok/s, on 836-842 / 869 / 777-797,
  off 763-790 / 842-853 / 760-761.

### Reproduce

```sh
# the server at the defaults, then with XEN_MUSE_PF_SKIP_TAIL=0: one long greedy continuation each, compared; the
# prefill, deep-decode and needle scenarios on each
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/b390-bline/muse_skip_tail.sh NAME
```

## The port against B-Line on Inkling-2-Mini (2026-12-28, battery)

One period, on battery throughout (10:50-12:07, 87-47 %), the machine quiet, the pool drained before every start of
B-Line, each server and each `b70-decode` run in a unit of its own. `scripts/b390-bline/compare_port.sh` ran it with the
profile `inkling` (`compare_inkling.sh`, `PASSES=2`): the folder `compare/inkling-1228-1051/`, the three server steps a
second time in `compare/inkling-1228-1051-p2/`. The figures below are the medians of the two passes; `b70-decode`'s are
one run each (its plain ones from a second run of that leg, the first having had the model's own head on: below). On
battery the two passes of a run lie up to 12 % apart (B-Line plain on prose 19.8 / 17.6, the port's DFlash 2 on prose
43.3 / 48.3): a difference under about 10 % is not a finding here. No GPU fault line. The period ended in the machine
running out of memory (`memory.md`, 12:07): the legs planned after it did not run.

### The engines and their drafters

- **The port:** Thinking Machines' release (`~/local/models/Inkling-2-Mini`, 20.19 GB) as it is: a looped mixture of
  experts (24 layers run as 48 visits, 128 experts with 8 a token, 20 sliding-window layers of 1,024 tokens and 4 of
  full attention) whose experts keep their NVFP4 and MXFP8 codes, the attention lines int8 at load
  (`~/local/bin/run-b70-inkling`). Two drafters: the model's own head, the release's `mtp.safetensors` ("DSpark":
  `--spec mtp`), and DFlash 2 of incoai's design in upstream's W4A16 export (`--spec dflash`).
- **B-Line:** its own pack for 24-32 GB cards, `nxtlvltech/B-Line-Mini-Inkling-2-Mini`, the tier
  `B70-B60-NVFP4-MXFP8-Q8` (the same expert codes in a Q8_0 trunk; B-Line measures a Top-5 KL of 0.00032 against the
  release with the int8 KV cache) (`~/local/bin/run-bline-inkling`). Two drafters: the release's own head as the pack
  ships it (`mtp/dflare.safetensors`, bit-exact, loaded as int4: "DFlare", depth 5 by default) and `DBlaze-FT-V4`,
  B-Line's fine-tune of that head (the same 54 tensors, "PureTV").
- **So the own head is one set of weights on both engines, and the separate drafters are each engine's own.** Neither
  engine loads the other's: the port has no loader for B-Line's tensor set, B-Line none for a DFlash 2 on this model.
- **The port's server refuses `--spec mtp` on one card** (upstream 1.15.0: "SlotsEngine: --spec dflash without the
  engine's drafter", `port-b390-notes.md`): its DSpark runs are `b70-decode`'s alone.
- **`b70-decode` turns the model's own head on by default.** The chain's by-ids leg said no `--spec` for its plain runs,
  and every one of them ran with DSpark on; the step says `--spec off` since, and the leg's plain runs were made again
  (the head-on logs are kept as `log/port.head-on-by-default.*`).
- **The prompts:** the golden prose, code and cjk texts and the two long ones, as `prompts/muse/` keeps them, under
  Inkling's tokenizer (`prompts/inkling/`; they round-trip): prose 50 ids, code 76, cjk 46, long 3,940, long32k 33,862.
- **The contexts were not equal:** B-Line's starts ran at 131,072 (its launcher's default that morning), the port's at
  40,960. A plain start of B-Line at 40,960 (one run) gave 16.3 / 19.7 / 17.5 tok/s against 18.7 / 18.2 / 18.3: the
  smaller context buys nothing, and its prose pass, 13 % under, is within what battery noise moved a pass here. The
  profile pins B-Line's context to the port's since.

### Decode

| tok/s, greedy, 128 ids after the same prompt | prose | code | cjk |
|---|---:|---:|---:|
| B-Line plain | 18.7 | 18.2 | 18.3 |
| B-Line, its own head (DFlare, depth 5) | **38.8** | 29.9 | 12.0 |
| B-Line, DBlaze-FT-V4 (depth 5) | 35.2 | 28.1 | 12.9 |
| the port's server, plain | 23.1 | 24.9 | 24.9 |
| the port's server, DFlash 2 | 45.8 | **47.8** | **23.6** |
| the port by `b70-decode --ids`, plain | 20.5 | 20.9 | 19.9 |
| the port by `b70-decode --ids`, its own head (DSpark) | 35.0 | 36.1 | 22.9 |
| the port by `b70-decode --ids`, DFlash 2 | 43.1 | 40.5 | 23.9 |

| tokens a step, the drafter on | prose | code | cjk |
|---|---:|---:|---:|
| B-Line, DFlare 5 | 4.13 | 3.20 | 1.33 |
| B-Line, DBlaze-FT-V4 | 4.00 | 3.28 | 1.33 |
| the port's server, DFlash 2 | 4.57 | 4.57 | 1.06 (93 of 121 steps without a draft) |

- **Plain, the port leads: +24 / +37 / +36 %** (its server against B-Line's). Its server is also 13-25 % ahead of its
  own `b70-decode` here (23.1-24.9 against 20.5-20.9 tok/s), as on Qwen4.
- **With a drafter the port leads more: +18 / +60 / +83 %** over B-Line's best on each prompt (its DFlash 2 against
  DFlare on prose and code, against DBlaze-FT-V4 on cjk).
- **The same head, the same weights, engine against engine:** DSpark on the port 35.0 / 36.1 / 22.9 against DFlare on
  B-Line 38.8 / 29.9 / 12.0: B-Line 11 % ahead on prose, the port 21 % ahead on code and 91 % on cjk. The port's DSpark
  has 68 of 78 drafts accepted on prose (87 %), 89 of 114 on code (78 %), 4 of 11 on cjk (36 %).
- **On cjk no drafter helps:** B-Line's land 1.33 tokens a step and their runs are a third slower than its plain one
  (12.0-12.9 against 18.3 tok/s); the port's DFlash 2 lands 1.06 and is level with its plain (23.6 against 24.9).
- **Depth 7 is no faster for B-Line** (one run each; the depth its `DBlaze-FT-V4` readme measures at): DFlare 35.3 /
  26.3 / 11.5 and DBlaze-FT-V4 37.0 / 27.3 / 10.4 tok/s. The launcher keeps the engine's default, 5.
- For scale, the makers' own B70 figures: upstream's 191 tok/s on its decode mix with DFlash 2 (141 with DSpark);
  B-Line's plain 54.4 and 83-86 with a drafter. B-Line's plain here is a third of its B70 figure (18.2-18.7 against
  54.4).

### First token and the prompt pass

| | B-Line plain | the port's server, plain | the port by `b70-decode` |
|---|---:|---:|---:|
| first token, prose / code / cjk | 0.215 / 0.253 / 0.226 s | 0.330 / 0.535 / 0.310 s | |
| first token with a drafter | 0.222 / 0.277 / 0.218 s | 0.395 / 0.665 / 0.330 s | |
| 3,940 ids to the first token | 6.02 s (655 tok/s) | 2.87 s (1,377 tok/s) | 1,349 t/s |
| 33,862 ids to the first token | 60.3 s (562 tok/s) | 27.3 s (1,241 tok/s) | 1,270 t/s |
| `b70-decode --bench`, bf16, 2,000 / 8,000 / 32,000 | | | 1,400 / 1,462 / 1,354 t/s |
| the same, int8 (lossy) | | | 1,530 / 1,588 / 1,418 t/s |

- **A short prompt is B-Line's:** its first token comes in 0.22-0.25 s, the port's in 0.31-0.54 s (the port reads 50-76
  ids at 125-155 tok/s).
- **A long prompt is the port's, 2.1-2.2 times:** the reverse of Muse Glimmer 1.5 and Qwen3.8-27B, as on Qwen4. Decoding
  stays ahead at length too: at about 33,900 tokens of context B-Line plain 15.8 tok/s, the port's server 17.6.
- The bench's two runs lie within 7 % of each other except the int8 pass at 2,000 ids (1,242 in the first, 1,530 in the
  second). Upstream's B70: 5,752 / 5,000 (bf16) and 6,068 / 5,146 (int8); B-Line's: 2,206 on a 4K prompt.

### Correctness of the text

- **The port's drafting is lossless, five ways:** its server plain, its server with DFlash 2, `b70-decode` plain, with
  DSpark and with DFlash 2 give one sequence of 128 ids on every prompt. Its server's two passes repeat exactly.
- **B-Line's is not.** Its own head against its plain run: alike only through id 21 of 128 on prose, 31 on code, 43 on
  cjk; DBlaze-FT-V4: 21 / 31 / 46 (identical to plain on code in the first pass, 31 in the second). At depth 7 both
  part at 21 / 31 / 46. B-Line's plain runs repeat exactly between the passes; its drafted ones do not (the head's on
  cjk parts at id 109, DBlaze-FT-V4's on code at 32 and on cjk at 79). B-Line's readmes say as much for this model
  ("0/10 full-512-tok exact ... BF16 GEMM reduction rounding between `rows=8` verify and `rows=1` plain"); on Qwen4 and
  Qwen3.8 its drafting was lossless, on Muse as here.
- **The two engines' plain runs are not one text either:** alike through id 21 / 2 / 21 of 128. They are two
  quantizations of one model at its near-ties (the release's codes with int8 attention lines on the port; a Q8_0 trunk
  and the int8 KV cache on B-Line). Scored under B-Line's own model, token by token: B-Line's plain runs take its
  model's first choice at 99 / 100 / 96 % of their tokens, the port's at 100 / 98 / 96 %; after the 33,862-id prompt
  (16 tokens each) 81 % and 56 %: B-Line's scoring path and its decode disagree at length.
- **B-Line's correctness suite was not run against either server on this model:** the period ended in the OOM before
  that leg.

### Memory

| Server | `GPUActive` while serving | `MemAvailable` then |
|---|---:|---:|
| B-Line, plain (context 131,072) | 20.8 GiB | 33.8-33.9 GiB |
| B-Line, plain (context 40,960) | 19.4 GiB | 35.2 GiB |
| B-Line with a drafter | 21.3 GiB | 33.2-33.3 GiB |
| the port, plain (40,960; cap 36; prefix cache 4) | 26.4-26.9 GiB | 27.6-28.2 GiB |
| the port, DFlash 2 | 27.1-27.5 GiB | 27.1-27.5 GiB |

- Ready in 41-95 s (B-Line; its first start of the day 127 s at the trained context) and 19-46 s (the port; its first
  53 s).
- **By default, at the trained context:** B-Line holds 35.5 GiB and leaves the host 19 GiB (16.3 GiB of it the int8 KV
  cache). The port's default is not measured: uncapped, with the prefix cache on `auto`, its start pinned 31 GiB of
  cache first and ran the machine out of memory; the launcher now starts with a cap of 40 GiB (`memory.md`).

### Not measured

- B-Line's correctness suite on this model; the margins where B-Line's drafted runs part (`ties_bline.sh`, ready);
  xpu-serve, XeMaya and inferzero; on mains (every figure here is on battery); more than one slot; images against each
  other (each engine's own image path is measured since 2026-12-29: `engines.md`, "Images" under each engine); the 128K
  needles; the port's second DFlash 2 (the BF16 release: two runs of the
  smoke test put it level with upstream's export); B-Line's SelfSpec LoRA and KVQSA add-ons; the port's default start.

### Reproduce

```sh
# the comparison in one period: the port by ids (plain, its head, DFlash 2), then both servers plain and with their
# drafters, every sequence scored under B-Line's model, a second pass of the server steps; each step in its own unit
NAME=<folder> PASSES=2 systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet \
  --unit=cmp-inkling -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/compare_inkling.sh
# where B-Line's two paths part, with the top alternatives at every id (ready, not yet run on this model)
FOLDER=<folder> PROFILE=inkling systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope --quiet \
  --unit=cmp-inkling-ties -p OOMPolicy=kill -- bash ~/local/inference/scripts/b390-bline/ties_bline.sh
# B-Line's correctness suite against each server: B-Line with DBlaze-FT-V4, the port with its DFlash 2 (not yet run)
VARIANTS="inkling-dblaze port-inkling" systemd-inhibit --what=idle --mode=block -- \
  bash ~/local/inference/scripts/b390-bline/compare_q38_correctness.sh
```

## Q6_K against the Q4_0, and DFlash 2, on xpu-serve and inferzero (2026-12-28, mains; history)

One session on mains (18:43-19:28, 62 % to 96 %, charging), the pool drained before every start, each server in a
unit of its own, one engine at a time. `scripts/q6/q6_suite.sh` ran it: every server the same five requests, the raw
text through `/v1/completions`, greedy, 128 tokens: the b70-serve tests' three golden prompts (prose 43, code 62,
cjk 39 tokens) and one long prompt (the first 35,909 bytes of this file, 14,544 tokens), timed from the client by
`scripts/q6/stream_ask.py` (the first token, and the tokens after it). Context 65,536 with int8 K/V everywhere. The
figures are in `scripts/q6/logs/timings.jsonl` (`summarize.py` prints them), the servers' logs beside them. The Q6
file's download (23 MB/s) ran during the first two sessions; nothing else did. (That folder was removed with the
engines the same day; the figures below are all that is kept.)

The question: is Q6_K worth running on the two engines here that read it, next to the champions' int4 packs?
Unsloth's `UD-Q6_K` of Qwen3.8-27B (21.98 GB, one file: by its header Q6_K 61.5 % of the values, Q5_K 29.3 %, Q8_0
9.2 %) against the `Q4_0` on disk (16.06 GB, itself mixed: Q4_0 86.9 % of the values, Q5_K 5.5 %, Q4_1 2.6 %, one
Q6_K and one Q8_0 tensor). Qwen4-35B-A3B's UD-Q6_K (50.95 GB) was not downloaded, see the end.

### Decode

| tok/s | plain | the MTP head | DFlash 2 |
|---|---:|---:|---:|
| B-Line on its int4 pack (the section above) | 7.5 / 7.5 / 7.6 | 13.9 / 22.2 / 10.8 | 16.4 / 30.2 / 9.2 |
| the port on its int4 export (the section above) | 7.2 / 7.2 / 7.2 | 11.9 / 27.8 / 10.9 | 16.3 / 37.1 / 9.8 |
| xpu-serve, Q4_0 | 6.4 / 6.5 / 6.3 | 11.0 / 29.9 / 11.6 | 11.8 / 31.4 / 8.7 |
| inferzero, Q4_0 | 6.9 / 6.9 / 6.8 | 11.8 / 29.3 / 8.9 | 11.4 / 30.0 / 9.3 |
| xpu-serve, Q6_K | 5.0 / 5.1 / 5.1 | 9.0 / 24.0 / 8.5 | 9.0 / 23.2 / 6.6 |
| inferzero, Q6_K | 4.5 / 4.0 / 4.2 | 8.9 / 21.1 / 4.8 | not run |

The order is prose / code / cjk; the champions' rows are from 2026-12-27/28, another session. xpu-serve's MTP head:
adaptive up to 7 drafts; its DFlash 2: z-lab's drafter from a q4 pack (`q6_dflash_pack.sh`, 1.26 GB) at its recipe's
default of 7 drafts. inferzero's MTP head: `--mtp`; its DFlash 2: `--dflash` with z-lab's folder, which loads the MTP
block too and picks one of the two per step.

- **Q6_K does not pay on either engine.** Against their own Q4_0 it costs xpu-serve 19-22 % of its plain decode and
  18-27 % with a drafter, inferzero 35-42 % plain and 25-46 % with its MTP head. Against the champions every Q6 row is
  32-47 % under plain and 14-56 % under with a drafter.
- **inferzero loses its resident copy with Q6_K.** Its start line: "--ctx auto: 0 tokens with resident weights (46.02
  GiB of GPU memory without the context, 46.19 GiB with it, device 46.50 GiB)", so at `--ctx 65536` "the weights
  decoded just in time" (`w8_resident` 0): 26.3-27.9 GiB held, where the Q4_0 held 45.2-46.8 with the copy. The first
  token of a short prompt goes from 0.30-0.47 s to 0.86-1.62 s.
- **DFlash 2 gives neither engine what it gives the champions.** xpu-serve: level with its own MTP head on prose and
  code, slower on cjk; its request lines do not say how many drafts were kept. inferzero: "drafting: DFlash2 and the
  MTP block, picked per step", and on these prompts DFlash 2 took 4, 0 and 3 steps (0, 0 and 3 drafts kept) against
  the MTP block's 60, 105 and 75, so the result is its MTP row. With the drafter loaded the weights ran just in time
  (44.82 GiB without the context: 23.3 GiB held).
- **On the Q4_0 the two engines are close to the champions plain** (inferzero 4-10 % under, xpu-serve 10-17 %) and
  about level with the port's MTP head (xpu-serve -8 / +8 / +6 %, inferzero -1 / +5 / -18 %); with DFlash 2 they stay
  28-30 % under the port on prose and 15-19 % under on code.

### First token and the prompt pass

| | first token on the short prompts | the long prompt, 14,544 tokens: to the first token |
|---|---:|---|
| xpu-serve, Q4_0: plain / MTP / DFlash 2 | 0.30-0.43 / 0.32-0.43 / 0.28-0.40 s | 40.5 s (360 tok/s) / 41.2 (353) / 37.9 (384) |
| xpu-serve, Q6_K: plain / MTP / DFlash 2 | 0.54-0.65 / 0.56-0.66 / 0.54-0.65 s | 39.2 s (371 tok/s) / 40.0 (364) / 39.2 (371) |
| inferzero, Q4_0: plain / MTP / DFlash 2 | 0.31-0.46 / 0.30-0.47 / 0.71-0.89 s | 20.5 s (710 tok/s) / 32.7 (444) / 21.2 (685) |
| inferzero, Q6_K: plain / MTP | 0.90-1.57 / 0.86-1.62 s | 22.1 s (659 tok/s) / 22.5 (647) |

- **The prompt pass does not depend on the quant:** xpu-serve 353-384 tok/s and inferzero 647-710 on both files. One
  exception: inferzero's Q4_0 with the MTP head, 444. That is the run that kept the resident copy and left the host
  8-9 GiB; one run each, so whether the drafter or the memory set it back is not known. Its DFlash 2 run, without the
  copy, read at 685.
- **inferzero reads the long prompt about twice as fast as xpu-serve**, between the port's bf16 pass (596-695 tok/s
  above) and B-Line's (793-877).
- xpu-serve's own line agrees with the client's: 359.7 against 359.6 tok/s, 383.8 against 384.
- The first token of a short prompt: the champions 0.17-0.29 s (above), xpu-serve 0.28-0.43, inferzero 0.30-0.47
  with the resident copy and 0.71-1.62 without it.

### Memory

| server | `GPUActive` while serving | `MemAvailable` left |
|---|---:|---:|
| xpu-serve, Q4_0: plain / MTP / DFlash 2 | 20.1 / 20.7 / 21.9 GiB | 30.3-33.8 GiB |
| xpu-serve, Q6_K: plain / MTP / DFlash 2 | 26.0 / 26.8 / 27.9 GiB | 27.9-30.1 GiB |
| inferzero, Q4_0: plain / MTP (the resident copy) | 45.2 / 46.6 GiB | 8.3-10.5 GiB |
| inferzero: Q4_0 with DFlash 2 / Q6_K plain / Q6_K with MTP (just in time) | 23.3 / 26.3 / 27.6 GiB | 27.4-32.5 GiB |

xpu-serve maps its pack beside what it commits (file cache, evictable); the Q6 pack is another 21 GB under
`~/.cache/xpu-serve/packs/local/beaaa2a99e46/`. No kernel GPU fault line in the whole session.

### The text

- Q6_K and Q4_0 give different continuations: xpu-serve's prose answers share 32 % of their word positions.
- The two engines agree on Q6_K prose character for character (plain and with the MTP head); code differs by one
  character, cjk by 7. Not graded: there is no reference text.

### Not measured

- inferzero with Q6_K and DFlash 2: cut with the rest of the Q6 plan once the Q6 rows were 14-56 % under the champions.
- Qwen4-35B-A3B in Q6_K on any engine, and XeMaya on either quant. DSpine on xpu-serve: it wants Tencent's original
  drafter, and only the port's int4 export is on disk.

### Why Qwen4-35B-A3B was left out

Its Q6 file is 50.95 GB in two parts, and the engines that read GGUF are far from the champions on this model, on
xpu-serve's own UD-IQ4_XS (18:58-19:01, the same requests; the champions' rows from 2026-12-27 on battery):

| | long prompt, to the first token | plain | MTP |
|---|---:|---|---|
| the port (its server) | 2,173-2,512 tok/s on other texts | 33.9-35.6 tok/s | 38.8 / 168.4 / 67.9 (its MTP head) |
| B-Line | 2,037-2,263 tok/s on other texts | 27.6-27.9 | 36.9 / 51.0 / 39.6 |
| xpu-serve, UD-IQ4_XS | 20.3-20.7 s (704-717 tok/s) | 29.6 / 32.0 / 31.9 | 38.2 / 51.4 / 35.2 |

xpu-serve held 21.6-22.4 GiB and left the host 33.5-34.4 GiB; its first token on the short prompts 0.13-0.21 s.

### Reproduce

(The scripts below were removed with the engines on 2026-12-28; kept as the record of how the figures were made.)

```bash
# one server after another: ENGINE xpu | infz, MODEL 27b, QUANT q6 | base, VARIANT plain | mtp | dflash
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill --quiet -- \
  bash ~/local/inference/scripts/q6/q6_suite.sh xpu 27b q6 plain mtp
python3 ~/local/inference/scripts/q6/summarize.py 27b      # the tables above, from scripts/q6/logs/timings.jsonl
```

## Gemma 4 26B-A4B QAT on xpu-serve (2026-12-24; history: engine and GGUF removed 2026-12-28)

Model `~/local/models/gemma-4-26B-A4B-it-qat-GGUF` (Unsloth UD-Q4_K_XL, pure Q4_0), launcher
`~/local/bin/run-gemma4`, drafter the repository's `gemma4-assistant` (`--spec mtp --spec-k 2`).
Measured with `xpu-serve bench`, with Qwen4-35B-A3B (UD-IQ4_XS) re-measured back to back in the
same 18 minutes so both are compared under the same conditions: identical prompt text
(`prompts/xs_prompt_{8k,32k}.txt` in this directory), `--ctx 65536 --kv-dtype i8 --no-vision
--gen-tokens 128 --runs 3`. Token counts differ with the tokenizers (Gemma 9,472 / 36,005; Qwen4
9,217 / 34,556). Values are ranges over three runs; a generation ends at the turn's end, so 65–123
tokens were generated. The script is `scripts/gemma4_bench.sh`.

| Model | Prompt | Prefill (tok/s) | Decode, plain (tok/s) | Decode, drafter k=2 (tok/s) | Tokens a verify |
|---|---|---:|---:|---:|---:|
| Gemma 4 26B-A4B | 8K | 955–978 | 35.5–36.6 | 41.9–44.5 | 2.33 (44 of 66 drafts) |
| Qwen4-35B-A3B | 8K | 751–850 | 29.5–29.9 | 42.4–42.6 | 2.22 (60 of 98) |
| Gemma 4 26B-A4B | 32K | 688–714 | 21.3–24.0 | 22.0–23.7 | 2.06 (35 of 66) |
| Qwen4-35B-A3B | 32K | 729–761 | 23.7–26.9 | 39.5–42.3 | 2.27 (70 of 110) |

Qwen4's prefill range spans its plain runs (826–850 and 730–761) and its drafter runs (751–779 and
729–742), the drafter's own prefill included.

- **Up to an 8K prompt Gemma 4 is the faster model here:** prefill 15–26 % higher, plain decode
  about 20 % higher, drafted decode about the same.
- **At 32K the order reverses for decode.** Gemma 4's verify step costs 74–79 ms there against
  45 ms at 8K, so the drafter gains little; Qwen4's stays at 49–52 ms and it keeps 39.5–42.3
  tok/s. Gemma's five full-attention layers (2 KV heads of size 512) read the whole context;
  Qwen4's attention is sparse.
- One streaming request on the same 32K text at the launcher's full 262,144 context: prompt 36,032
  tokens, prefill 777.9 tok/s, decode 29.2 tok/s over 60 tokens.
- Time to ready: 21–27 s the first time a context setting is used, 7–11 s afterwards (Qwen4:
  23–25 s every time).
- For scale with the dense model in the first table: Qwen3.8-27B Q4_0 decodes at 5.5–5.9 tok/s
  plain and 26.5–35.9 with MTP adaptive k=7.

The short benchmark of that table (context 8192, prompt 512, 128 tokens, 3 runs), Gemma 4:
prefill 415–790 ms, decode 31.9–36.5 tok/s plain and 51.6–58.7 with the drafter (2.95 tokens a
verify at this prompt length).

**Drafter depth.** Re-checked 25 minutes later on the same 8K text: k=2 32.5–35.3, k=3 32.2–38.8,
k=4 31.1–35.9, k=3 with `--spec-adaptive` 34.1–36.0 tok/s. No setting is clearly ahead in that
period, and it is not comparable with the table: the same k=2 configuration then measured a
verify of 56–61 ms against 45 ms and a prefill of 760–784 against 959–978 tok/s. The machine was
on battery by then, after twenty minutes of continuous GPU load, and a `systemctl restart` of
`power-profiles-daemon` and `upower` ran during the last three runs of the table. Each extra
verify row costs 10–15 ms at 8K, so a deeper draft has to earn more than that; `SPEC_K=2`
(upstream's value) stays the default.

### Memory at the native context (server, CTX 262144, i8 KV)

`GPUActive` 20.9 GiB with the desktop's ~1.5 GiB (weights 13.55 GiB, drafter 0.22, KV cache 2.7,
a step's memory 1.9); process RSS 14.2–14.5 GiB, of which 14.0 GiB is the mapped pack in page
cache; `MemAvailable` 37.4 GiB before and during a 36K-token request. At `CTX=65536` the KV cache
is 0.9 GiB.

### Stopping the server

Three GPU faults: two in seven stops made within ~10 ms of a reply, one in one stop made during a
generation. None in five stops made 2 s or more after the last reply, none in ten `bench` runs
that ended by themselves, and none in the helper's two tests. The table and the helper are in
`engines.md`. The helper was checked on a live server: with a 1,500-token generation in flight
`--status` reported busy and a stop with `--wait 4` left the server running; after the generation
the same command stopped it 2 s later with no kernel line. An idle server was stopped the same way.

### Xenolith, for reference

Not run here. Its maintainers measured CPU decode on a remote Core Ultra X7 358H with a B390:
34.3 tok/s after a 512-token prompt and 25.2 after 8,192 with 12 workers (28.2 and 21.8 with 6),
without a drafter. xpu-serve's GPU decode on this machine is in that band plain and above it with
the assistant. That is a comparison across machines, not a measurement of Xenolith on this one.

## SGLang XPU by Sybil's recipe on Ornith-1.5-35B-A3B (2027-01-01, mains)

The engine, the image and the launcher are in `engines.md`, "Sybil Solutions' SGLang XPU recipe". The model is not
Qwen4-35B-A3B as the two engines above serve it but a fine-tune of the same family in EXL3 4 bpw (`models.md`), so
nothing here is a round with them. The prompts are this repository's: the three golden prompts (the port's tests),
greedy, 128 tokens each, and the technical text of `scripts/b390-bline/prompts/muse/long32k.txt` at three lengths, the
server's prefix cache flushed before each. Every figure is the client's, from the arrival times of a streamed reply
(`scripts/measured-round/round.py`): the first token's delay; the decode rate from the first token to the last; for
several streams, the tokens of all over the window in which every stream decodes, the aggregate over the whole window
in brackets. Tokens a second.

| | plain (`DRAFT=0`), 23:28:48–23:30:50 | the recipe's draft, 262,144 tokens, 23:26:17–23:28:27 | the recipe as pinned, 1,052,672 tokens, 23:21–23:25 |
|---|---|---|---|
| prose, 43 prompt tokens | first token 0.189 s; 35.1 | 0.190 s; 47.2 (128 tokens in 86 pieces) | 0.182 s; 44.2 (86 pieces) |
| code, 62 | 0.239 s; 35.6 | 0.236 s; 55.4 (72 pieces) | 0.256 s; 52.8 (72 pieces) |
| cjk, 39 | 0.197 s; 35.7 (126 pieces) | 0.180 s; 36.5 (110 pieces) | 0.241 s; 34.3 (110 pieces) |
| 2 streams, 256 tokens each | 56.5 [55.7] | 75.9 [72.5] | 73.6 [70.4] |
| 4 streams, 256 tokens each | 86.5 [85.8] | 99.5 [90.2] | 101.8 [91.2] |
| 2,392 prompt tokens | first token 2.065 s; 1,158 | 1.598 s; 1,497 | 2.128 s; 1,124 |
| 8,754 | 4.560 s; 1,920 | 4.219 s; 2,075 | 5.080 s; 1,723 |
| 32,768 | 16.344 s; 2,005 | 17.371 s; 1,886 | 16.986 s; 1,929 |

The server's own lines for the same steps (medians of its decode windows): plain 35, 57 and 86 tok/s on 1, 2 and 4
streams; with the draft 36, 76 and 93, the draft's acceptance 1.38, 1.74 and 1.63. A step is 28.5 ms plain and about
32 ms with the draft (a probe of the gaps between a reply's pieces: a steady 35 ms, the same from the host and from
inside the container, and a request without streaming took the same 6.3 s for 256 tokens).

- **What the draft buys:** +34 % / +55 % / +2 % on one stream (prose / code / cjk), +34 % on two streams, +15 % on
  four; nothing in the prompt pass.
- **The texts:** with and without the draft the greedy text of every golden prompt parts inside the first sentence
  (character 41, 15 and 16 of prose, code and cjk): `engines.md`, the section's "Determinism".
- **Memory:** 23.22 GiB resident without the draft, 24.31 GiB with it, 34.2 GiB at the recipe's pool (`memory.md`).
- **Startup:** 6 min 25 s the first time (the image's JIT compiling for this die), 53–72 s after.
- **Not measured:** a prompt past 32K tokens (theirs: 980 and 628 tok/s at 128K and 256K, cold); vision, tools and
  the reasoning parser; four streams with prompts of different lengths; more than four streams; on battery; the same
  text under Qwen4-35B-A3B as the port serves it.

### Reproduce

```bash
# one start after another, each asked the round: mtp (the recipe's draft, a 262,144-token pool), plain (DRAFT=0),
# recipe (as pinned); in a unit of its own; the launcher's logs and this script's output under scripts/b390-sglang/logs/
systemd-run --user --scope -p OOMPolicy=kill -- ~/local/inference/scripts/b390-sglang/round.sh NAME mtp plain

# the round alone, against a server that is up (--flush is SGLang's path; any server with /v1/completions streams)
python3 ~/local/inference/scripts/measured-round/round.py NAME --base http://127.0.0.1:8000 --flush /flush_cache

# once: the image (the build of the recipe's Dockerfile) and the weights (scripts/b390-bline/fetch_pack.sh)
~/local/inference/scripts/b390-sglang/build.sh
```

## Strata on Inkling-2-Mini SQ-20 (2027-01-02, mains)

The engine, the install and the fault are in `engines.md`, "Niko1221/Strata". The model is Strata's own SQ-20 pack of
Inkling-2-Mini (19.4 GB; on the fast set with an fp8 KV cache and 512 experts transcoded to SF4), not the release's pack
as the port and B-Line serve it above, so a placement in weights. The prompts are this repository's Inkling ones
(`scripts/b390-bline/prompts/inkling`: the port's three golden prompts with the model's beginning-of-text mark), greedy,
128 tokens each, and the long text at three lengths, each with a head of its own (the server has no route to empty its
conversation cache). The figures are the client's (`scripts/measured-round/round.py`); the server's own lines agree
within 0.3 tok/s. Tokens a second.

| | the default path, `auto` (no drafter), 00:53–01:10 | the fast set, plain, 01:31 and 01:34–01:45 | the fast set, DFlash 2, 01:33 |
|---|---|---|---|
| prose, 50 prompt tokens | first token 0.880 s; 12.0 | 1.216 s; 17.1 | 0.755 s; 38.6 |
| code, 76 | 1.243 s; 12.3 | 1.139 s; 17.0 | 1.007 s; 32.2 |
| cjk, 46 | 0.855 s; 12.1 | 0.711 s; 16.2 | 0.722 s; 14.9 |
| 2 streams, 256 tokens each | served one after the other: 11.9 tok/s aggregate over 42.86 s | not measured | not measured |
| 4 streams, 256 tokens each | served one after the other: 11.9 over 85.98 s | not measured | not measured |
| 2,421 prompt tokens | first token 33.663 s; 72 | 22.720 s; 107 | not measured |
| 9,003 | 133.131 s; 68 | 89.709 s; 100 | not measured |
| 33,898 and 33,903 | 666.632 s; 51 | 511.731 s; 66 | not measured |

- **The drafter on the default path:** not measured: its first answer faulted the GPU at the 68th token (`engines.md`).
- **Memory:** 22.64 GiB resident on the default path, 19.61 on the fast set, 20.51 with the drafter (`memory.md`).
- **Not measured:** the streams on the fast set; Muse Glimmer, Qwen3.8-Flash-Next and its other families; pictures; a
  prompt past 34K; on battery; the same text under the port's Inkling pack.

### Reproduce

```bash
# one start after another, each asked the round: the variants of scripts/b390-strata/variants.txt (auto: the
# installer's config; dflash2; plain; fast and fastdraft: the engine's fast Intel Arc set); ONLY picks the steps
# (golden,streams,long); the 34K prompt takes 9-11 minutes on this engine
systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/measured-round/chain.sh NAME ~/local/inference/scripts/b390-strata auto
ONLY=long systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/measured-round/chain.sh NAME ~/local/inference/scripts/b390-strata fast
```

## lunatic-local on Qwen4-35B-A3B UD-IQ4_XS (2027-01-02, mains)

The engine, its plan and the bare code prompt are in `engines.md`, "lunaroute/lunatic-local". The model is Unsloth's
UD-IQ4_XS GGUF (the model 20.5 GB and its PLE table in a second shard), not the port's GPTQ or B-Line's int4 pack, so a
placement in weights. The prompts are the port's three golden ones with a newline after the code prompt
(`scripts/b390-lunatic/prompts`: the bare one ends at once on these weights), greedy, 128 tokens each, and the long text
at three lengths, each with a head of its own. The figures are the client's (`scripts/measured-round/round.py`); the
server's own lines agree within 0.5 tok/s. Tokens a second.

| | one slot, no drafter, 02:16–02:18 | one slot, DFlash-2, 02:14 | four slots, DFlash-2, 02:19–02:20 |
|---|---|---|---|
| prose, 43 prompt tokens | first token 0.174 s; 30.8 | 0.005 s (warm); 32.1 | 0.187 s; 29.5 |
| code with its newline, 62 | 0.362 s; 33.0 (64 tokens, then its end) | 0.421 s; 59.3 (64 tokens) | 0.400 s; 60.1 (64 tokens) |
| cjk, 39 | 0.221 s; 32.9 | 0.255 s; 31.4 | 0.317 s; 31.2 |
| 2 streams, 256 tokens each | one after the other: 33.4 tok/s aggregate over 9.59 s | one after the other: 35.6 over 9.00 s | 38.6 over 8.29 s; 53.6 while both decode (127 tokens in 2.37 s) |
| 4 streams, 256 tokens each | one after the other: 33.4 over 24.92 s | one after the other: 33.3 over 24.97 s | 56.8 over 13.95 s; 71.9 while all decode (90 tokens in 1.25 s) |
| 2,392 prompt tokens | first token 2.472 s; 968 | 2.411 s; 992 | 2.391 s; 1,001 |
| 8,754 | 8.594 s; 1,019 | 8.399 s; 1,042 | 8.292 s; 1,056 |
| 32,824 and 32,826 | 30.761 s; 1,067 | 30.409 s; 1,079 | 30.151 s; 1,089 |

With four slots the streams decode together: all four first tokens fall within 2 ms (0.646 to 0.647 s). With one slot
the server queues them behind each other.

### Reproduce

```bash
# one start after another, each asked the round: draft (its recipe for this card), plain, slots4; in a unit of its own
systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/measured-round/chain.sh NAME ~/local/inference/scripts/b390-lunatic draft plain slots4
```

## OpenVINO GenAI 2027.0 on Intel's Qwen4-35B-A3B int4 (2027-01-02, mains)

The engine, the model and the server are in `engines.md`, "OpenVINO GenAI 2027.0 on its own". The model is Intel's int4
IR with n-gram compression (31.7 GB), not the port's GPTQ or B-Line's int4 pack: a placement in weights. The prompts are
the port's three golden ones, greedy, 128 tokens, and the long text at three lengths with a head of its own before each.
The figures are the client's, from a streamed reply (`scripts/measured-round/round.py`); the server is this repository's
own, so no server-side figure is set beside them. Tokens a second.

| | plain, 02:52–02:54 | the MTP draft model, 03:01–03:03 |
|---|---|---|
| prose, 43 prompt tokens | first token 0.188 s; 27.6 | 1.294 s (the first answer after the load); 33.9 |
| code, 62 | 0.215 s; 29.4 | 0.305 s; 42.9 (126 tokens) |
| cjk, 39 | 0.122 s; 28.9 | 0.139 s; 33.9 |
| 2 streams, 256 tokens each | served one after the other: 28.5 tok/s aggregate over 17.95 s | served one after the other: 35.8 over 10.68 s |
| 4 streams, 256 tokens each | served one after the other: 29.0 over 35.35 s | served one after the other: 35.5 over 25.16 s |
| 2,392 prompt tokens | first token 3.227 s; 741 | 3.009 s; 795 |
| 8,754 | 8.971 s; 976 | 9.012 s; 971 |
| 32,822 and 32,823 | 32.000 s; 1,026 | 31.022 s; 1,058 |

- **The continuous-batching pipeline** (a cache of 6 GB, four sequences): a single request runs; of two that arrive
  together one fails inside GenAI, with the draft model (03:04) and without it (03:06): "Qwen4Exp prompt positions must
  match the input embedding sequence". No figure for several streams.
- **Memory:** 19.8–21.5 GiB resident at idle; 26.3 GiB after the 32K prompt without the draft model, 32.9–34.6 GiB with
  it (`memory.md`).
- **xe-serve's reference for it**, a Panther Lake B390 on OpenVINO 2027.0: decode 30.3–32.7, the prompt pass 1,134–2,012
  tok/s.
- **Not measured:** a prompt past 32K; pictures and chat; concurrency on any other model; the stable 2026.5.1 (it has no
  Qwen4).

### Reproduce

```bash
# one start after another, each asked the round: plain, draft (the folder's MTP model); batch and batchplain, the
# continuous-batching pipeline, fail on two requests at once in this nightly
systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/measured-round/chain.sh NAME ~/local/inference/scripts/b390-openvino plain draft
```

## cascadia on Intel's Qwen3.8-27B int4 (2027-01-02, mains)

The engine, the bundle and the launcher are in `engines.md`, "labscommunity/cascadia". The model is Intel's whole-model
int4 IR (15.97 GB), the one its published B390 figure was taken on, not the port's GPTQ export or B-Line's pack: a
placement. The prompts are the port's three golden ones; the bare code prompt ends at once on these weights, so prose
and cjk carry the rates. cascadia's raw completions route answers in one piece at the end, so the client has no piece
timing: the rates are the server's own lines, `task done ... tokens=N elapsed_s=X tok_s=Y`, which the client's wall
times match. Tokens a second.

| | here, 03:15–03:19 | cascadia's published figure, a B390 | the port | B-Line |
|---|---|---|---|---|
| prose, 43 prompt tokens | 128 tokens in 19.08 s; 6.71 | 7.3 | 6.9–7.3 | 7.5–7.6 |
| cjk, 39 | 18.71 s; 6.84 | none | 6.9–7.3 | 7.5–7.6 |
| prose again, 256 tokens | 36.4–37.4 s; 6.84–7.03 | none | | |
| 2 and 4 streams at once | queued, one after the other: four answers of 256 tokens in 111 s | none | one slot | one slot |
| 2,392 prompt tokens | first token 5.121 s; 467 | 425–527 to 16K | 407–1,048 | 793–877 |
| 8,754 | 11.690 s; 749 | | | |
| 32,828 | 58.885 s; 557 | 417 at 32K | | |

### Reproduce

```bash
systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/measured-round/chain.sh NAME ~/local/inference/scripts/b390-cascadia ovgenai
```

## The engines evaluated beside the two kept, in one table (2027-01-01 and 2027-01-02)

Five engines, each in the sections above and in `engines.md`; every figure is this machine's, on mains, through
`scripts/measured-round/round.py` on this repository's golden prompts, cascadia's from its own lines. Tokens a second;
the drafter's figures are prose / code / cjk. None of the weights are the port's or B-Line's, so against them every row
is a placement, not a round. The five engines and their packs were removed on 2027-01-02 (`models.md`, "The cleanup of
2027-01-02"): the Reproduce blocks of their sections want the engine built and the pack fetched again first, as each
section in `engines.md` tells.

| Engine | Model and pack | Plain decode | With a drafter | The prompt pass | Several streams | Resident GiB | Verdict |
|---|---|---|---|---|---|---|---|
| Sybil's SGLang XPU recipe | Ornith-1.5-35B-A3B, EXL3 4 bpw, 19.8 GB | 35.1–35.7 | 47.2 / 55.4 / 36.5 | 1,124–1,497 at 2.4K and 8.8K; 1,886–1,929 at 32K | 4 streams: 86.5 plain and 99.5–101.8 drafted, while all decode | 23.2–24.3 | a candidate, for concurrency |
| Strata | Inkling-2-Mini SQ-20, 19.4 GB | 12.0–12.3 on its default path; 16.2–17.1 on its fast set | the fault, on the default path; 38.6 / 32.2 / 14.9 on the fast set | 51–72; 66–107 | one at a time | 19.6–22.6 | not a candidate; Qwen4-35B-A3B does not load |
| lunatic-local 0.9.0 | Qwen4-35B-A3B UD-IQ4_XS, 20.5 GB and its PLE table | 30.8–33.0 | 32.1 / 59.3 / 31.4 | 968–1,089 | four slots: 71.9 while all decode, 56.8 aggregate | 20.9–27.0 | behind SGLang on both; a small pack |
| OpenVINO GenAI 2027.0, a nightly | Intel's Qwen4-35B-A3B int4, 31.7 GB | 27.6–29.4 | 33.9 / 42.9 / 33.9 | 741–1,058 | fails on two requests at once | 19.8–34.6 | not a candidate |
| cascadia 0.2.7 | Intel's Qwen3.8-27B int4, 16 GB | 6.7–7.0 | none on its serve route | 467–749 | queued | 15.4–18.1 | not a candidate |

The two kept engines on the same models, for scale: on Qwen4-35B-A3B the port 34–36 plain, 39 / 168 / 68 with its MTP
head and 2,200–2,500 on the prompt pass, B-Line 28.8–32.6, 40.7–68.9 and 2,000–2,600; on Inkling-2-Mini the port
23.1–24.9, 45.8 / 47.8 / 23.6 and 1,241, B-Line 18.2–18.7, 12.9–38.8 and 562; on Qwen3.8-27B the port 6.9–7.3 and
407–1,048, B-Line 7.5–7.6 and 793–877 (`README.md`). So none of the five replaces either on its own model, and two are
worth a second look for what neither kept engine has given this card: several streams decoding at once, Sybil's recipe
at 86–102 tok/s and lunatic-local's at 72.

What the five have in common, as measured here:

- **The bare code prompt ends at once** on lunatic-local's and cascadia's weights: the model's first greedy token is its
  end-of-text (`engines.md`, their sections). lunatic-local's round takes the prompt with a trailing newline; cascadia's
  rates are of prose and cjk.
- **One SIGTERM stopped every one of them when idle**, in 0–8 s; the pool each leaves behind it took back at its next
  start, drain or no drain (`memory.md`). One GPU fault, Strata's drafter on its default path, and one process of this
  repository's own server killed with the GPU still (`engines.md`, both sections).
- **The matrix unit is on in all five** (`xmx.md`), and none reaches the port's prompt pass with it: the nearest is
  Sybil's recipe at 1,929 tok/s at 32K against the port's 2,200–2,500 on shorter prompts.

## Upstream B390 reference points (history: `~/local/src/xpu-serve/model_recipes.md`, gone with the clone)

Upstream measurements, not local runs; useful for sanity checking:

- Qwen3.8-27B q4 GPTQ pack on Arc B390: decode 6.9 tok/s plain; 18 tok/s MTP k=5;
  DFlash2 k=7 20 tok/s; prefill 460 tok/s.
- Same with `--group 128` q4 pack: 20 tok/s MTP, 23 tok/s DFlash2.
- Qwen3.8-27B unsloth GGUF Q4_0 on B390: 6.4 tok/s plain; 17.4 tok/s MTP k=6 (17.2 at k=5).
- Qwen4-35B-A3B q4 pack on B390 (30 GB RAM upstream): decode 36 tok/s plain, 55 tok/s MTP k=2,
  prefill 639/728 tok/s.
- Qwen3.8-27B optimized recipe recommends `--spec-k 5` on B390; the GGUF recipe notes Q4_0 with
  `--kv-dtype i8` fits 128k on a 24 GB card, and `turbo4` fits all 262,144 tokens.
- Qwen3.8-27B `--group 128` converted packs decode ~13% faster on B390 but are a different
  format/workflow than the installed Unsloth GGUFs.

## Reproduce local measurements

The commands of the removed engines (xpu-serve, inferzero, Gemma 4) that stood here went with their scripts and
models on 2026-12-28. Each section above carries the commands of its own comparison.

```bash
# B-Line on the three golden prompts (qwen4-plain | qwen4-mtp | muse-plain | muse-dblaze), in a unit of its own
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/b390-bline/three_prompts.sh NAME qwen4-plain qwen4-mtp

# B-Line's own quick suite against one server the script starts and stops (SCENARIOS=prefill,deep-decode: those only)
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/b390-bline/bench_quick.sh qwen4-mtp

# Muse on the skip-tail: the server at the defaults and with XEN_MUSE_PF_SKIP_TAIL=0, the bits compared
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
  ~/local/inference/scripts/b390-bline/muse_skip_tail.sh NAME

# the port against B-Line on Qwen4-35B-A3B in one period, each step in a unit of its own, then the tables
for step in port bline portserve bline2; do
  systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
    ~/local/inference/scripts/b390-bline/compare_port.sh NAME $step
done
~/local/inference/scripts/b390-bline/compare_port.sh NAME report

# B-Line's correctness suite against either server: qwen4-mtp (B-Line) | port-qwen4 (the port, on port 8093)
systemd-inhibit --what=idle --mode=block -- systemd-run --user --scope -p OOMPolicy=kill -- \
  env SCENARIOS=quality,needle,repeat,structured,tool-calls \
  ~/local/inference/scripts/b390-bline/bench_quick.sh port-qwen4
```

Use `~/local/bin/gpu-mem-status` before and after runs to track `MemAvailable`, `GPUActive`,
`GPUReclaim`, and swap.
