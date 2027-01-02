# Engines, launchers, and source findings

Last updated: 2027-01-02.

> **2026-12-28: xpu-serve, inferzero and XeMaya were removed** at the user's request, with their sources, installs,
> caches, launchers and the models only they read (every GGUF). Only the port (intel-arc-inference-server) and B-Line
> are installed; SGLang by Sybil's recipe was too, in a container, from 2027-01-01 to 2027-01-02 (below). Their
> sections below are kept as history; nothing in them can be run, and their scripts, prompts
> and logs (`scripts/q6/`, `scripts/inferzero/`, `gemma4_*.sh`, `gguf_header.py`, `prompts/`) were removed the same
> day. The xpu-serve note on stopping an engine ("Stopping the server") still applies as a lesson.

> **2027-01-02 12:33–12:39: the five engines evaluated below are gone**, at the user's request: their packs, their
> installs and images, their caches, and `/tmp/opencode` with the clones the Evidence lines name (`models.md`, "The
> cleanup of 2027-01-02"). Their launchers in `bin/` and their scripts under `scripts/` stay as the record of how each
> was built and run, and run nothing. Their five sections are history.

## xpu-serve (fast path; removed 2026-12-28, history)

Installed at `~/local/xpu-serve/bin/xpu-serve` (version `0.4.0`). The wrapper
`~/local/bin/xpu-serve` sources `/opt/intel/oneapi/setvars.sh` then execs the binary.

### Qwen3.8 launchers

`~/local/bin/run-qwen38` — Q8_0 default:

| Variable | Default | Notes |
|---|---|---|
| `MODEL` | `~/local/models/Qwen3.8-27B-GGUF/Q8_0/Qwen3.8-27B-Q8_0.gguf` | Path to GGUF |
| `CTX` | `65536` | Deliberately below native 262,144 because Q8_0 does not fit full context here |
| `PORT` | `8080` | Server port |
| `SPEC` | `mtp` | `off` disables speculative decoding |
| `SPEC_K` | `7` | Max drafts per round |
| `ADAPTIVE` | `1` | Adds `--spec-adaptive` |
| `KV_DTYPE` | `i8` | KV cache format |
| `VISION` | `0` | Adds `--no-vision` unless `1` |
| `MTP` | unset | Optional separate MTP/draft GGUF; embedded head is used otherwise |

`~/local/bin/run-qwen38-q4` — Q4_0 wrapper:

- Sets `MODEL` to the Q4_0 GGUF and `CTX=262144`, then execs `run-qwen38`.
- Inherits all other overrides from `run-qwen38`.
- Passes extra CLI args through to `xpu-serve serve`.

Examples:

```bash
~/local/bin/run-qwen38-q4
CTX=65536 ~/local/bin/run-qwen38-q4          # lighter context
PORT=8081 SPEC=off ~/local/bin/run-qwen38-q4 # plain decoding, other port
```

### Gemma 4 launcher

`~/local/bin/run-gemma4` — Gemma 4 26B-A4B IT QAT, Unsloth `UD-Q4_K_XL` GGUF, through xpu-serve
(text only unless `MMPROJ` is set). Unlike the Qwen GGUFs, this file carries no draft head:
Gemma 4's drafter is a separate `gemma4-assistant` GGUF, passed with `--drafter`.

| Variable | Default | Notes |
|---|---|---|
| `MODEL` | `~/local/models/gemma-4-26B-A4B-it-qat-GGUF/UD-Q4_K_XL/gemma-4-26B-A4B-it-qat-UD-Q4_K_XL.gguf` | Path to GGUF |
| `DRAFTER` | `~/local/models/gemma-4-26B-A4B-it-qat-GGUF/mtp/mtp-gemma-4-26B-A4B-it.gguf` | The assistant drafter |
| `CTX` | `262144` | Native context; it fits here because only 5 of 30 layers keep full-length KV |
| `PORT` | `8080` | Server port |
| `SPEC` | `mtp` | `off` disables speculative decoding |
| `SPEC_K` | `2` | Drafts per round; upstream's value for 26B-A4B |
| `ADAPTIVE` | `0` | `1` adds `--spec-adaptive` |
| `KV_DTYPE` | `i8` | KV cache format |
| `MMPROJ` | unset | Optional vision tower GGUF; without it the server gets `--no-vision` |

Extra arguments are passed to `xpu-serve serve`. The first start imports the GGUF and the drafter
into packs under `~/.cache/xpu-serve` (about the files' size again on disk).

```bash
~/local/bin/run-gemma4
CTX=65536 ~/local/bin/run-gemma4
~/local/bin/run-gemma4 --prefill-chunk 2048
```

### Stopping the server

**Stop xpu-serve only when its GPU is idle, with `~/local/bin/stop-xpu-serve`.** The engine
installs no signal handler: Ctrl-C or `kill` ends it at once and the GPU driver tears down
whatever was in flight. On this machine that faulted the GPU every time it happened while the
engine was busy (2026-12-24, Gemma 4, kernel journal): a page fault `VM_NOT_IN_FAULT_MODE` from
the dying process's engine, then an engine "CAT error" and reset. After each blitter fault the
engine stayed wedged until something else happened: once until a later job timed out (about 2
minutes), once until a suspend/resume re-initialised the GPU. A server started on the wedged
engine hangs before loading its weights, then spins at 100 % CPU in teardown until killed.

| How the server was stopped | GPU faults |
|---|---:|
| Within ~10 ms of a reply (a script) | 2 of 7, blitter (`bcs`): it copies the sliding windows to host memory after a reply |
| 2 s or more after the last reply | 0 of 5 |
| 1.5 s into a generation | 1 of 1, compute engine (`ccs`), reset at once |

- The kernel journal has no such fault from the 2026-12-23 sessions (Qwen3.8, Qwen4). A process
  that ends by itself (`bench`, `run`) tears down through the engine's own code and has not been
  seen to fault. The hazard is killing a process whose GPU work is still running.
- `stop-xpu-serve [--port N]` reads the kernel's per-process GPU cycle counters for the server
  (`/proc/<pid>/fdinfo`, `drm-cycles-*`), which advance only while the GPU runs its work, waits
  until they have been still for 2 s, sends SIGTERM, and reports any kernel fault line. A server
  still busy after 15 minutes is left running (exit status 1) unless `--force` is given;
  `--status` only reports. It never sends SIGKILL.
- After a stop the engine's GPU memory sits in `GPUReclaim` (18.7 GiB after Gemma 4 at full
  context). Run `~/local/bin/gpu-reclaim-pressure` before the next large load or benchmark.

### Relevant xpu-serve options

- `--spec mtp`, `--spec-k N`, `--spec-adaptive`: speculative decoding with the model's MTP head.
  Adaptive picks 1..`N` drafts per round from acceptance and measured round cost.
- `--spec dflash --drafter <pack>`: z-lab's DFlash 2 block drafter (its recipe for Qwen3.8-27B: a q4 pack of its own,
  `~/local/models/Qwen3.8-27B-DFlash2-q4`; `--spec dspine` wants Tencent's original drafter, which is not on disk).
  Measured 2026-12-28 on the three golden prompts: 11.8 / 31.4 / 8.7 tok/s, level with the MTP head on prose and
  code (`benchmarks.md`, "Q6_K against the Q4_0"). Its request lines do not say how many drafts were kept.
- `--kv-dtype auto|i8|turbo4|turbo3|turbo2|i8:turbo4`:
  - `auto` = f16 KV cache.
  - `i8` = int8 KV; used by local launchers.
  - `turbo4`/`turbo3`/`turbo2` = lossy TurboQuant formats; reduce memory further at some
    accuracy/speed cost.
- `--ctx N`: reserves the KV cache for the whole context at load time.
- `--no-vision`: keeps Qwen3.8 text-only (avoids loading a vision tower).
- `--spec-k 7` is a **maximum** with adaptive; fixed k=5/6 is also viable.
- Upstream B390 recipe (`model_recipes.md`) recommends `--spec-k 5` for Qwen3.8-27B chat use;
  local short-bench sweeps favored fixed k=6 and adaptive max-k=7. Acceptance is text-dependent,
  so keep adaptive enabled unless testing a fixed count.

### Memory behavior found in source

- GGUF import is cached as a pack under `~/.cache/xpu-serve/`. Serving a path imports once.
- `src/util/mmap_file.cpp`: pack loading uses `mmap(..., PROT_READ, MAP_PRIVATE, ...)`.
- `src/backend/sycl/sycl_backend.cpp`: device buffers are allocated with `sycl::malloc_device`
  and are separate from the mapped pack.
- Therefore the process can have both the mapped pack pages and a full GPU-visible weight copy.
- No supported flag found to avoid the pack mapping/device copy; account for both in memory planning.

### Upstream B390 reference numbers

From `~/local/src/xpu-serve/model_recipes.md`, gone with the clone (upstream measurements, not local tests):

- Qwen3.8-27B on Arc B390, q4 GPTQ pack: plain 6.9 tok/s; MTP k=5 18 tok/s;
  prefill 460 tok/s.
- With `--group 128` q4 pack: MTP 20 tok/s, DFlash2 k=7 23 tok/s.
- Qwen3.8-27B GGUF Q4_0 on Arc B390: 6.4 tok/s plain, 17.4 tok/s with MTP k=6
  (17.2 at k=5).
- `--group 128` on `convert` gives faster decode on B390, but the local launchers use the
  Unsloth GGUF imports, not converted packs.

These upstream numbers use different packs/prompts (and upstream's B390 system had 30 GB RAM),
so compare them only directionally with the local measurements in `benchmarks.md`.

## inferzero (budget-aware engine; removed 2026-12-28, history)

- Binary/symlink: `~/local/bin/serverz`
- Source: `~/local/src/inferzero/`, a clone of `rizagp/inferzero`, at the tag `2026.12.28.01` (`29f6b09e`, detached
  HEAD) since 2026-12-28 (`bee7e88b` on `main`, 2026-12-26, before; `146a54a`, 2026-12-22). The launchers point into
  `~/local/inferzero/`, a copy of the clone without `.git` with the programs built in place: `./build.sh` in the clone
  (about 200 s, nine programs, g++ and nothing else), then `rsync -a --delete --exclude=.git ~/local/src/inferzero/ ~/local/inferzero/`.
  To update: `git fetch origin --tags` and `git checkout <tag>` in the clone (no longer a `git pull`), build, rsync.
- Qwen4 launcher: `~/local/bin/run-inferzero` (defaults to Qwen4-35B-A3B, port 8090, `--mtp`
  and `--ctx 250000`; override `MODEL`/`CTX` for other models or call `serverz` directly).
- Qwen3.8 server invocation used for tests:

```bash
~/local/bin/serverz \
  -m ~/local/models/Qwen3.8-27B-GGUF/Q4_0/Qwen3.8-27B-Q4_0.gguf \
  --ctx 262144 --mtp --port 8090
```

or `--ctx auto --mtp` to let inferzero select the context.

### Memory behavior found in source

- `src/platform.h`: GGUF is mapped read-only with `mmap(..., PROT_READ, MAP_PRIVATE, ...)`.
- On Linux, `trim_working_set()` is a no-op; mapped file pages can remain in process RSS for the
  server lifetime. They are clean, reclaimable file cache, not anonymous memory growth.
- `src/platform.h` also has `release_mapped()` using `madvise(MADV_DONTNEED)` for specific passes.
- inferzero plans iGPU memory using a conservative Linux budget rather than the driver's reported
  near-total RAM share (details and formula in `memory.md`).
- `--fast` is for Qwen4 / Qwen3.8 Flash Next fast mode, not the Qwen3.8-27B path tested here.
- `--faster-precise` is Qwen4-specific.

### inferzero observed fit/spill behavior

On Q4_0 at full 262,144 context with MTP, the earlier low-budget state caused host weight spill:

- `/props` reported GPU total 23.31 GiB against a 24.0 GiB device budget.
- **1.35 GiB of weights spilled to host**, process RSS ~15.5–15.7 GiB (mostly mapped file pages).
- `GPUActive` ~26.0–26.6 GiB; `GPUReclaim` ~4.25 GiB; `MemAvailable` ~28.3 GiB afterward.

With `--ctx auto --mtp`, inferzero chose **249,856** tokens and ran without that reported spill.

### Stopping it

One SIGTERM, two seconds or more after the last reply, as for xpu-serve: with no request running the server ends at
once (exit status 143), and the kernel journal showed no GPU fault on the four stops of 2026-12-26. Its memory then
sits in `GPUReclaim` (about 43 GiB after a start that kept the decoded weights resident), so drain the pool before
the next large load (`gpu-reclaim-pressure`).

### The update of 2026-12-26

`146a54a` to `bee7e88b`: 4,411 commits and 309 files in four days, the tip 70 commits past the release
`2026.12.25.01`. What matters here:

- **The build is as before:** the default program set and the compile flags are unchanged, and the server takes the
  same `--ctx`, `--mtp`, `--host` and `--port`. Two compiler warnings, both in the Whisper engine, which nothing here
  runs.
- **The iGPU budget counts the driver's pool** since upstream's 2026.12.24.01 (`memory.md`): the share is planned on
  `MemAvailable + GPUReclaim`, so a pool left by an earlier run no longer shrinks it.
- **The first start after an update compiles the kernels again:** 199 s to ready against 125 s on the next start
  (battery), 178 files written to `~/.inferzero/kernels`.
- **Under the `xe` driver a token's kernels still go one call each:** the recorded lists (`ARC_BATCH=64`, fewer submits
  a token) are on by default only under `i915`.
- **A stop while kernels compile ends the program cleanly** (Linux), where before the driver's compiler could take
  the signal.
- **With a share of 46 GiB the server keeps the decoded weights resident for the prompt pass** at any context
  ("W8 resident": 23.25 GiB of system RAM beside the model's 14.95 GiB), so even `--ctx 8192` holds 43.6–44.9 GiB
  and leaves the host 10.5–11.9 GiB. `--budget 0` gives the resident copy back; the prompts then decode the weights
  each time.
- **`--mtp` takes the head from inside the GGUF** (0.94 GiB in `/props`); no file beside the model is needed.

Speeds on the three golden prompts, before and after the update: `benchmarks.md`, "inferzero on the three golden
prompts".

### The update of 2026-12-28

`bee7e88b` to the tag `2026.12.28.01` (`29f6b09e`): 441 commits, built on mains. 201 s for the nine programs (one
warning, in the Whisper engine) in an `OOMPolicy=kill` scope under `systemd-inhibit`; the rsync left no difference
between the clone and `~/local/inferzero/`. The flags the launchers pass (`-m`, `--ctx`, `--mtp`, `--port`) are
unchanged. **Measured on it the same evening** (Qwen3.8-27B Q4_0, context 65,536; `benchmarks.md`, "Q6_K against
the Q4_0"): the first start compiled the kernels again (ready in 160 s, the next in 101 s); plain 6.8–6.9 tok/s
against 5.6–5.8 recorded on `bee7e88b`; the MTP head 11.8 / 29.3 / 8.9; a 14,544-token prompt read at 710 tok/s with
the resident copy. `--dflash DIR` loads z-lab's DFlash 2 beside the MTP block and picks one per step: on the three
golden prompts DFlash 2 took 0–4 steps a request, so the result is the MTP row's, and the weights then ran just in
time (`memory.md`). What upstream says changed, for this GPU (the release
notes, `.github/release-notes/2026.12.28.01.md` in the clone):

- **The graphics cards' faster kernels are on by default for iGPUs with XMX, the B390 named among them.** Measured
  upstream only on an Arc 140T (Qwen4 UD-Q4_K_XL in Fast: a 4K prompt at 846–848 tok/s instead of 653–656); the B390
  is unmeasured, and issue #126 is the thread where the maintainer asks for its numbers.
- **Qwen4's default mode (Balanced) keeps a rotated int8 KV cache by default on every GPU with XMX.** Upstream: "about
  as accurate as before, not identical", so the Qwen4 answers recorded on `bee7e88b` do not reproduce on this build.
- **The sparse attention of Qwen4 and Flash Next** selects its keys over many work-groups by default on 16-lane iGPUs
  from 32,768 tokens (`ARC_QSA_PAR`); measured upstream on NemoChonk only (46.6 to 38.0 ms a token after 135K).
- **The experts kept in RAM stop growing when RAM runs short**, and a failed SSD read no longer ends the start.
- **The programs carry a checksum of `zero/kernels`** (`build.sh` through `scripts/kernels-sum.sh`) and warn at a
  start when that folder is not the one they were built with: the whole clone is copied, as the rsync does.
- **Gemma 4 does not run in this release** (its code is being rewritten for the QAT Q4_0 files; `run-gemma4` goes
  through xpu-serve).
- **Weight types:** `Q1_0` added, nothing else changed. The loader reads `Q5_0`, `Q5_1`, `Q5_K`, `Q6_K`, `Q8_0` and
  `Q8_1` as they are and refuses `Q8_K` by name. Both files run here already hold `Q5_K` and `Q6_K` tensors, and the
  27B's "Q4_0" file a `Q8_0` tensor too. The 27B's `Q8_0` file on disk is pure `Q8_0` (27.04 GiB, 866 tensors by the
  new build's `gguf_dump`), not tried: about 27 GiB of weights in the GPU's share against 15 for the "Q4_0" file.
  The `UD-Q6_K` (20.47 GiB) was tried the same day: no resident copy fits beside it, so 4.0–4.5 tok/s plain
  (`benchmarks.md`, "Q6_K against the Q4_0").

## XeMaya (Arc-native MoE engine, verified on B390; removed 2026-12-28, history)

- Install: `~/local/xemaya/` (release **0.3.1**, engine `strata xe0.2.8-1`, icpx 2026.2 contrib build;
  commit `65de36ee`). This is the latest upstream release (Jumbomuffin777/XeMaya).
- Launcher: `~/local/bin/xemaya` (wrapper for `xemaya.sh`) and `~/local/bin/run-xemaya`
  (Qwen4-35B-A3B UD-IQ4_XS, default `CTX=250000`, `--kv int8`, `--prompt-chunk 4096`, port 8095;
  override `MODEL`, `CTX`, `PORT`, `XEMAYA_KV`, `XEMAYA_PROMPT_CHUNK`; extra args pass to the
  server). `XEMAYA_PROMPT_CHUNK=auto` passes no chunk and leaves the choice to the engine
  (the largest the free memory lends, up to 32,768: about 20 GiB more GPU memory at launch for
  ~10% faster long-prompt prefill). Do not use `0`: that selects the slow decode-window prompt
  path.
- Fork of XeStrata (itself a Strata port) targeting **Project Maya's models**: GLM-5.3-Flash,
  DeepSeek-V4.1-Flash, Qwen3.8-Flash-Next plus experimental Qwen4-35B-A3B (`qwen4exp`) and Inkling
  2 Mini. Native SYCL/Level Zero with XMX paths, expert tiers (VRAM/RAM/SSD), MTP drafting.
- Configs/tokenizers live under `~/.local/share/xemaya/configs/`; generated by
  `~/local/xemaya/xemaya.sh models <dir>`.
- `~/local/xemaya/xemaya.sh doctor` and `selftest` both pass on the B390 (integrated, Level Zero,
  host/device USM, FP64, subgroups 16/32).

### Integrated-GPU (UMA) handling

Unlike Project Maya itself and TensorFold, XeMaya explicitly supports integrated GPUs:

- `docs/DETAILS.md`: an iGPU's free memory is counted as the smaller of the runtime report and
  Linux `MemAvailable` **less 6 GiB** headroom (`STRATA_UMA_HEADROOM_GIB` changes the 6).
- GPU selection prefers a discrete card when several exist (`docs/XE.md`); with only the B390 it is
  chosen automatically (`doctor` lists it as ordinal 0).
- IGC 2.25–2.31 miscompile workaround is automatic (`IGC_EnableGEPSimplification=0`); CachyOS ships
  IGC 2.44.5, outside the affected range.

### B390 measurements (2026-12-23)

`run-xemaya` with UD-IQ4_XS and `--kv int8`:

- CTX 16384: `GPUActive` 34.0 GiB, `MemAvailable` ~26.6 GiB. CTX 65536: `GPUActive` 46.2 GiB,
  `MemAvailable` ~14.4 GiB.
- Prefill 232.8 / 324.4 / 349.5 tok/s at 2.1K / 9.6K / 35.8K-token prompts; drafted decode
  34–36 tok/s after long prompts; 100% expert-cache hit; accurate summaries of the documents.
  These used the engine's largest prompt chunk (32,768); the launcher now defaults to 4,096,
  which measured 209 / 259 / 267 tok/s and 20–31 tok/s decode in the same later period as
  211 / 290 / 303 tok/s for the large chunk (`benchmarks.md`).
- Short prompts (43 tokens) report 32–75 tok/s prefill, which is fixed per-request cost, not
  throughput. The batched prompt path needs thousands of tokens to show its speed.
- On the same text xpu-serve prefills ~2.3× faster (table in `benchmarks.md`).
- Release notes cover only discrete Arc Pro (B70/B65/B60); these are our own integrated-GPU
  measurements. The iGPU prefill is in line with the upstream B60 record for the same file
  (309.5 tok/s at 32.7K tokens).
- Drain a stale `GPUReclaim` first (`~/local/bin/gpu-reclaim-pressure`, see `memory.md`): the
  resident expert tier is sized from `MemAvailable − 6 GiB`.

### Memory layout (where the VRAM goes)

Measured 2026-12-24 on Qwen4-35B-A3B UD-IQ4_XS, CTX 65536, `--kv int8`, by running
`engine/strata --serve` directly so its load plan is visible (`serve/server.py` relays only some
lines and keeps no engine log):

- **Weights on the GPU: about 18.5 GiB**, the same as xpu-serve's 18.9 GiB. All 10,496 experts
  (256 × 41 layers, 16.77 GiB) sit in a VRAM tier; `expert cache 100.0% hit` while serving.
- **The 10.73 GiB n-gram table is not uploaded.** Shard 2 of the GGUF is one tensor,
  `per_layer_token_embd.weight` IQ4_NL `[128 × 160,003,584]`; the engine reports it "read from
  the mapping a token at a time". xpu-serve leaves it out of device memory too.
- **The difference is a batched-prefill arena.** "prompt chunks of N tokens (the largest the tier
  lends, `--prompt-chunk` sets it)": about **0.70 MiB of VRAM per chunk token**, allocated at
  start whether or not a long prompt ever arrives. The default N is the largest the free memory
  allows, up to 32,768, so the footprint depends on how much was free at launch:

| Prompt chunk | CTX | GPUActive at READY | `MemAvailable` at READY |
|---:|---:|---:|---:|
| 32,768 (engine default when ~53–56 GiB was available) | 65,536 | ~46.3 GiB | ~13 GiB |
| 16,384 (engine default when ~44 GiB was available) | 65,536 | ~35.0 GiB | not measured |
| 4,096 (`--prompt-chunk 4096`, the launcher's default) | 65,536 | ~26.4 GiB | ~33 GiB |
| 32,768 (engine default, 56.5 GiB available) | 250,000 | **~49.2 GiB** | **~11 GiB** |
| 4,096 (the launcher's default) | 250,000 | **~29.2 GiB** | **~31 GiB** |
| xpu-serve, same model | 65,536 | ~22 GiB | ~37 GiB while serving |

`GPUActive` is system-wide and includes the desktop's ~1.5 GiB. At the old default's 250,000
setting the kernel had already evicted 11 GiB of page cache to fit the arena.

- Host side at READY the engine process is small (RSS 2.4–2.6 GiB, mostly file-backed); the
  table pages in as rows are used.
- `~/local/bin/run-xemaya` defaults to `--prompt-chunk 4096` (since 2026-12-24).
  `XEMAYA_PROMPT_CHUNK=N` sets another chunk and `auto` restores the engine's choice. The speed
  cost of 4096 is in `benchmarks.md`.

### Project Maya (upstream, not usable here)

`mw00/project-maya` is the CUDA/HIP/Metal engine whose GGUF quants XeMaya serves. Its Intel Arc
backend is a **preview** for discrete A/B-series cards on Windows or WSL2, explicitly
"Integrated Intel graphics are not supported", and tested only on an Arc B580. Not viable on this
CachyOS Linux machine; use XeMaya for the Maya quantisations instead.

## intel-arc-inference-server (B390 port, 2026-12-24)

A from-scratch C++ LLM server with hand-written Level Zero kernels (OpenCL C compiled ahead of time with `ocloc`), by
Jürgen Kozyrev. v1.13.0 when it came here, 1.15.0 from 2026-12-27, 2.0.0 from 2026-12-30, 2.1.0 and 2.2.0 from
2027-01-01, on its own branch; AGPL-3.0-only or commercial. It reads its own GPTQ safetensors exports, not GGUF. As
shipped it refuses the B390: a device-id table, binaries for one die, and a memory plan for a card with VRAM of its
own. It runs here on a branch of three commits and one line: over 1.15.0 until 2026-12-30 (`b390-port`, eight commits
until the re-cut of 2026-12-25), and over 2.0.0 to 2.2.0 since (`b390-port-2.0`), built for this die. It reads, of the
models on this machine, Qwen3.8-27B, Qwen4-35B-A3B, Muse Glimmer 1.5, Inkling 2 Mini and the two d1 releases;
Qwen3.8-Flash-Next, which it also reads, is not here (`models.md`).

- **Source and build:** `~/local/src/intel-arc-inference-server`, branch `b390-port` on upstream `87409661`
  (on the fork `aglyzov/intel-arc-inference-server` since 2026-12-26, not on upstream), built with
  `-DB70_OCLOC_DEVICE=ptl-h`. Rust is needed for the tokenizer (installed from Arch's `rust`). The commits, and what
  each one is needed for: `port-b390-notes.md`. Until the third rebase (2026-12-27) the base was `5941441`. Since
  2026-12-30 the clone is on `b390-port-2.0`, the same three commits, the golden test's line and the page's figures
  over 2.0.0 to 2.2.0: on `cdf51dee` as `99fd2ef4`, `bf356b6f`, `f691637b`, `65eeef9a` (the fork's), since 2027-01-01
  on `bce73ee4` as `518d23bc`, `2711c22b`, `27e8a717`, `b0e9a8a3`, `df2cfec5` (the fork's `b390-port-2.1`, since 14:37
  and 15:55), and since 2027-01-01 on `5772282f` (2.2.0) as `d6c1bac1`, `4730687b`, `c20ae667`, `271e5a26`, on the
  fork as `b390-port-2.2` (since 17:39); `build/`'s binary is `271e5a26`'s (`port-b390-notes.md`, "The fourth rebase",
  "The rebase onto `7b112044`", "The fifth rebase", "The sixth rebase"); `b390-port` keeps 1.15.0's.
- **Programs:** `build/src/cli/b70-decode` (greedy from token ids, `--bench`, `--profile`) and
  `build/src/cli/b70-serve` (OpenAI- and Anthropic-compatible APIs, `--port 8000` by default).
- **Models:** the project's Qwen3.8-27B export in `~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/`
  (20.06 GB) and its DFlash 2 drafter in `~/local/models/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/`
  (1.22 GB), each downloaded with a script in `~/local/inference/scripts/` that checks every file against a
  SHA-256. A Hugging Face cache layout of 8 KB per repository at `~/local/models/hf-cache/` points at them:
  the engine looks a repo id and a drafter up under `HF_HOME`, and the launcher sets
  `HF_HOME=~/local/models/hf-cache`. With the drafter there, `--spec auto` uses it.
- **Launcher:** `~/local/bin/run-b70-qwen38`. The uncensored compressed-tensors pack of `models.md` since 2026-12-29
  (`~/local/models/b-line/Qwen3.8-27B-Uncensored-W4A16-AutoRound/`, 18 GiB, read as it is: its layout converted
  exactly to the engine's GPTQ layout at load; `MODEL=` the export above, the default until then; `benchmarks.md`,
  "The uncensored pack on the port"). **On 2.0.0 the pack does not load:** its loader refuses compressed-tensors
  checkpoints by name (`docs/02-formats.md`), so since 2026-12-30, at your word, the launcher's default is the
  export, and the pack is `MODEL=` on a 1.15.0 build; no converter from the pack exists (`port-b390-notes.md`,
  "The fourth rebase"). The cap came to 40 the same day: on 2.0.0 the planner spends what the cap leaves on
  prefill scratch, and 48 held 51.5 GB by the limit and left the host 5.30 GiB with the server idle (16.35 GB of
  it scratch; `scripts/b390-port/ctest/v2/launcher_check.out`), while 40 holds 42.9 GB and leaves 9.31 GiB, ready
  in 15 s (`launcher_check_40.out`; `memory.md`, the checklist's item 4). Defaults: `CTX=150016` since
  2026-12-28, `MAX_VRAM_GB=40` since 2026-12-30 (48 from 2026-12-28), prefix
  cache 4 GiB (`CTX=65536`, no cap and the cache on `auto` until that day), port 8093 on
  127.0.0.1, `SPEC=auto` (the DFlash 2 drafter, up to 7 drafts; `mtp` is the model's own head, up to 3;
  `off`), bf16 KV cache, one request at a time, and `--vision on` since 2026-12-29 ("Images" below). Overrides: `CTX`
  (a number, a multiple of 256, or `auto`
  for the largest that fits, up to 262144), `MAX_VRAM_GB` (the most the server may hold in all; empty: no cap),
  `PORT`, `HOST`,
  `SPEC`, `PREFILL=l0-int8` (the int8 prompt pass: about 24 GB more, and much faster from 2,000 tokens on),
  `KV=int8` (halves the KV cache), `PREFIX` (prefix cache in GiB), `PREFIX_SPLIT_LAST=1` (for coding agents that
  drop the model's reasoning from the history; off for benchmarks). Extra arguments go to `b70-serve`. It refuses
  to start while another engine runs: `b70-serve`, `b70-decode` or B-Line's `xenithium-server`, found by
  `~/local/bin/engine-running` (since 2026-12-28; until then three of the four port launchers did not look for
  B-Line's server, and B-Line's four looked for nothing). Another DFlash 2 or DSpine drafter by folder, as extra arguments:
  `--spec dflash --draft-model <folder>`, e.g. urakozz's W4A16 export of Tencent's DSpine b16 under
  `~/local/models/` (up to 15 drafts).
- **On 2.0.0 (2026-12-30, mains):** the host tests 406 of 406; the model-free GPU tests 212 of 221 (the nine:
  seven Mistral 5 without the model, `wait_rounds_test` as at 1.15.0, `prompt_order_test` upstream's stale golden
  ids); Qwen3.8's own one-card tests 18 of 19 (`family_copy_drafts_qwen38_2_1_test`: the drafter's draft tree
  differs at one place alone against among others, the generated ids the same); by `--ids` plain 6.9-7.2 tok/s as
  at 1.15.0 and the drafted runs 5-28 % under it, the prompt pass 400-591 tokens/s in bf16 and 905-1,079 in int8
  (`benchmarks.md`, "The port on 2.0.0 on this B390"); the fault shape of `memory.md`'s 01:30 entry holds.
- **On 2.1.0 (2027-01-01, mains):** the host tests 453 of 453 (432 passed, 21 skipped, `HF_HOME` in the
  environment) and 409 of 409 in the CI build (374, 35); the model-free GPU tests 176 of 245 pass, 50 skip for what
  is not here and 19 fail (sixteen `two_cards` tests of models not here, `wait_rounds_test` and `prompt_order_test`
  as at 2.0.0, and `scratch_size_test`: Inkling 2 Mini's draft-tree kernels, new in 2.1.0, take 32 KB of scratch a
  thread where 16 KB are reserved, on the B70's die as on this one, so no drafter for Inkling on this build);
  Qwen3.8's own one-card tests 14 of 19 (four now need reference data that is not here; the one failure the same);
  by `--ids` plain 6.9-7.3 tok/s, the MTP head 9.6-10.1 / 15.6-15.8 / 9.6, the DFlash 2 drafter 15.7 /
  31.0-31.5 / 9.4-9.7, the prompt pass 407-648 tokens/s in bf16 and 924-1,001 in int8 (`benchmarks.md`, "The port
  on 2.1.0 on this B390"); the launcher's plan as on 2.0.0, the host left 8.28 GiB idle; the fault shape holds.
- **On 2.2.0 (2027-01-01, mains):** the host tests 487 of 487 (466 passed, 21 skipped, `HF_HOME` in the environment) and
  443 of 443 in the CI build (408, 35); on the GPU a quick subset: the port's five tests pass, `scratch_size_test`
  fails as at 2.1.0, and `golden_server_test` passes with the port's caps (the server 25.8 GB by the limit, a decoder
  21.5 GB); the launcher's plan as on 2.1.0, the host left 5.74 GiB available idle; the fault shape holds. Not run on
  2.2.0: the model-free suite, Qwen3.8's other tests and the speeds, so every speed and test count above is 2.1.0's.
  On the fork as `b390-port-2.2` since 17:39; #38's comment edited to this state (`port-b390-notes.md`, "The sixth
  rebase").
- **Qwen4-35B-A3B: `~/local/bin/run-b70-qwen4`** (2026-12-27). The project's W4A16 GPTQ export (41 GB with its 21 GB
  n-gram table, read from the drive as each step needs it), `--parallel 1`, context 262,144 by default (`CTX=auto` for
  the largest that fits), `MAX_VRAM_GB=36` and `PREFIX=4` by default since 2026-12-29 (before: no cap, the cache on
  `auto`); the same overrides as above, and `SPEC=dflash` wants the drafter
  named (`--draft-model ~/local/models/Qwen4-35B-A3B-DFlash2-W4A16-g64-AutoRound`). Measured on battery under
  `MAX_VRAM_GB=36` with `PREFIX=4`: plain 33.9-35.6 tok/s, the MTP head 38.8 / 168.4 / 67.9 and DFlash 2 36.8 /
  125.1 / 67.1 on prose / code / cjk; the prompt pass 2,173-2,512 tok/s in bf16 and 2,666-2,827 with
  `PREFILL=l0-int8`; it held 36-37 GiB and left the host 18 GiB (`benchmarks.md`). `b70-decode` serves this model
  plain only. All four port launchers default to port `8093` (8080 until 2026-12-28: another program holds that
   port for good on this machine).
  `DRAFTER=<folder>` names another DFlash 2 drafter (`--spec dflash --draft-model`). The loader refuses a release
  whose config carries `"quantization_config": null`, B-Line's DBlaze-V4 as shipped; the copy
  `~/local/models/Qwen4-35B-A3B-B-Line-DBlaze-V4-for-b70-serve` loads, and is the own export's equal in speed
  (`benchmarks.md`, "DBlaze-V4 in the port"; `port-b390-notes.md`).
- **Muse-Glimmer-1.5-30B: `~/local/bin/run-b70-muse`** (2026-12-28). Meta's INT4 QAT release
  (`~/local/models/Muse-Glimmer-1.5-30B-INT4`, 15 GB) with its own DFlash 2 drafter beside it
  (`Muse-Glimmer-1.5-30B-INT4-assistant`, 1.7 GB, up to 15 drafts a round): `SPEC=dflash` by default, `off` plain,
  `DRAFT=<folder>` another drafter. The trained context, 1,048,576, by default (`CTX=`), and `MAX_VRAM_GB=36` with
  `PREFIX=4` by default since 2026-12-29; with no cap and the cache on `auto`, the defaults until then, the server held
  45.7 GiB and left the host 9 GiB (its prefix cache took 22 GiB). Under `MAX_VRAM_GB=36` with `PREFIX=4` and
  `CTX=40960`, the comparison's settings, 21-23 GiB on short prompts and 37 GiB after a long one; at the trained
  context that cap is computed to hold (about 27 GiB idle, the K/V 4.4 GB) and is not measured. Ready in 23-39 s. The
  other overrides as above. Measured on mains (2026-12-28): plain 7.6-7.7
  tok/s, with the drafter 11.8 / 31.2 / 8.2 on prose / code / cjk; the prompt pass 466-506 tok/s in bf16 and
  1,110-1,349 with `PREFILL=l0-int8`; its drafting changes no id (`benchmarks.md`, "The port against B-Line on
  Muse-Glimmer-1.5-30B"). Its server built a kernel at its first long prompt here (37 s for 3,240 ids, 8.6 s after).
- **Inkling-2-Mini: `~/local/bin/run-b70-inkling`** (2026-12-28). Thinking Machines' release
  (`~/local/models/Inkling-2-Mini`, 20.19 GB: a looped mixture of experts whose experts keep their NVFP4 and MXFP8
  codes) with a drafter: `SPEC=dflash` by default, upstream's W4A16 export of incoai's DFlash 2
  (`Inkling-2-Mini-DFlash2-W4A16-g64-AutoRound`, 0.4 GB; the BF16 release beside it loads too), `mtp` the release's own
  head (DSpark: by `b70-decode` only, the server refuses `--spec mtp` on one card), `off` plain. The trained context,
  1,048,576, by default with the int8 KV cache (`KV=`), and a cap of 40 GiB by default (`MAX_VRAM_GB=` removes it:
  uncapped with the prefix cache on auto the engine pinned 31 GiB first and ran the machine out of memory on
  2026-12-28, `memory.md`); `PREFIX=4` by default since 2026-12-29. Under `MAX_VRAM_GB=36 PREFIX=4 CTX=40960`, the
  comparison's settings, 26.4-27.5 GiB while serving; at the trained context the defaults are computed to hold (about
  35 GiB with the cache, the K/V 8 GiB) and are not measured. Ready in 19-46 s. The other overrides as above. Measured
  on battery (2026-12-28): plain 23.1-24.9 tok/s,
  with DFlash 2 45.8 / 47.8 / 23.6 on prose / code / cjk; the prompt pass 1,354-1,462 tok/s in bf16 and 1,418-1,588
  with `PREFILL=l0-int8`; its drafting changes no id (`benchmarks.md`, "The port against B-Line on Inkling-2-Mini").
- **Images (2026-12-29, on the word "enable the vision paths on all local models that support it"):** all four launchers
  pass `--vision on`, the checkpoint's own vision tower on card 0, so a chat request may carry `image_url` parts (data
  URLs or bare base64; PNG, JPEG, WebP, GIF, BMP). Off, a part is refused before the prompt is built: 400 "image parts
  are refused: this server loads no vision tower (start b70-serve with --vision on)" (read 2026-12-29 12:52, in 29 ms).
  The tower's bytes come out of what `MAX_VRAM_GB` leaves beside the context, and every explicit context still fits:
  Qwen3.8-27B 1.25 GB in 3.3 s (the host left 7.4-7.6 GiB), Qwen4-35B-A3B 1.20 GB in 4.4 s (the card line 38.7 GB, the
  cap; the host left 14.0 GiB), Muse Glimmer 1.5 2.08 GB (16.8 GiB), Inkling 2 Mini 0.81 GB in 3.3 s (14.8 GiB); ready
  in 25-43 s. The check is the engine's own `tools/bench/vision_check.py --url http://127.0.0.1:8093` (stdlib only: it
  draws its images, sends them, counts each request's image tokens against the processor's rule and reads the answers),
  three seeds each on battery, no kernel fault line:

  | model | a token is | 512 x 208 | 1920 x 1080 page | digits read, of 9 | the page's code, of 3 | grid, of 3 | two images, of 3 |
  |---|---|---:|---:|---:|---:|---:|---:|
  | Qwen3.8-27B | a 32 x 32 square, 2 x 2 merged | 96 | 2,040 | 5 | 3 | 3 | 3 |
  | Qwen4-35B-A3B | the same | 96 | 2,040 | 6 | 2 | 3 | 3 |
  | Muse Glimmer 1.5 | 28 x 28 pixels, at most 4,096 | 152 | 2,691 | 7 | 2 | 3 | 3 |
  | Inkling 2 Mini | a 40 x 40 pixel tile, never rescaled | 78 | 1,296 | 9 (4 of them written twice: `24492449`) | 3 | 3 | 3 |

  Every request's image tokens were as predicted; an image seen again is answered from the kept features and the
  prefix cache (`cached 135`). The misses are the models' own reading of the drawn digits, not the engine's: the same
  thumbnail is misread the same way by every model here (`0115` as `9115`, `1907` as `1987`) and by B-Line ("Images"
  under B-Line), and only Inkling, which keeps the page's pixels, reads the `9074` page that Qwen4 and Muse read as
  `9874`. Muse encodes 152 tokens in 0.48 s and the page in 3.7 s, Inkling 78 in 25 ms and the page in 0.37 s. The
  tool's exit was 1 on 11 of the 12 runs: a digits check under its 2-of-3 bar, or the repeat's both-exact. On
  2026-12-29 15:53-15:58, mains, once on each Qwen3.8-27B pack through `run-b70-qwen38`: 5 of 6 on both, digits 2 of 3
  on both (the uncensored pack `0728` as `9728`, its two-image check `6303` as `6383`; the stock export `8688` as
  `9688`, its repeat `0226` as `9226`), the page, the grid and the text right on both (`benchmarks.md`, "The
  uncensored pack on the port").
- **It raises its own victim score** (since 2026-12-28, every launcher of either engine): `oom_score_adj` 1000, so
  that if the machine runs out of memory the kernel kills the engine first and not the desktop (`memory.md`).
- **It does not drain the GPU's pool before starting** (since 2026-12-25): the engine counts the pool
  (`MemAvailable + GPUReclaim`), and a load takes those pages first. Checked over a 21.6 GiB pool: ready in 11 s.
  Until the port's eighth commit (the old numbering, `port-b390-notes.md`: the third of the three since the re-cut)
  it drained the pool first, up to three passes of
  `~/local/bin/gpu-reclaim-pressure`, because the engine then planned on `MemAvailable` alone and a second start
  was refused as "does not fit one card" (`memory.md`).

### Stopping it

Unlike xpu-serve, `b70-serve` handles SIGINT and SIGTERM itself: one Ctrl-C or `pkill -TERM -x b70-serve`
cancels every request at its next decode step or prompt chunk, then shuts the engine down in order and
exits (3–5 s when idle). A second signal ends the process at once without freeing the GPU's memory, so send
one. A stop while idle left no kernel GPU fault line in 12 of 12 tries. One stop landed during the load (a
test script's mistake) and left none either; 13 GPU tests passed right after it. Eight starts were cut short
a few seconds into loading by a check whose reader left early: no fault line, 8 GPU tests passed right after.

Since 2026-12-29 `~/local/bin/stop-engine` does it. It waits until the kernel's per-process GPU cycle counters for
the engine (`/proc/<pid>/fdinfo`, the way `stop-xpu-serve` did) have been still for 2 s, sends the one SIGTERM, waits
for `engine-running` to stop naming it and counts the kernel's fault lines. `--status` only reports; `--force` skips the
wait (the server cancels its own requests); with two engines running it refuses until one is named. An engine still
busy after 15 minutes, or not gone 120 s after the signal, is left running with exit 1: never a second signal. Tested
against copies of `sleep` named like an engine (the same seven cases each time the launchers are checked); its first
stop of a real engine: B-Line on the uncensored Qwen3.8, idle, 2026-12-29 15:05:02, `server: stopped`, gone in 3 s, no
kernel fault line.

Stopped through a launcher, the signal goes to `systemd-inhibit`, which ends first (the launcher's exit status
143) while `b70-serve` shuts down a few seconds later: on 2026-12-27 it was gone within 3 s of the signal on
Qwen4-35B-A3B. A script that starts the next server at once is refused ("another engine is running") unless it
waits for the engine itself.

### What it does on the B390

- Every one of the 8,731 kernel binaries of the first build compiled for `ptl-h` loads natively on this GPU; the
  runtime recompiled none of them. (The build after the rebase has 8,856; its 125 new ones are not censused yet.)
- Qwen3.8-27B loads in 26 s on mains. Plain greedy decoding runs at 6.6–6.9 tok/s.
- By `b70-decode --ids` on mains (2026-12-25, upstream `5941441`, twice, 128 ids over prose, code and cjk): plain
  6.8–6.9 tok/s; with the model's MTP head 10.7, 18.1 and 9.3 tok/s; with the DFlash 2 drafter (K 7) 16.6, 38.8 and
  9.1. The greedy ids with a drafter are the plain run's (`scripts/b390-port/t19_drafter_speeds.sh`).
- **The same on 1.15.0** (2026-12-27, on mains, `scripts/b390-bline/compare/qwen38-1227-2321`): plain 6.5-7.2; the
  MTP head 11.4 / 19.2 / 9.9; DFlash 2 17.5 / 41.2 / 8.6; and DSpine, urakozz's W4A16 export of Tencent's b16
  drafter (`--spec dflash --draft-model <folder>`, K 15), 14.5 / 49.6 / 12.0 tok/s; the ids with a drafter the plain
  run's. Its server on the prompts' text: plain 7.2, the MTP head 11.9 / 27.8 / 10.9 (79 of the 128 code ids by its
  prompt lookup), DFlash 2 16.3 / 37.1 / 9.8, DSpine 13.5 / 40.5 / 12.6. Against B-Line on this model:
  `benchmarks.md`, "The port against B-Line on Qwen3.8-27B".
- **The same text through both servers, one battery period (2026-12-24, 15:25–15:30), 128 tokens, greedy:**

  | | port, MTP head (≤3 drafts) | port, DFlash 2 (≤7 drafts) | xpu-serve Q4_0, MTP (≤7 drafts) |
  |---|---:|---:|---:|
  | prose prompt, 43 tokens: generation | 9.7 tok/s | **13.0 tok/s** | 9.0 tok/s |
  | natural text, 665 tokens: generation | 12.5 tok/s | **16.5 tok/s** | 12.1 tok/s |
  | natural text, 665 tokens: first token | 3.77 s | 3.87 s | **2.90 s** |

- In each engine's own benchmark on mains (its own synthetic text): plain decoding is close, the port 5–10%
  ahead; xpu-serve's prompt pass is 1.75× faster at 512 tokens; xpu-serve's drafter reaches 27–33 tok/s
  there, where it accepts 6–8 of its drafts, and 9–12 on the natural text above. The tables are in
  `benchmarks.md`.
- The port's prompt pass by length (`b70-decode --bench`, mains, both passes in the same minutes as xpu-serve's):

  | prompt length | port, bf16 pass | port, int8 pass (`--prefill-backend l0-int8`) | xpu-serve Q4_0 |
  |---|---:|---:|---:|
  | 512 | 230 tok/s | 185 tok/s | **408–419 tok/s** |
  | 2,048 | 422 tok/s | **1,079 tok/s** | 363–383 tok/s |
  | 4,096 | 650 tok/s | **1,038 tok/s** | 364–371 tok/s |

  Re-measured on upstream `5941441` (2026-12-25, on mains, twice, `scripts/b390-port/t20_speeds.sh`): decoding 6.88
  and 6.78 tok/s; the bf16 pass 199 and 224 tok/s at 512 tokens (12% between the two runs), 394 and 408 at 2,048,
  672 at 4,096; the int8 pass 216 and 212, 1,077 and 1,071, 1,080. The table stands.

- The int8 prompt pass ran on this GPU for the first time after the seventh commit (below). It is lossy: on one
  prompt its 128 greedy ids were the bf16 pass's, on another the answer diverged after about ten tokens. With it
  and the DFlash 2 drafter the server read 665 tokens in 1.14 s and wrote at 17.8 tok/s (the bf16 pass: 3.8 s).
  It keeps an int8 copy of every prompt linear, about 24 GB: with the drafter at an 8k context the server held
  51 GB and left the host 5 GiB, so pair it with `MAX_VRAM_GB`.

### Memory rules on a B390 (the port's own)

- The engine plans against `min(the GPU's 58 GiB, MemAvailable + GPUReclaim)` when it starts, read once, and keeps
  nothing back (the pool counted since the commit that counts it: `8034cf79` on upstream `5941441`, `d5dc858e` on
  `87409661`). The startup
  line `card 0: … 57.6 GB, of the host's memory` is the figure; every plan is "of" it.
- `--max-vram-gb N` on either program, or `B70_MAX_VRAM_GB` (`MAX_VRAM_GB` in the launcher), caps everything it
  holds: weights, KV cache, prompt-pass buffers and the prefix cache alike, which is sized last, from what
  the buffers leave. The card line then ends `…, 32.2 GB, of the host's memory, by the VRAM limit`.
- With the server idle: the launcher's defaults until 2026-12-28 (64k context, no limit) left the host **7.8 GiB**
  (`GPUActive` 49.9 GiB, the host left 7.9 GiB at 23:32 that day, the cache on `auto`); `MAX_VRAM_GB=30` leaves
  24.3 GiB; `MAX_VRAM_GB=40` at 16k leaves 19.4 GiB. The defaults of that evening (150,016 context,
  `MAX_VRAM_GB=48`, the cap until 2026-12-30, `PREFIX=4`) hold 45.2 GB on the card and a 4.3 GB prefix cache:
  `GPUActive` 48.4 GiB, the host left 9.4 GiB (`memory.md`, the plan's line).
- The prefix cache keeps 8 GiB for the server and the OS and takes the rest of what the buffers leave: 11 GiB
  at an 8k context, 8 GiB at 64k, nothing under a 30 GiB limit at 64k. A cached 665-token prompt gives its
  first token in 14 ms against 3.8–4.9 s.
- **No kernel limit on GPU memory is in force on this machine** (checked 2026-12-24), so without `MAX_VRAM_GB`
  "whatever is available" is all of the host's free RAM.
- **That went wrong three times.** 2026-12-25, 01:33: with its defaults and `--max-len auto` on the Qwen4-35B-A3B export
  the server reached 56.5 GiB of the 62.2 GiB and the kernel's OOM killer ended it. 2026-12-28, 12:07: an uncapped
  `run-b70-inkling` at the trained context pinned its `auto` prefix cache first and ran the machine out of memory,
  the desktop with it. So a start with no cap is not to be trusted where the context is long or left to `auto`;
  the Qwen4 export's two server tests run with `B70_MAX_VRAM_GB=44`, and every port launcher caps by default
  (`run-b70-inkling` at 40 GiB, `run-b70-qwen38` at 48, `run-b70-qwen4` and `run-b70-muse` at 36; the first since
  2026-12-28, the others since 2026-12-29), each with `PREFIX=4` (`memory.md`, "Without a cap the rule can take the
  machine's whole memory" and the 12:07 entry). 2026-12-29, 00:19: an AUR upgrade's build beside a capped
  `run-b70-qwen38` took the host's last 9 GiB; the kernel took the engine, the designed victim, and a launcher still
  waiting at its guard then started B-Line (`memory.md`, the 00:19 entry). 2026-12-29, 01:30: a request faulted the card
  (kernel page faults, the compute engine reset; `memory.md`, the 01:30 entry): the wide projection's GEMM read past
  its tap staging, on any prompt with a whole 4,096-row chunk followed by a pass end within 2,048 ids off the 256
  boundaries, cold or restored. Fixed in the port's clone the same morning (the staging 255 rows longer;
  `port-b390-notes.md`), uncommitted; a binary built before 11:12 still has it.
- The commit `pf_colmax_rot: no scratch on ptl-h` (the old seventh, now part of the second of the three): on this die
  the int8 pass's setup kernel spilled 64 B a thread, which the project's `prefill_scratch_test` refuses (a prompt
  pass after a decode list with a larger scratch once took the card). The two binaries are now built with 256 GRF a
  thread on this die only.

### Verification state

- Host tests, on `87409661` (2026-12-27): **348, all passed**, in the main build and in this clone's kernels-off
  build (`cmake-build-ci/`, which finds the models). As upstream's CI builds a fresh tree, without `HF_HOME`, three
  skip for a model (`recut_verify.sh`: 345 passed, 3 skipped at the first two commits; at the third 344 and 3 skipped,
  `prefix_server_test` failing once in 12 runs, a case timed by the clock). Before that: 323 on `5941441`; 318
  with the models the tests name on disk (2026-12-25); on `d914adc` 318, 315 passed and 3 skipped. `vram_limit_test`
  is ours.
- Model-free GPU tests, on `87409661` (2026-12-27, on mains): 125 names, 117 passed, 5 skipped (two cards), 2 failed,
  both upstream's own at 1.15.0 in files the branch does not touch (`dflash_buffers_test`, `wait_rounds_test`;
  `port-b390-notes.md`, "Two of upstream's GPU tests fail on a B390 at 1.15.0"); the nine parts of
  `dflash_sampled_slots_test` pass; the gate's test and `golden_server_test` pass at the tip; zero kernel GPU fault
  lines. On `5941441` (2026-12-25): 124, 119 passed, the same 5 skipped.
- The checkpoint's tokenizer tests (the Rust build): 7 pass, `parity_test` among them.
- Of the 94 tests that load the model, 36 ran and all 36 pass: 34 at the count of 2026-12-25, and the two that had
  skipped for the z-lab drafter once it was on disk (the plan's T10). The other 58 did not run (the plan's D4).
  `golden_server_test` is among those that pass since the eighth commit (2026-12-25, twice: prose, code and cjk, every
  id identical), with the server and the decoders capped by the test and the driver's pool counted in the budget
  (`port-b390-notes.md`, "The commits").
- The other model families (2026-12-25, their models on disk; `port-b390-notes.md`, "The models the tests name"):
  28 of their tests ran on the GPU, one at a time. 24 passed: the DFlash tests that name the z-lab and DSpine
  drafters, the d1 tests, the 13 Qwen4-35B-A3B engine tests on one card, the Qwen4 server's stop with vision, and
  samples of Inkling 2 Mini and Muse Glimmer. One skips as expected. `qwen4_moe_served_determinism_one_test` cannot
  pass here as registered (`memory.md`). On upstream `d914adc` two failed, Muse's verification rows being wrong at
  8 on this die (`muse_verify_rows_bitwise_test`: 193,687 of 202,048 logits differ at one position, where 2 and 4
  rows are bit for bit right). On upstream `5941441` (the release commit 1.14.0, 2026-12-25) both pass, so Muse
  with its drafter needs no `--spec off` or `--spec-max 3` on this base (the plan's T17, closed). On `5941441` also
  pass the 124 model-free GPU tests (119, the same 5 skipped), `golden_server_test`, and 25 of the newer models'
  other tests (24, 1 skipped as expected; the plan's T6, T18 and T21).

## B-Line (SYCL engine with Arc B390 support, 2026-12-27)

`nxtlvlyt/b-line`, v1.5.13.2 (upstream `main`: `2bd7693f` as the installed package since 2026-12-30 11:04, its `-2`
with the service since 12:09, serving since 12:20:48; `67509ba1` from 00:29 to 10:48 that day, measured; `324ca4f` in
the clone until 2026-12-30; v1.5.12 until the 29th), Apache-2.0: a C++20 / SYCL / ESIMD engine for Intel Arc B-series
and Pro cards, a much changed fork of Niluthon's Xenithium (created 2026-12-04, a release most days). Its B390 support
came in on 2026-12-22 (PRs #84-#87 by `glorysdj`) and is described in its `docs/ptl-b390.md`. It reads its own
safetensors packs, not GGUF: Qwen4-35B-A3B, Muse-Glimmer-1.5-30B and others. It runs here on Qwen3.8-27B too since
2026-12-27, on a W4A16 AutoRound pack it serves (not on its B390 page: `run-bline-qwen38`). On Qwen4-35B-A3B it is far
ahead of xpu-serve and XeMaya, and behind the port at everything measured in one period with its MTP head (its
DBlaze-V4 drafter, measured that evening, is ahead on prose alone) (`benchmarks.md`, "B-Line on the B390" and "The
port against B-Line on Qwen4-35B-A3B"); on Qwen3.8-27B each leads on its own side (the same file, "The port against
B-Line on Qwen3.8-27B"); on Muse-Glimmer-1.5-30B (2026-12-28) level plain and ahead with its DBlaze-P8 drafter, 34-59
% over the port's own drafter ("The port against B-Line on Muse-Glimmer-1.5-30B"); on Inkling-2-Mini (2026-12-28, on
battery) the port is ahead at everything but the first token of a short prompt: plain 24-37 %, with a drafter 18-83 %,
long prompts 2.1-2.2 times ("The port against B-Line on Inkling-2-Mini").

- **Source and build, until 2026-12-30:** `~/local/src/b-line`, a clone at upstream `main` of 2026-12-29 (`324ca4f`,
  detached: tag v1.5.13.2 and the five commits after it, the first the never-OOM governor's fix for a server that
  fills its card, upstream PR #182, which the tag lacks; until 2026-12-29 15:05 tag v1.5.12, `8ae57c1`, and until the
  evening of 2026-12-27 v1.5.11, `159c1eb`), built by `~/local/inference/scripts/b390-bline/build.sh`: oneAPI 2026.3's
  `icpx` (already on the machine), `-DXENITHIUM_SYCL_DEVICE=ptl-h`, the targets `xenithium-server` and
  `xenithium-bench`, into `build/`. The clone with its build was 556 MB. From an empty build folder: 540 s on mains at
  `-j12`, 264 compiler warnings; v1.5.12 over v1.5.11: 361 s on battery; `324ca4f` over v1.5.12: 300 s on mains at
  `-j12`, 119 steps, 259 warnings, the engine stopped for it (`memory.md`, the pre-run checklist's item 7). The build
  needs nothing new: `src/CMakeLists.txt` adds `util/memory_governor.cpp`. **The clone was removed on 2026-12-30
  01:05**, at the user's word, the package (the next bullet) being the served build since 2026-12-29 23:48 and five
  commits ahead of the clone's: nothing ran from it (no mapped or open file, no link in `~/local/bin`), and it held no
  change, stash or commit upstream lacks. `build.sh` and `get_device_compiler.sh`, which made that build and its
  compiler, went the same day: nothing was left for them to build, and the PKGBUILD (the next bullet) is the same
  build from sources of its own. A development build is that PKGBUILD with its `source` pointed at a local clone
  (`git+file:///home/smart/local/src/b-line`). `bench_quick.sh` runs the package's `/usr/bin/xenithium-bench` since.
- **As pacman packages** (`scripts/b390-bline/pacman/`, 2026-12-29): `onednn-sycl-bin`, Intel's oneDNN 3.15 SYCL
  release in place of Arch's `onednn`: it ships what that ships and provides its names, since it is the same library
  with the GPU runtime added (the same soname, API and CPU engine, `DNNL_GPU_RUNTIME` SYCL against NONE, the CPU
  threading OMP in both; a GCC-built inner product against Arch's build runs unchanged on it, checked both ways), so the
  system holds one `libdnnl.so.3`; `b-line-git` for Battlemage and `b-line-ptl-h-git` for the B390, kept in step and
  differing in name, description and the AOT device, each building upstream's head with its version from
  `git describe`, pointed at the library by `XEN_DNNL_ROOT=/usr` (upstream's CMake searches `HINTS /lib` with `DNNLROOT`
  unset and derives `/lib/../include`, which collapses to `/include`: nothing found on Arch, whichever oneDNN is
  installed). The toolchain is in the repos (`intel-oneapi-dpcpp-cpp`, `intel-compute-runtime`); the 2.43.9 device
  compiler is a source with checksums. Installed 2026-12-29 23:28:37 (`sudo pacman -U`; pacman removed `onednn`), from
  the control build of `b-line-ptl-h-git`, which ran 18:41-18:53 on battery under `bwrap`, the package files mounted at
  their paths and `patchelf` taken from the repos without root, from scratch in 512 s (330 steps, 264 warnings; the
  clone's from-scratch build of v1.5.11 took 540 s on mains), against the first design, oneDNN under
  `/opt/onednn-sycl` with its directory in the rpath: the installed server's rpath still names it (a directory that does
  not exist, which the loader skips) until the next rebuild. The build against the drop-in ran 23:37-23:45 on
  battery, 506 s, 330 steps, 264 warnings, `/usr/lib/libdnnl.so` by path, and came out as upstream's head: `main` had
  moved to `67509ba1` (`v1.5.13.2-10`, five commits after `324ca4f`: Muse's attention and prefill, opt-in, WSL2
  defaults, one file each under `arch/qwen38` and `kernels/attention`), so that package is
  `b-line-ptl-h-git-1.5.13.2.r10.g67509ba1-1` with the rpath `/usr/lib/b-line`, not installed and not measured.
  `/usr/bin/xenithium-server` of the installed r5 build ran 23:33-23:35 with the launcher's flags and nothing in its
  environment: ready in 95 s on battery (the load 70.0 s), the library from `/usr/lib`, the kernel library from
  `/usr/lib/b-line`, the same texts, no kernel fault line. The launchers exec it since 23:48:24, their line that put
  the clone's oneDNN into `LD_LIBRARY_PATH` gone; checked with the sleep copies, eight refusals naming the engine.
  Upgraded to `1.5.13.2.r10.g67509ba1-1` at 2026-12-30 00:29:51 (sha256 `3f6f10074f7b`, the rpath `/usr/lib/b-line`
  alone): the unit on it since 00:47:05, ready in 96 s on battery (the load 69.1 s), `vision_check.py` 6 of 7, 6 of 7
  and 7 of 7 in three runs (the thumbnails' digits: 8 of 15 read exactly that day over both builds, a leading 0 or 1
  the usual confusion). Measured: `benchmarks.md`, "The
  uncensored pack on B-Line" and "The new head". Here Arch's `onednn` is needed by `python-pytorch-opt-xpu` alone, by
  name: its `libtorch_cpu` and `libtorch_xpu` carry their own oneDNN.
- **The service in the package (2026-12-30: a plain unit installed 11:04, replaced the same day by a template with
  profiles, installed 12:09, not started):** `xenithium-server@.service`, one instance per profile, the name after `@`
  (`systemctl enable --now xenithium-server@qwen38-27b-dspine`); ten files beside each PKGBUILD, the same in both and
  named after the daemon as the binaries are. The unit: the server as the system user `xenithium` (a `sysusers.d` line,
  `u!`: the user and a group of the same name, login locked) in `render` (the engine holds `/dev/dri/renderD128` alone,
  five descriptors, never `card1`), `StateDirectory=xenithium`, `ProtectSystem=strict`, the launcher's two rules
  `OOMScoreAdjust=1000` and `OOMPolicy=kill`, no `Restart=` (an engine starts on the user's word; a kill with GPU
  work in flight is what faulted this GPU); a `tmpfiles.d` file makes `/var/lib/xenithium` (`0755 xenithium xenithium`)
  and `/etc/xenithium-server` at install, through pacman's own hooks `20-systemd-sysusers` and `21-systemd-tmpfiles`,
  as 44 packages here declare their groups and none of the 51 scriptlets calls `groupadd`. A profile is a model and
  its flags, an environment file: `XENITHIUM_MODEL`, `_SERVED` (apart on purpose: clients ask for the served name,
  which must not change when the folder moves), `_CONTEXT`, `_KV_POOL`, `_KV`, the site's `_HOST` and `_PORT` (the
  unit's defaults 127.0.0.1 and 8000, upstream's), and `_ARGS`, the model's shape with its drafter in one key. Three
  files, each on its own `EnvironmentFile=` line, the later winning key by key: the shipped profile in
  `/usr/share/xenithium-server`
  (six, replaced by every update), the site's `common.env` in `/etc/xenithium-server`, the instance's own file there
  (an override of a few keys, or a profile of the admin's own). So an update loses no tweak and leaves nothing stale,
  key by key; overriding `_ARGS` is a fork of the whole flag line (`diff` shows what an update learned); a drop-in's
  `Environment=` is overridden by these files (man systemd.exec), so `systemctl edit` is not for profile keys; nothing
  is `backup=`. Two guards in `ExecStartPre=+`: no profile under that name, a message; and any `xenithium-server`
  running, a refusal, since the server loads the model before it binds its port (`tools/server/main.cpp`:
  `open_backend`, then `listen()`). The six profiles from the four launchers as measured: `qwen38-27b-dspine` (the
  uncensored pack with DSpine b16), `-mtp` (its own MTP head, depth 3), `-dflash2` (z-lab's, `--seg-rows 8`),
  `qwen4-35b-a3b`, `muse-glimmer-1.5-30b`, `inkling-2-mini`; the paths under `/var/lib/xenithium`, where the models
  go as folders or as links to a folder the user can read (a link into `/home/smart`, `drwx------`, cannot work); a
  shared model store (`/opt/ml-models`, a group to manage it) is a package of its own, not this one's. The first
  design, a plain unit with `/etc/conf.d/xenithium-server` and a symlink `default`, went because the flags belong to
  one model with one drafter: a switch that leaves them behind is a trap. Read 2026-12-30 01:50-02:00 on the plain
  unit and at 11:04 on its install (group and user `xenithium`, UID and GID 946, `/usr/bin/nologin`; the directory; the
  unit disabled and inactive, verifying clean); 11:30-12:02 on the template: `systemd-analyze verify` clean;
  `profiles_vs_launchers.sh` six of six (each profile's command as the user manager assembles it, `/bin/echo` in place
  of the server, against what its launcher execs under `bwrap` with a fake server, as option and values); the unit's
  `--kv-pool-tokens auto` is the server's default (`options.cpp:738`), which two launchers leave unset; one
  `EnvironmentFile=` line with two files read nothing (each file its own line); for `pack-a`, a shipped profile and an
  admin's file with only the port, `--model /var/lib/xenithium/pack-A --host 127.0.0.1 --port 8092 --context 262144
  --drafter 1`; the template's two `ExecStartPre` lines: `@no-such-profile` fails naming it, `common.env` gives an
  instance the port 8092 and changes nothing else, an instance's file with two keys changes those two alone;
  `makepkg --verifysource` 13 of 13; `package()`'s lines dry-run under `/tmp/opencode`: nine files at
  their paths, 0644. `pkgrel=2` (a packaging change on the same head). Installed at 12:09 as
  `1.5.13.2.r14.g2bd7693f-2`, `makepkg -si`, the head unmoved (the binary relinked at 12:09:06, the same version
  string): pacman took the plain unit and `/etc/conf.d/xenithium-server` away; the tmpfiles hook made
  `/etc/xenithium-server` (empty, `root`); the template is in `/usr/lib/systemd/system`, listed disabled as a template
  is until an instance is enabled, with the six profiles in `/usr/share/xenithium-server`, verifying clean from there.
  The switch, at the user's hand, 12:15-12:20: the store `/opt/ml-models` (`smart:ml-models`, `2775`; the group
  `ml-models`, GID 945, with `smart` and `senya`) holds the eight folders, moved as a rename (143 GB;
  `models.md`, "B-Line's packs"); `~/local/models/b-line/<name>` are links there, DFlash 2 under `b-line/` too,
  where `bench_quick.sh` expects it; `/var/lib/xenithium/<name>` are root's links to the store, eight;
  `/etc/xenithium-server/common.env` says `XENITHIUM_PORT=8092`; `xenithium-server@qwen38-27b-dspine` is enabled
  (the boot default) and started 12:20:10, ready 12:20:48, the transient unit not restarted since 10:48:50.
  `engine-running` counts by `comm` since the same day: `/proc/<pid>/exe` of another user's process is not readable
  (`readlink /proc/1/exe` fails as `smart`), which left every launcher blind to the service's engine; checked with two
  copies of `sleep` named `xenithium-serve` and `b70-serve`, listed, and `run-bline-qwen38` refusing. A first `makepkg
  -e` (10:50) had failed in `package()`: `-e` skips the step that links local sources into `src/`, and the lines had
  named the files relative to `src/b-line/`; they say `$srcdir/` since, the PKGBUILDs' headers saying why.
- **`2bd7693f` (`v1.5.13.2-14`), what it changes here (2026-12-30):** installed 11:04 (the package's `-2` at 12:09),
  first run 12:20:48 through the package's unit. Four commits after `67509ba1`, all Muse: the prefill wave's sums
  packed 3x faster, same bytes (#191); prefetch of the next weights during the exchange on two cards
  (`XEN_MUSE_AHEAD`, opt-in; two cards this machine has not) (#192); draft trees and 32-row steps for 2 to 8 sequences
  (`XEN_MUSE_TREE_SEQS`, `XEN_MUSE_WIDE_FROM`, opt-in) (#189); the last layer stopped at its K / V on prompt rows
  nobody reads, on by default (`XEN_MUSE_PF_SKIP_TAIL=0` turns it off) (#193). Seven files: `src/arch/muse/`,
  `src/kernels/residual/muse_pair_norm.cpp`, a Muse test and `docs/muse-gpu-preview.md`; nothing under `tools/server`,
  `tools/bench` or `arch/qwen38`, so Qwen3.8-27B is expected as measured and `xenithium-bench` is the same program.
  The binary of 10:56:25 names itself `v1.5.13.2-14-g2bd7693f`. Read wrongly beforehand: `git ls-remote origin HEAD`
  in makepkg's checkout answers from its local mirror, not from GitHub, so "the head is still `67509ba1`" was the
  mirror's; the build then fetched and compiled. First run 2026-12-30, on battery at 39 %:
  `xenithium-server@qwen38-27b-dspine` started 12:20:10, the model loaded in 14.2 s, the KV pool 8.12 GiB, the vision
  tower in 4.4 s, serving at 12:20:48, 38 s from the start, against 96 s for `67509ba1` at 00:47 (the load 69.1 s): a
  warm figure, the weights most likely still in the page cache from the morning's runs, the rename having kept the
  inodes. The three golden prompts as `three_prompts.sh` asks them, as a plain client of the unit
  (`scripts/b390-bline/logs/unit-20261230-1226.qwen38-dspine.*`), at the profile's context 262,144: prose 11.6, code
  33.2, cjk 13.8 tok/s, drafts accepted / proposed 74/305, 110/190, 82/675; against `67509ba1` on this pack at 40,960,
  on battery (`benchmarks.md`, "The new head"): 11.6 / 38.7 / 13.4, 74/305, 112/200, 82/675. Prose equal, cjk within 3
  %, the drafts the same on prose and cjk (the same text, greedy), code 14 % under on one pass of 18 steps.
  `vision_check.py --url http://127.0.0.1:8092 --repeat 3`: 5 of 6 checks (text, digits, grid, big and repeat pass;
  two images in one request: shown 7723,7900, answered "7723, 7999", the thumbnails' digits again; the script has six
  checks, and the "6 of 7" recorded for 00:47 does not match its count). The quick suite 12:43-13:19 (2143 s, 0 failed
  requests, decode and concurrency on battery, prefill and deep-decode on mains; `benchmarks.md`, "The package's unit
  on `2bd7693f`"): decode 27.1 tok/s the benchmark mix, 22.4 the agentic mix, 4.62 tokens a step; the first quick
  suite on this model. Muse on the skip-tail 14:04-14:28, twice (`benchmarks.md`, "Muse on B-Line's `2bd7693f`: the
  skip-tail"): the same 64 greedy tokens after an 11,768-token prompt with the tail skipped and run, the needle found
  both ways, the first token 7-9 % sooner at 2,000 tokens, 2-3 % at 8,000 and 0.6-4.6 % at 32,000; #191 and #192 are
  two- and four-card paths and #189 needs a second sequence, none of the three visible at `--slots 1`.
- **The Muse profile needs no QAT key (2026-12-30 14:04, read in the source and in the launcher's log):** no shipped
  profile sets an `XEN_MUSE_*` variable, while `run-bline-muse` exports four (`XEN_MUSE_QAT_FULL`, `_HEAD`,
  `_ONEDNN` as 1, `_DIR`). `resolve_muse_qat_policy` (`src/arch/muse/config.cpp`) finds `../QAT-g256/qat` beside the
  model folder, which `/var/lib/xenithium/Muse-Glimmer-1.5-30B-B-Line/W4-g32` has, and switches `full`, `onednn` and
  `head` (with `head.bin` there) on unless each is set to `0`: the launcher's exports restate the engine's defaults,
  and its server's line reads `muse: QAT g256 pack active (.../QAT-g256/qat, full=1, head=1, onednn=1)`. The resolver
  reads no other key, so the unit's line should read the same; the Muse profile has not been started through the unit
  yet. `profiles_vs_launchers.sh` compares the flags, not the environment.
- **Two things the clone's build needed that the machine lacked (both gone since 2026-12-30):**
  - oneDNN 3.13 or newer, driven through its SYCL interface (`dnnl::sycl_interop`: the prefill trunk GEMMs run on
    oneDNN). The distro has 3.11.3 and the AUR nothing newer, so oneDNN 3.15.0's own SYCL build
    (`onednn-v3.15-sycl-linux-x64.tar.gz`, 27 MB, checked against its sha256 file) was unpacked in
    `~/local/dnnl/onednn-v3.15-sycl-linux-x64/`: `XEN_DNNL_ROOT` pointed the build at it, and the launchers until
    2026-12-29 23:48 put its `lib/` first in `LD_LIBRARY_PATH`, since the distro's library carries the same name. The
    reference (`-omp`) build has no SYCL side and does not do. The package's `onednn-sycl-bin` (the "As pacman
    packages" bullet above) is the same library at `/usr` since 2026-12-29 23:28, so `~/local/dnnl` (110 MB) went
    with the clone.
  - the device compiler the engine's own build recipe uses. The system's IGC 2.44.5 (through `ocloc`) crashes at
    the server's link on one kernel for `ptl-h` (`SdpaGateKE`: "LLVM ERROR: VISA builder API call failed"); the
    bench program links. IGC 2.43.9 with `ocloc` 26.44.40734.8, unpacked from Intel's four packages
    (`get_device_compiler.sh`: 103 MB of downloads, 353 MB unpacked, the checksums of B-Line's own script, nothing
    installed) into `~/local/neo-26.44.40734.8/root`, built it: `build.sh` put a wrapper named `ocloc` first on
    `PATH`. The server then runs on the system runtime, the same 26.44 release. The package takes the same compiler
    as its own checksummed sources, so that folder (458 MB) went too, and so did both scripts. The failed log is kept as
    `logs/build-igc-2.44.5-failed.log` (602 s on battery, step 328 of 329).
- **Programs:** the package's `/usr/bin/xenithium-server` and `/usr/bin/xenithium-bench` (the "As pacman packages"
  bullet above); the clone's `build/xenithium-server` until 2026-12-30 (sha256 `decad3090f02` at `324ca4f`,
  `c3c7e225143a` at v1.5.12, `c8a920b66493` at v1.5.11; `bline-server` is the engine's other name for it; the binary
  names itself `v1.5.13.2-5-g324ca4f`) and `build/xenithium-bench`. The server speaks `/v1/chat/completions`,
  `/v1/responses`, `/v1/messages` and `/v1/completions`; `GET /health` is 200 when ready; `GET /metrics` carries
  per-request figures (the time to first token, the time per output token, the drafts). The launchers run the
  package's `/usr/bin/xenithium-server` since 2026-12-29 23:48 (that bullet), `three_prompts.sh` runs the launchers
  (so the package's since 2026-12-30) and `bench_quick.sh` its `xenithium-bench`.
- **v1.5.13 (`324ca4f`), what it changes here (2026-12-29):**
  - The never-OOM governor, on by default (`XEN_NEVER_OOM=0` turns it off), states its thresholds at every start:
    "YELLOW 1.50 GiB VRAM / 6.0 GiB RAM, ORANGE 1.00 / 4.0, RED 0.50 / 2.0, poll 250 ms". On the archs here it trims
    prefix-cache snapshots, halves the prefill chunk and pauses new admission under pressure; the rest of its table is
    hooks for later (`docs/v1.5.13.md`). At `run-bline-qwen38`'s defaults the server has 12.7 GiB of VRAM free at the
    end of its warm-up and leaves the host 16.7 GiB: GREEN. A context that fills the card reads as permanent pressure
    at the tag; the first commit after it scales the thresholds once, after the warm-up, to what the loaded server
    has free, which is why the clone was taken five commits past the tag.
  - `--prefill-gemm` defaults to `auto`: Qwen4's arch takes ESIMD on the 26.44 runtime, Qwen3.8's stays on oneDNN (the
    one line by which `--help` differs from v1.5.12's; every flag the four launchers pass is as before). The ESIMD
    prefill has not been run here: `run-bline` changes path with this build, and its figures in `benchmarks.md` are
    v1.5.12's until it is measured again.
  - A DSpine2 drafter is refused at the start with a message: none here is one (`DSpineDraftModel`, `DFlash2DraftModel`
    against the two names it matches). Muse's lazy media store and the `reasoning_content` of chat replies are not
    looked at here.
  - Measured on the uncensored Qwen3.8 (`benchmarks.md`, "The uncensored pack on B-Line"): level with v1.5.12 on the
    three prompts under both drafters, the vision check 6 of 6, the model load 42.4 s at the defaults against 51.7 s
    on v1.5.12's start of the same unit that afternoon.
- **`67509ba1` (`v1.5.13.2-10`), what it changes here (2026-12-30):** the five commits after `324ca4f` are Muse's
  (the int8 q.k attention for decode in long chats, `XEN_MUSE_DEC_ATTN=i8`; faster int8 prompt attention on one and two
  cards; the prefill wave and bf16 prompt outputs, `XEN_MUSE_PF_WAVE`, `XEN_MUSE_PF_BF16`; opt-in TP2 prefill lanes on
  host-staged cards: all opt-in), a WSL2 default (`XEN_GPU_SAMPLE` off, the prefix cache capped at 1 GiB) and one file
  each under `arch/qwen38` and `kernels/attention`; `arch/qwen35`, which serves Qwen3.8 here, is not touched. Measured
  level with `324ca4f` on battery, that build the control (`benchmarks.md`, "The new head"). The package built it
  2026-12-29 23:37-23:45; the clone, never moved to it, went on 2026-12-30.
- **Models** (`models.md`): `~/local/models/b-line/Qwen4-35B-A3B-B-Line-int4` (65 files, 42 GB) and
  `~/local/models/b-line/Muse-Glimmer-1.5-30B-B-Line` (three folders, 138 files, 34 GB), each checked file by
  file against the Hub's own hashes. For Qwen3.8-27B: `~/local/models/b-line/Qwen3.8-27B-W4A16-AutoRound` (18
  files, 18 GiB) and its DSpine b16 drafter `~/local/models/b-line/Qwen3.8-27B-DSpine-b16` (3.8 GiB), as checked.
- **Launchers:** `~/local/bin/run-bline` (Qwen4-35B-A3B: one card, one slot, context and KV pool 1,048,576 by default
  since 2026-12-29 (the trained length; 40,960 until then, still the comparison's by `CONTEXT=40960`), `--kv int8-v4`,
  B-Line's DBlaze-V4 drafter by default, the pack's MTP drafter at depth 2 with `DRAFTER=`, none
  with `MTP_DEPTH=0`, any DFlash 2 drafter with `DRAFTER=<folder>`; `MODEL`, `CONTEXT`, `KV` and `PORT` (8092)
  override; the 21 GB engram table stays on disk, `XEN_PLE_RESIDENT=0`) and `~/local/bin/run-bline-muse`
  (the W4-g32 pack with its QAT g256 overlay on oneDNN, int8 KV, context and KV pool 1,048,576 by default since
  2026-12-29 (the trained length; 40,960 until then, still the comparison's by `CONTEXT=40960`), by default the
  DBlaze-P8 drafter quantised at load in the tree B-Line's page found fastest; `DRAFTER=0` without it). Both carry the
  flags of `docs/ptl-b390.md`. At B-Line's measured rates the three new defaults hold about 40 GiB (Qwen4), 39 (Qwen3.8)
  and 25 (Muse): computed from the 40,960 figures, not measured (`memory.md`).
  Since 2026-12-29 every B-Line launcher passes `--served-model-name "$SERVED"` with `xenithium` as an alias
  (`SERVED` defaults to the model folder's name, the pack's and the folder's for Muse): `/v1/models` names the pack, and
  a request naming another model gets a 404 (`model_ok`, `src/server/server.cc`).
  Start either in a unit of its own after a drain of the pool; every `run-bline*` launcher refuses while another
  engine runs (`~/local/bin/engine-running`), as the port's do (since 2026-12-28). On Muse's own prompt ids
  (2026-12-28): 7.6 tok/s plain and 15.8 / 46.2 / 13.0 with the drafter on prose / code / cjk (`benchmarks.md`,
  "The port against B-Line on Muse-Glimmer-1.5-30B").
- **Inkling-2-Mini: `~/local/bin/run-bline-inkling`** (2026-12-28). B-Line's own pack for 24-32 GB cards
  (`~/local/models/b-line/B-Line-Mini-Inkling-2-Mini/B70-B60-NVFP4-MXFP8-Q8`, 17.4 GiB: the release's NVFP4 and
  MXFP8 expert codes in a Q8_0 trunk), one card, one slot, int8 KV, the trained context 1,048,576 by default (35.5
  GiB held, the host left 19 GiB; `CONTEXT=131072`, the pack's figure: 20.8 and 33.8). B-Line's `--drafter` is on by
  default: the launcher runs plain only for `MTP_DEPTH=0`; `DRAFTER=` (empty) is the pack's own head, the release's
  `mtp.safetensors` bit-exact ("DFlare", loaded as int4, depth 5), `DRAFTER=<folder>` a drafter of that kind, by
  default B-Line's `DBlaze-FT-V4` beside the pack (its fine-tune of the same head, 0.59 GiB). Starts in 41-95 s on
  this pack. Measured on battery (2026-12-28) at a context of 131,072: plain 18.2-18.7 tok/s, DFlare 38.8 / 29.9 /
  12.0, DBlaze-FT-V4 35.2 / 28.1 / 12.9; depth 7 no faster; its drafted runs are not its plain one's equal
  (`benchmarks.md`, "The port against B-Line on Inkling-2-Mini").
- **Qwen3.8-27B: `~/local/bin/run-bline-qwen38`** (2026-12-27). A W4A16 AutoRound pack the engine serves (18 GiB; it
  refuses the port's g64 export: for this model it takes symmetric int4 in groups of 128): since 2026-12-29 the
  uncensored one by default (`models.md`, "Qwen3.8-27B-Uncensored-W4A16-AutoRound": noon-at-cgn's int4 of orcarouter's
  refusal-removed build, the same scheme, the vision tower byte-identical to stock, the MTP head edited with the
  model), the stock dbirks pack before it and by `MODEL=`. One card, one slot,
  context and KV pool 262,144 by default since 2026-12-29 (the trained length; 40,960 until then, still the comparison's
  by `CONTEXT=40960`), `--kv int8` (the engine's own setting for the model; the page's `int8-v4` is Qwen4's).
  The drafter: `DRAFTER=<folder>` a block drafter in place of the MTP layer, its segment taken from the drafter's
  config: Tencent's DSpine b16 (16 rows, B-Line's depth table for one stream, no MTP layer; the default where its
  folder is) or z-lab's DFlash 2 release (`/opt/ml-models/Qwen3.8-27B-DFlash2`, 8 rows; under `b-line/` as a link).
  `DRAFTER=`: the pack's own MTP layer at `MTP_DEPTH` (3); `MTP_DEPTH=0`: none, said as `--drafter 0`, since the
  engine drafts with that layer unless told not to. Measured on mains (`benchmarks.md`, "The port against B-Line on
  Qwen3.8-27B"): plain 7.5-7.6 tok/s, the MTP layer 13.9 / 22.2 / 10.8, DFlash 2 16.4 / 30.2 / 9.2 and DSpine 15.8 /
  37.8 / 11.8 on prose / code / cjk; the first token in 0.17-0.21 s; a 32,768-token prompt read in 41.3 s (793 tok/s).
  It holds 28.4-31.9 GiB and leaves the host 23-27 GiB. Ready in 35-68 s. With DSpine it answers 33 of 34 of B-Line's
  correctness questions (the port 34 of 34), finds the needle at 32,000 tokens, repeats every request identically. On
  the uncensored pack (2026-12-29, mains): DSpine 13.5 / 45.5 / 14.6 tok/s and the MTP layer 12.8 / 20.5 / 11.9 on
  prose / code / cjk through `three_prompts.sh`; at the launcher's defaults ready in 71 s, the vision check 6 of 6,
  42.3 GiB held, the host left 17.3 GiB; of three probes stock refuses, two answered and one deflected without a
  refusal phrase (`benchmarks.md`, "The uncensored pack on B-Line"). - **Images (2026-12-29, the same word):** all
  four launchers pass `--vision 1` and `--vision-max-pixels 4194304` (the port's default: a 1920 x 1080 page is 2,040
  tokens; B-Line's own 1,048,576 halves it to 1,008, and the tower and its store take 1.1 GiB a card instead of 1.9).
  Off, a part is refused: 400 "image input is off on this server: start it with --vision on (XEN_VISION=1) on a model
  with a vision tower" (read 2026-12-29 13:22). The Qwen packs carry their towers; Muse's and Inkling's are the
  repositories' `Vision-Q8` folders, beside the model folder where the engine looks (`models.md`). With the GPU tower
  the server says it disables its SYCL step/draft graphs: on Qwen3.8-27B the same prose prompt decoded at 10.8 tok/s
  with the tower off and 10.3-10.9 with it on, DSpine drafting in both. Checked with the port's `vision_check.py --url
  http://127.0.0.1:8092` (it speaks plain OpenAI requests), on battery, no kernel fault line:

  | model | the tower | 512 x 208 | 1920 x 1080 page | digits read | the page's code | grid | two images |
  |---|---|---:|---:|---:|---:|---:|---:|
  | Qwen4-35B-A3B (3 seeds) | 1.01 GiB a card, 3.8 s | 96 | 1,008 (B-Line's cap) | 5 of 9 | 2 of 3 | 3 of 3 | 2 of 3 |
  | Qwen3.8-27B (3 seeds) | 1.13 GiB a card, 4.1 s (1.95 at 4,194,304) | 96 | 1,008; 2,040 at the launcher's cap | 7 of 9 | 2 of 3 | 3 of 3 | 3 of 3 |
  | Muse Glimmer 1.5 (1 seed) | 1.94 GiB, 7.5 s | 152 | 2,691 | 3 of 3 | 0 of 1 | 1 of 1 | 0 of 1 |
  | Inkling 2 Mini (1 seed) | 0.34 GiB, 1.8 s | 78 | 1,296 | 3 of 3 | 0 of 1 | 1 of 1 | 0 of 1 |

  Every image's tokens were as predicted, and the Qwens misread the same thumbnails the port's models do (`0115` as
  `9115`, `3982` as `3902`, `1907` as `1987`) and the `9074` page as `9674`, at 1,008 and at 2,040 tokens alike. Muse
  and Inkling on B-Line reason before they answer, whatever `enable_thinking` says (Muse 169 tokens of it to say
  "Paris"; `enable_thinking=false` shortens a page's 160 to 54 and turns nothing off): the check's 64-token cap cut
  every image answer off, and with `--thinking` (4,096) three requests each spent the whole cap reasoning without an
  answer. The same page with another code (`7631`) Inkling reads in 54-165 tokens, streaming and not.
- **The QAT overlay** is found without a setting when `QAT-g256/qat` lies beside the model folder; the launcher
  names it anyway, as the page does.
- **More than one slot** (`--slots`) was not tried: the page says it is not measured on a B390, and with one slot
  the server queues requests.
- **The drafter:** `~/local/models/b-line/Qwen4-35B-A3B-B-Line-DBlaze-V4` (`models.md`), started with
  `--drafter 1 --drafter-model <folder> --drafter-feat-tap 1` in place of the MTP head, as its B390 page's
  "DFlash2" line says. On mains, one period: the quick suite's benchmark mix 68.9 tok/s against MTP depth 2's 50.6,
  3.53 tokens a speculative step against 2.18, the prompt pass as plain's; level on chat, +22 % on prose, +28 % on
  code, +52 % on json, +94 % on math, 5 % behind at 32K depth. The correctness suite passes with it
  (`benchmarks.md`, "B-Line's DBlaze-V4 drafter on the B390"). It is the launcher's default since that evening.
- **Against the port on Qwen4-35B-A3B** (2026-12-27, one battery period, the same prompt ids): behind at everything
  measured with its MTP head. Plain 25.8-27.9 against the port's 33.9-35.6 tok/s; MTP depth 2 36.9 / 51.0 / 39.6 against
  the port's MTP head 38.8 / 168.4 / 67.9; the prompt pass 2,037-2,263 against 2,173-2,512 tok/s. Both pass the same
  correctness suite in full, and both draft without changing a token (`benchmarks.md`, "The port against B-Line").
- With DBlaze-V4 (the same evening, on mains and v1.5.12): the quick mix 68.9 tok/s, for which the port has no figure
  on that mix; the three prompts 40.1-41.7 / 63.4-70.1 / 36.4-41.2 on battery against the port's MTP head 38.8 /
  168.4 / 67.9 and DFlash 2 36.8 / 125.1 / 67.1 of the period before: ahead on prose, behind on code and cjk.
- **Against the port on Qwen3.8-27B** (2026-12-27/28, one period on mains, the same prompt ids): each engine leads
  on its own side. Plain 7.5-7.6 against the port's 7.2 tok/s; with the best drafter for the prompt level on prose
  (16.4 against 16.3), behind on code (37.8 against 40.5) and cjk (11.8 against 12.6); first to the first token
  (0.18 against 0.24 s) and 26-33 % faster on a long prompt than the port's bf16 pass (877 and 793 against 695 and
  596 tok/s); it holds 28-32 GiB against the port's 40-41 under its cap. Both draft without changing a token,
  and both pass B-Line's correctness suite (33 and 34 of 34: `benchmarks.md`, "The port against B-Line on
  Qwen3.8-27B").
- The log carries a Mesa "Rusticl" warning at every start: the engine's OpenCL probe reaches the Mesa driver too.
  Nothing here uses it.

### Stopping it

One SIGTERM when idle: the server prints `server: stopped` and exits 0 (eight stops on Qwen4 and Muse on
2026-12-27, eleven on Qwen3.8-27B that night, seven more on Muse-Glimmer-1.5-30B in the night of 2026-12-28,
fifteen on Inkling-2-Mini that day and three on the uncensored Qwen3.8 after 15:00 on 2026-12-29, the first through
`stop-engine`, all so); by its documentation it writes parked conversations first,
for at most 20 s. Its memory then sits in `GPUReclaim` (30-33 GiB after a Qwen4 start, 17-21 GiB after Muse), so
drain the pool before the next large load. `~/local/bin/stop-engine` sends the signal, the pid from `engine-running`:
the name is 16 characters, which `pgrep -x` and `pkill -x` cannot match (they warn and match nothing), so
`pkill -TERM -x xenithium-server` would do nothing.

### Memory rule on a B390

`src/rt/l0.cpp` (`igpu_vram_state`): what is free is `MemAvailable` at that moment, never more than the device's
total less what it already holds, less a margin of 4 GiB (`XEN_IGPU_MARGIN_GIB`). The pool is not counted: the word
`GPUReclaim` appears nowhere in the engine, so a pool left by an earlier engine shrinks the plan, and the drain
comes first. The card is "not in the card table": the server takes its memory and core count from the device and
says so in its first line. What it held is in `memory.md`.

## Engines evaluated and not installed

### labscommunity/cascadia (inspected 2027-01-01; run 2027-01-02; removed 2027-01-02, history)

A Rust workspace (Apache-2.0) that spreads one LLM over several Intel machines: the model is cut into pipeline
stages, each stage runs on its own host, the activations pass over TCP, and one OpenAI-compatible API serves it. Eight
engines (`cascadia engines`): the `mock` engine of its tests; five over OpenVINO GenAI through a C++ shim (`ov-genai`
for a whole-model IR, `ov-runtime`, `ov-dist-spec`, `gemma4`, `qwen35` for the Qwen3.5 family); `sparse-moe`, a CPU
engine with hand-rolled int4 GEMMs for models of 276B parameters and up; and `sycl-llama`, which spawns a patched
`llama-server` (GGUF, SYCL) and proxies its API. In scope: "Intel AI PCs (Lunar Lake / Arrow Lake / Panther Lake) and
Arc B-series (Battlemage)". The B390 is named in 18 files, with measurements of the project's own on that iGPU,
under Windows 11 and once under Linux. Begun 2026-05-01 as "Tahoma" (its older issues still say so); 2,254 commits
from 10 authors (994, 561 and 519 the first three), 247 of them by 2026-12-24 this December; `v0.2.7` of
2026-11-04 the last tag, marked prerelease, and `main` 689 commits past it; 218,274 lines of Rust in 312 files with
2,397 test functions, 41,713 lines of Python exporters and 14,580 of Markdown. By the GitHub API (read 2027-01-01
about 18:00): 60 stars, 2 forks, 41 open items, 18 issues and 23 pull requests; the issues are RFCs and enhancements
opened May to August, one bug report (#149, "chat failure") and one iGPU finding (#165). The Linux bundle of `v0.2.7`
has been downloaded 15 times, that of `v0.2.6` 114. Run on 2027-01-02: the end of this section.

**XMX, read in the code (2027-01-01).** cascadia has no kernel of its own on the GPU. Through OpenVINO it is the
plugin's: `libopenvino_intel_gpu_plugin.so` of the bundle (39,155,896 B) keeps its kernel text compressed, and what its
strings show is oneDNN's matrix assembler (`dpas`, 481 symbols) and 81 sub-group-width declarations; which kernels this
die gets from it was not read. Through `sycl-llama` it is llama.cpp's SYCL backend at the pin: its `sycl_hw.cpp` knows
`intel_gpu_ptl_h` as an iGPU of the Xe family, the quantized matmuls are `dp4a` code (`mmq.cpp`, 9 hits; no
`joint_matrix`, no `dpas`), and oneDNN's graph is called for flash attention alone (`fattn-onednn.cpp`). So on this card
that path's matrix unit would be the prompt pass's attention, not the GEMMs.

**The card, read without a model (2027-01-01, no engine running).** The release bundle's `cascadia doctor`
(`cascadia-0.2.7-linux-x86_64.tar.gz`, 116,245,362 B, its sha256 as published; OpenVINO 2026.4.1 and GenAI
2026.4.1.0 inside) at 18:03: "OpenVINO devices: CPU, GPU", the GPU "Intel(R) Arc(TM) B390 GPU (iGPU)". So the GPU
plugin comes up on this machine's stack (glibc 2.44, `ocl-icd` 2.3.5, `libze_loader.so.1` 1.34.0, compute runtime
26.44), and the failure its README exists for, a silent run on the CPU, does not happen here; Mesa's `rusticl` ICD
prints a warning about its unpatched `libclc` on the way. `doctor` reads the device's `GPU_DEVICE_TOTAL_MEM_SIZE`
but prints it only into its Windows budget check, so OpenVINO's figure for this card was not read; what the Intel
runtime tells OpenCL is 58.07 GiB (the section below). cascadia's own Linux note on this iGPU
(`docs/perf/sycl-elastic/placement-b390.md`) was measured 2026-10-05 on a Core Ultra X7 358H with 61 GB under
Ubuntu 26.04, kernel 7.0.0-31 `xe`, compute runtime 26.05: it takes the device pool from fdinfo's
`drm-resident-gtt`, a family this kernel's fdinfo carries, and records that "The B390 exposes host, device and
shared USM but not system USM", by `sycl-ls --verbose` and `clinfo`'s "Shared System USM: n/a". This machine's
`clinfo` of 17:36 answers the same.

**Known speed on the B390: the project's own, on its machines** (`docs/architectures/qwen3.8.md`, `qwen4.md`,
`docs/engines/sycl-llama.md`, `placement-b390.md`; GenAI 2026.2.1 to 2026.3.0 on a 64 GB Panther Lake box under
Windows 11, unless said). Tokens a second: plain decode; the prompt pass. The other two columns are this machine's
(`benchmarks.md`), measured on the GPTQ and B-Line packs with this repository's prompts: a placement, not a round.

| Model | cascadia, published | the port, here | B-Line, here |
|---|---|---|---|
| Qwen3.8-27B | `ov-genai`, a fine-tune's int4 IR (Qwopus3.8-27B-Flash): 7.3 (96 tokens in 13.2 s, the prefill of a 19-token prompt counted); 425–527 to 16K tokens, 417 at 32K; `qwen35` in two stages: 6.2–6.4; `llama-server` SYCL on a 27B, under Windows: 6.3 resident, 0.4 streamed | 6.9–7.3; 9.4–31.5; 407–1,048 | 7.5–7.6; 9.2–37.8; 793–877 |
| Qwen4-35B-A3B | no GPU path in its OpenVINO pin; `sparse-moe` on a Core Ultra 9 285H's CPU: 6.2–6.9, 17–18; `llama-server` on Vulkan, a pull request's figure (#218): 22.95, 552 over 5,103 tokens | 34–36; 39–168; 2,200–2,500 | 28.8–32.6; 40.7–68.9; 2,000–2,600 |
| Muse-Glimmer-1.5-30B | none published | 7.6; 8.2–31.2; 458 | 7.6; 13.0–46.2; 831 |
| Inkling-2-Mini | none published: its Inkling is the 975B model and Inkling-Small 276B | 23.1–24.9; 23.6–47.8; 1,241 | 18.2–18.7; 12.9–38.8; 562 |

More of its B390 record. The same 27B int4 IR, its context swept from 1K to 256K tokens (recorded 2026-09-04):
17.1 GB resident at 1K, 20.8 GB at 32K, about 43 GB at the peak of a 256K prefill; the prompt pass 425–527 tok/s to
16K and 196 at 128K, decode 6.1–6.4 falling to 3.1. Qwen3.6-35B-A3B through `qwen35`: 19–20 tok/s. Through
`llama-server` SYCL under Linux, Qwen2.5-7B-Instruct Q4_K_M: 10.4 tok/s resident (`llama-bench -n 64`), 1.19 with 17
of 28 layers resident, 0.52 with every layer streamed; the 1.5B: 38.9. For a drafter on a B390 it publishes one
changelog line ("default K=4 (sweet spot on Arc B390)") and no table. Its record of the card's faults: the `gemma4`
engine "returns garbage on Arc B390" at the GPU plugin's default f16 and is right at `--ov-inference-precision f32`
(2026-09-14); the plugin's batched-GEMV decode kernel "crashes the process" there (driver 32.0.101.8860, OpenVINO
2026.3.1), which its Inkling backend sidesteps with a threshold of 0 and a padded second row; "Panther Lake is
AVX2-only", so its CPU int4 kernels take their AVX2 paths there; and a tail-stage iGPU left idle between frames
"loses ~30% decode to power-state sleep (RC6)", which a keep-alive inference every 50 ms recovers (#165, an Arc 140T
over WiFi).

**What running it would take:**

- **The build:** on the CPU (2027-01-01). The stub build of its README, `cargo build --release -p cascadia` with Rust
  1.101.0, compiles 196 crates in 1 min 45 s (17:56–17:58), warnings only (18 of 33 in `cascadia-engine-openvino`),
  no error. CI's gate, `cargo test --workspace --all-targets`, 141 test binaries from 18:00 to 18:06: 2,236 tests
  pass, 23 are ignored, none fails; a first run failed its five end-to-end tests because they need the debug binary
  at `<source>/target/debug/cascadia`, which was not built. `cascadia 0.2.7` lists eight engines (its README says
  seven); its `doctor` reads the toolchain; the mock engine on 127.0.0.1:8798 answered `/v1/models`, a plain and a
  streamed completion. The build directory was put on disk (`~/.cache/cascadia-target`: 499 MB for the release
  binary, 23 GB of debug test artifacts, removed after). The OpenVINO build (`--features openvino`) wants the GenAI
  SDK `2026.5.1.0`, which is not on this machine, though `scripts/ov_sdk.py` fetches Intel's archive and checks its
  sha256; g++ 12 or newer and an OpenCL loader, its other two wants, are here. The release bundle runs as it is. The
  patched `llama-server`, three patches on llama.cpp `1692f9e50` (2026-08-14: weight streaming, router-aware expert
  streaming, host buffers computed in place), builds with `scripts/build-llama-stream.sh` under the oneAPI `icpx`
  that is here (2026.3): not attempted.
- **Models: OpenVINO IR or GGUF, and neither is on disk.** `ov-genai` wants a whole-model INT4 IR: Intel's, under
  the OpenVINO org on Hugging Face (`OpenVINO/Qwen3.8-27B-int4-ov`, whose tokenizer IRs were built with a 2026.4
  nightly: created in 9 s by a 2026.5 nightly in their Python try, the table not re-measured on the `2026.5.1.0`
  bundles, and served by an older shim after one `convert_tokenizer` command), or an export by `optimum-cli` or
  `cascadia shard`, which need the Python stack (`doctor` here: "Export packages: missing").
  `OpenVINO/Qwen4-35B-A3B-int4-ov` is 40.4 GB, and its model type, merged upstream on 2026-12-03, is not in the
  pinned `2026.5.1.0`. `sycl-llama` wants GGUFs. For the models here that is a 16 GB IR or a GGUF to download;
  nothing converted yet.
- **Memory: on Linux cascadia reads no budget to size or cap a start.** The check that compares what WDDM lets a
  process keep resident with what OpenVINO reports is Windows-only, and nothing in the CLI reads `meminfo`. The
  engines take what OpenVINO allocates, and on this iGPU that is RAM: the 27B int4 IR held 17–25 GB to 128K tokens
  above, so it fits this machine's caps (`memory.md`) by arithmetic, but nothing in cascadia holds a line, and below
  the model's window only the API's body limit bounds a prompt (1 MiB, about 250K tokens of English).
  `--mem-headroom` (0.9) belongs to `place` alone. `--elastic` is another idea: an `LD_PRELOAD` interposer that
  serves allocations above `--elastic-min-mb` (1) from unlinked files, so the kernel can reclaim them ("4.4× less
  committed RAM at −9% decode" in its measurement); it knows that a tmpfs `/tmp` gives no protection and moves to
  `/var/tmp`, then `~/.cache` (here `TMPDIR` is unset, `/tmp` a tmpfs, and there is no swap); `ELASTIC_DIR` chooses.
  On `sycl-llama` `--elastic` means `GGML_STREAM_WEIGHTS` with a resident budget in GiB (`--elastic-vram`), the one
  weight cap on offer; on a UMA part its own finding is that "Streaming on UMA moves the model within one DRAM", at
  about 2 GB/s: "a parking mode", 10.4 to 0.52 tok/s on the 7B.
- **Stopping:** one `SIGTERM` or `SIGINT` is caught before the server starts ("shutdown signal received; running
  graceful close"), open connections stop admitting requests, `runner.close()` runs under a timeout, the exit is 0:
  read from `cascadia-cli/src/lib.rs` and seen at 18:00:01 on the mock engine, idle, gone in a second. With a
  generation in flight the close waits for nothing (its test: "a SIGTERM exits 0 at once, with no grace"), and on
  `sycl-llama` `close` kills the child: both cut GPU work, so the rule here stands, stop it idle; not tried in
  flight.
- **First start:** `--ov-cache-dir` is on by default (the compiled blobs); the 27B int4 IR loaded in about 60 s
  through `ov-genai` on the B390, two `qwen35` stages in 41 s.
- **Determinism:** not stated for its OpenVINO engines. Of `sycl-llama`'s MTP drafting it says "not proven
  byte-identical to plain decode"; with oneDNN on, the text varied between the three runs of an arm in 5 of 8 arms.
- **Known limits of its own:** `sycl-llama` is one stage and one request at a time, and its "KV cache is still
  reserved against the full `-c` context on device"; `ov-genai` without `--cb` queues requests one at a time, and
  "`--cb` is not a free win" (8 concurrent short prompts 3.6×, 8 concurrent 1,200-token prompts 0.6×, on a Lunar
  Lake); "the HTTP API and inter-stage TCP relay are plaintext and unauthenticated"; `qwen35` is "Greedy-only,
  batch=1"; "Placement is manual today."
- **A launcher:** `cascadia run` binds `:8000` on every interface by default, a probe listener on `0.0.0.0:9100`
  (`--listen`), and registers itself on mDNS, for which no switch was found: `--api 127.0.0.1:<port>` and
  `--listen 127.0.0.1:<port>` close the first two (8000 and 9100 are free here, 8080 is taken). `--device` defaults
  to `GPU` for `run` and to `CPU` for `worker`. `engine-running` lists `b70-serve`, `b70-decode` and
  `xenithium-server`, so `cascadia` needs its name there, and `llama-server` under it for `sycl-llama`.

**Against the two engines installed:** level with them on Qwen3.8-27B plain decode (7.3 against 6.9–7.6) and behind
B-Line on the prompt pass (425–527 against 793–877), inside the port's range (407–1,048); no drafted figure to set
against 9.2–37.8; no GPU path for Qwen4-35B-A3B today, and the one `llama-server` figure for it (22.95, 552) is
behind both (28.8–36; 2,000–2,600); nothing native for Muse Glimmer or Inkling-2-Mini. Its `sycl-llama` is stock
llama.cpp's SYCL backend under cascadia's API, with three patches that its own note finds buy nothing for serving on
this card. What else it brings: pipeline parallelism over several machines, which one box cannot use; continuous
batching; and a CPU engine for models of 276B parameters and up, sized for machines with hundreds of GB of RAM. Not a
candidate to replace either engine, and for the GGUF-only models (the list in the arcint section) it is a stock
`llama-server`, so lunatic-local, which names this card, stays ahead of it too. Worth keeping in view for what it
learned on this very iGPU, that with no system USM the GPU cannot read page-cache pages, so streaming weights is a
parking mode here; and for what it saw on another iGPU, that one left idle between frames drops into RC6 and loses
decode to it.

Evidence: clone at `/tmp/opencode/cascadia` (`a473621`, 2026-12-24), the bundle under `/tmp/opencode/cascadia-bundle/`,
and the logs `/tmp/opencode/cascadia-{build,build-debug,test,test-e2e,stub,mock,mock-run,doctor-bundle}.log`. `/tmp` is
a tmpfs here, so none of this is durable.

**Run here (2027-01-02, on the user's word):**

- **The bundle:** `cascadia-0.2.7-linux-x86_64.tar.gz` as this afternoon's reading unpacked it (tmpfs), copied to
  `~/.local/share/cascadia/0.2.7/` (322 MB: the binary, `lib/` with OpenVINO 2026.4.1 and GenAI 2026.4.1.0 beside it):
  no installer, no root. The libraries load from `lib/` beside the binary, so the launcher starts it from that
  directory.
- **The model:** Intel's `OpenVINO/Qwen3.8-27B-int4-ov` at `52254644` (modified 2026-12-21): 26 files, 15.97 GB (the
  language model 13.93 GB, the MTP model 0.26, the text embeddings 1.27, the vision merger 0.46); the whole-model int4
  IR its README's B390 figures were taken on; fetched 02:44–02:57, 26 of 26 by the Hub's hashes (`models.md`).
- **The launcher:** `~/local/bin/run-cascadia` (`bin/run-cascadia`):
  `cascadia run <folder> --engine ov-genai --device GPU --api 127.0.0.1:8097`; the binary's own name is what
  `engine-running` lists. Its probe listener still binds `0.0.0.0:9100` and it registers itself on mDNS ("cascadia
  service registered node_id=thinkpad-r0 port=9100"), as the first reading found: no switch in `run --help` turns either
  off. The chain is `scripts/measured-round/chain.sh` with `scripts/b390-cascadia/variants.txt`.
- **The start:** "VLM-layout export detected; compiling VLMPipeline on GPU", "ov-genai warmup ok spec_k=0
  prompt_lookup=0", ready in 24 s the first time and 7 s the second; by the kernel 15.4–15.9 GiB resident at idle
  (GPUActive 17.1–17.6 GiB; MemAvailable 33–34 GiB from 49), 18.1 GiB after a 32K prompt. On Linux it reads no budget
  and caps nothing (the first reading): the folder's 16 GB and the context asked for are the whole of it.
- **No drafter to be had here:** `run` takes no `--spec-k` or `--draft-model` ("unexpected argument"; they belong to
  `cascadia worker`, and want "a FastDraft companion"), so the round is plain, as its published figure is
  (`spec_k=0 prompt_lookup=0`).
- **Stopping:** one SIGTERM: "shutdown signal received; running graceful close", "runner.close() complete", gone in 1–2
  s on three starts.
- **The raw completions route answers in one piece at the end** (128 tokens in 1 piece), so no piece timing exists; the
  rates below are the server's own lines, `task done ... tokens=N elapsed_s=X tok_s=Y`, which the client's wall times
  match. And the bare code prompt ends at once on these weights too (`gen 0 tok` in 0.56 s), as on lunatic-local's
  Qwen4: its two live rates are of prose and cjk.

**Measured here (2027-01-02, 03:15–03:19, mains; this repository's golden prompts through
`scripts/measured-round/round.py`; `benchmarks.md` has the steps):** tokens a second.

| | here | cascadia's published figure, a B390 | the port | B-Line |
|---|---|---|---|---|
| one stream, 128 tokens: prose / cjk | 6.71 / 6.84 (256 tokens: 6.84–7.03) | 7.3 (96 tokens in 13.2 s) | 6.9–7.3 | 7.5–7.6 |
| 2 and 4 streams at once | queued, one after the other: four answers of 256 tokens in 111 s | none | one slot | one slot |
| the prompt pass at 2,392 / 8,754 / 32,828 tokens | 467 / 749 / 557 | 425–527 to 16K; 417 at 32K | 407–1,048 | 793–877 |

**Against the two engines installed:** on Intel's int4 IR (16 GB against the port's 20 and B-Line's 18), so a placement:
level with its own published figure and with the two plain (6.7–7.0 against 6.9–7.6), inside the port's range on the
prompt pass and under B-Line's, with no drafter to offer on this route. Not a candidate beside the two, as the first
reading concluded from its figures; what it adds is nothing a single machine can use, and its listener on every
interface and its mDNS registration are two things a launcher here cannot turn off.

### OpenVINO GenAI 2027.0 on its own, with Intel's Qwen4-35B-A3B int4 (run 2027-01-02; removed 2027-01-02, history)

OpenVINO's generative runtime (Apache-2.0), the `openvino-genai` package: a pipeline over a folder of an exported model.
On this machine OpenVINO 2026.5.1 is installed as packages (`openvino`, `openvino-intel-gpu-plugin`,
`openvino-intel-npu-plugin`; installed explicitly on 2026-12-21 by `pacman -Qi`, not by cascadia's `doctor` as this
said until 2027-01-02), and that is the newest on PyPI too
(`openvino` 2026.5.1, `openvino-genai` 2026.5.1.0). Intel's Qwen4 model card asks for "matching December 17, 2026
nightlies: OpenVINO `2027.0.0.dev20261217`, OpenVINO GenAI and OpenVINO Tokenizers `2027.0.0.0.dev20261217`", from
Intel's wheel index; so a private environment, `~/.local/share/openvino-notes/venv` (543 MB; Python 3.14.10), with
`openvino` 2027.0.0.dev20261231 (build 24604), `openvino-genai` and `openvino-tokenizers` 2027.0.0.0.dev20261231, made
by pip in 61 s at 02:23. "OpenVINO 2027.0" is not a release on PyPI: the row of it in `arc-ecosystem.md` (xe-serve's
"External OpenVINO 2027.0 reference", and cascadia's "OpenVINO GenAI 2027.0 dev preview") is such a nightly.
**This card, as OpenVINO reads it** (a device query at 02:25, no engine running): devices `CPU`, `GPU`; "GPU: Intel(R)
Arc(TM) B390 GPU (iGPU)"; `DEVICE_TYPE` `INTEGRATED`; "DEVICE_ARCHITECTURE GPU: vendor=0x8086 arch=v30.0.4" (the family
30 of `xmx.md`); `OPTIMIZATION_CAPABILITIES`
`FP32, BIN, FP16, BF16, INT8, GPU_HW_MATMUL, GPU_USM_MEMORY, EXPORT_IMPORT`; the device's whole memory 62,350,426,112 B.
**XMX: through the plugin's own kernels** (oneDNN's assembler behind them, as `engines.md` says of cascadia's plugin of
the day before); which kernels this model lands on the unit was not read.
**The model:** `OpenVINO/Qwen4-35B-A3B-int4-ov` at `229407d7` (modified 2026-12-18): 29 files, 31.7 GB, the language
model 19.69 GB, the n-gram embeddings 10.56, the text embeddings 0.51, an MTP draft model 0.47, the vision tower and its
merger 0.44; "converted ... using Optimum Intel `2d0d633` and NNCF `3.5.0`. N-gram compression was applied"; "has not
been fully validated with OpenVINO and uses development versions"; fetched 02:19–02:42, 29 of 29 by the Hub's hashes
(`models.md`).
**The server is this repository's own:** `scripts/b390-openvino/serve.py`, a `VLMPipeline` on the folder behind
`GET /health`, `GET /v1/models` and `POST /v1/completions`, plain or streamed as server-sent events, raw prompts (no
chat template), greedy by `do_sample` false, the pipeline's `PerfMetrics` in each reply's `usage` and `timings`;
`--draft` adds `ov_genai.draft_model` with the card's settings (`num_assistant_tokens` 1,
`assistant_confidence_threshold` 0.0); `--kv-gb N` makes a continuous-batching pipeline with a cache of N GB. The text
pipeline, `LLMPipeline`, loads the folder in 23 s and then cannot run it ("Model should have 3 or 4 inputs ... but you
have '5' inputs"): the model card's `VLMPipeline` is the one. **The launcher:** `~/local/bin/run-openvino`
(`bin/run-openvino`): the server through a link named `openvino-serve` in the environment's own `bin` (so
`engine-running` lists it and `stop-engine` can signal it), port 8000, the draft model on by default. The chain is
`scripts/measured-round/chain.sh` with `scripts/b390-openvino/variants.txt`.
**What running it takes here:**

- **Ready in 18–25 s**, both with and without the draft model.
- **Memory: no rule, and the draft model is dear.** By the kernel: 19.8–21.5 GiB resident at idle (GPUActive 22.3–23.2
  GiB; MemAvailable 26.4–28.6 GiB from 48–50), 26.3 GiB after a 32K prompt without the draft (GPUActive 28.0–28.5),
  32.9–34.6 GiB with it (MemAvailable 8.3 GiB, the least the host was left all night). Nothing caps a start: the
  folder's size and the context asked for do (`memory.md`, its section).
- **Stopping:** one SIGTERM: "stopped", gone in 1–2 s on six starts. The first form of the server did not go: its
  threads were waited for at the exit, and one idle keep-alive connection (this harness's, to the port) held the process
  alive after "stopped". With the GPU still by the kernel's counters the process was killed (02:50:48): its memory back
  in a second, no fault line. The server now times idle connections out and waits only for the generations in flight.
- **Several streams: not obtained.** The continuous-batching pipeline (a cache of 6 GB, four sequences) serves one
  request at a time, but of two that arrive together one fails inside GenAI, with the draft model (03:04) and without it
  (03:06) alike: "Check 'm_position_ids.get_shape()[2] == inputs_embeds_size' failed ... Qwen4Exp prompt positions must
  match the input embedding sequence". So every stream figure below is of the one-sequence pipeline, requests served one
  after the other.

**Measured here (2027-01-02, 02:52–02:54 and 03:01–03:03, mains; this repository's golden prompts through
`scripts/measured-round/round.py`, the client's figures; `benchmarks.md` has the steps):** tokens a second.

| | plain | with the MTP draft model | xe-serve's OpenVINO 2027.0 reference, a B390 | the port | B-Line |
|---|---|---|---|---|---|
| one stream, 128 tokens: prose / code / cjk | 27.6 / 29.4 / 28.9 | 33.9 / 42.9 / 33.9 (first token 1.294 s on the first answer) | 30.3–32.7 | 34–36 plain; 39 / 168 / 68 with its MTP head | 28.8–32.6 plain; 40.7–54.0 with DBlaze-V4 |
| 2 and 4 streams, 256 tokens each | one after the other: 28.5 and 29.0 tok/s aggregate | one after the other: 35.8 and 35.5 | none published | one slot | one slot |
| the prompt pass at 2,392 / 8,754 / 32,823 tokens | 741 / 976 / 1,026 | 795 / 971 / 1,058 | 1,134–2,012 | 2,200–2,500 | 2,000–2,600 |

The draft model's gain is in decode alone (+23 % on prose and cjk, +46 % on code): the prompt pass is the same with and
without it. The code answer runs to 126 tokens with the draft and 128 without.
**Against the two engines installed:** on other weights (Intel's int4 with n-gram compression, 31.7 GB, against the
port's 41 and B-Line's 42), so a placement. Plain it is under the port and inside B-Line's range; with its MTP draft
under the port's MTP head on all three prompts and about B-Line's DBlaze-V4; a third of the port's prompt pass; and no
several streams here, where the row cascadia's people published (two Windows machines, 37.5 tok/s at one request to 310
at sixteen) says the runtime can batch. Not a candidate beside the two: slower at both ends on this model, a nightly
that fails on concurrent requests, and a server of this repository's own to keep. What it shows: OpenVINO reads this
card as `arch=v30.0.4` with the matrix unit among its capabilities, and its Qwen4 export runs on it at the first try.

Evidence: `scripts/b390-openvino/logs/` (the starts' logs and the chains' output),
`scripts/measured-round/logs/openvino-0102-*/`, the model card and the install log under `/tmp/opencode/openvino-run/`
(tmpfs).

### marfrit/arcint (inspected 2027-01-01)

An OpenAI-compatible server in C++ (Apache-2.0) around `libllama`: llama.cpp pinned at `74e7f44` (2026-12-03,
"model: qwen4") with a patch series of 440 files and 197,787 lines applied in byte order
(`contrib/llama.cpp/apply-series.sh`): K-quant, i-quant, NVFP4 and MXFP4 GEMMs on the Intel XMX units through
ggml's OpenCL backend, flash-attention ports, a paged KV, MTP, DFlash2 and DSpark drafting, a host-RAM expert
cache for MoEs larger than a card. Its own 37,926 lines of source carry the HTTP surface, chat templates and
dialects, tool calls, a loop guard, strict request fields, context checkpoints, vision (`--mmproj`), TTS and
embeddings; companion packages serve stable-diffusion.cpp and whisper.cpp. In scope: "Intel Arc Pro B70/B60 on
Linux"; a third party is mending the A770 (pull request 15). Nowhere does the tree name the B390, an Xe3 part or
an integrated GPU. Repository made 2026-08-29; 2,837 commits on `main`, the clone's 2,482 from 2026-09-11 on
2,472 one author's; `v2.0.1` of 2026-12-27 the last tag; 204 test files of 74,993 lines, twice the source. By
the GitHub API (read 2027-01-01 about 17:35): 39 stars, 6 forks, 2 watchers, 15 issues and pull requests in all
and 2 open, issue 14 and that pull request: Inkling-2-Mini in production on a B60 losing every draft to a 0 %
DSpark acceptance until a restart (1.9.3, opened 2026-12-17). Not installed, and nothing of it run on the GPU.

**XMX, read in the code (2027-01-01).** The patch series does what its README says: of the 109 `.cl` files the 440
patches add, 19 call the matrix intrinsics (58 `intel_sub_group_i8_i8_matrix_mad_k32`, 24 `f16_f16_..._k16`, 4 bf16) and
40 declare the sub-group width; the runtime compiles them at the first start, so nothing is built for a die. The ids the
series names are the two Battlemage cards (`0xe223`, `0xe211`). One file uses the block builtins without the width in
the same file, `kernels/mul_mv_q8_0_f32_flat.cl` (18 kernels): the first thing to watch here, since the Xe3 compiler
takes a kernel without it as SIMD32 (`arc-ecosystem.md`, "What the Xe3 compiler did"). So on this card the work is the
memory rule and the probe above, not the kernels.

**The card, read without a model (2027-01-01, no engine running).** `clinfo` at 17:36: three platforms. The
compute runtime's (`26.44.40734`), "Intel(R) OpenCL Graphics (integrated)": one GPU, `Intel(R) Arc(TM) B390 GPU`,
Intel device id `0xb080`, `CL_DEVICE_GLOBAL_MEM_SIZE` 62,350,426,112 B (58.07 GiB, 93 % of the RAM),
`CL_DEVICE_MAX_COMPUTE_UNITS` 96, and the extensions the patches name by string, all present:
`cl_intel_subgroup_2d_block_io`, `cl_intel_subgroup_matrix_multiply_accumulate`, `cl_intel_subgroups_short`,
`cl_intel_subgroup_local_block_io`, `cl_intel_required_subgroup_size`, `cl_intel_device_attribute_query`,
`cl_khr_fp16`. oneAPI's ICD ("Intel(R) OpenCL"): the CPU alone. Mesa's `rusticl` (26.3.3): a second B390, "Mesa
Intel(R) Arc(tm) B390 (PTL)", 62.24 GiB and a 1 GiB top allocation. So two GPUs are visible, and arcint refuses a
start that chooses none (`src/exec/opencl_card_select.cpp`: "2 GPU devices are visible and no card was chosen"):
`--device GPU.0` takes the first in the loader's order, the runtime's here; `--device B390` matches both and is
refused.

`DRM_XE_DEVICE_QUERY_MEM_REGIONS` on `/dev/dri/renderD128`, the ioctl of the patches' card probe, put to the
driver by hand at 17:38: one region, class 0 (system), 66,832,220,160 B (62.24 GiB: all of RAM), 1,993,011,200 B
used; no VRAM region. arcint would not get that far: its probe (`llama_device_card_memory`, patches `0160` and
`0000-08`) first looks for this process's xe clients in `/proc/self/fdinfo` and keeps an entry only if it has a
`drm-resident-vram0` line, and this kernel's (7.4) fdinfo lists the `-system`, `-gtt` and `-stolen` families and
none of it. Either way the probe fails by its own rule ("A reply with no VRAM region is a failed query"), and the
spill guard, which on a B60 or a B70 bounds a start by the driver's region total, here takes OpenCL's global size
for the card: a budget of 58.07 GiB, over a warning of its own that the figure "is not the figure allocations come
out of". With no client found, the guard's residency term stays 0, and the expert cache's slot loan, the KV memory
it lends during a prefill, falls back to the buffer sum and OpenCL's figure (read from the patch, not run).

**Known speed on the B60 and the B70: the project's own, on other machines** (the README, "Measured Speed", and
`DESIGN.md`; runtime 26.27). Tokens a second: plain decode, with a drafter, the prompt pass. The other two columns
are this machine's (`benchmarks.md`), measured on the GPTQ and B-Line packs with this repository's prompts, not on
GGUFs with theirs: a placement, not a round.

| Model | arcint, published | the port, here | B-Line, here |
|---|---|---|---|
| Qwen3.8-27B | 19.9 (B60); ~48 with MTP 5; 844 (pp512), 707 at 55k | 6.9–7.3; 9.4–31.5; 407–1,048 | 7.5–7.6; 9.2–37.8; 793–877 |
| Qwen4-35B-A3B | 42.7–40.7 (B70, two arms of one gate, as served); none published | 34–36; 39–168; 2,200–2,500 | 28.8–32.6; 40.7–68.9; 2,000–2,600 |
| Muse-Glimmer-1.5-30B | none published | 7.6; 8.2–31.2; 458 | 7.6; 13.0–46.2; 831 |
| Inkling-2-Mini | 36.6 at depth 0 and 29.9 at 32k (B60; 45.3 and 39.0 on a B70); +22–28 % with DSpark; pp512 429–338 (B60) and 672–561 (B70), pp4096 1,171 (B60, the default-on paths) | 23.1–24.9; 23.6–47.8; 1,241 | 18.2–18.7; 12.9–38.8; 562 |

Against stock SYCL on the same cards it is behind or level on dense decode (Qwen3.8-27B: 19.9 against 20.8;
Qwen3.6-35B-A3B: 84.9 against 83.4; Llama 2 7B: 81.9 against 84.3) and ahead on the prompt pass (843.7 against
613.9; 2,331.9 against 1,334.1; 4,413 against 933–1,891). Its kernels are at the memory roofline of those cards
(issue 8: a Q8_0 matvec at 366–379 GB/s, "80–83 % of this card's HBM class"). Two users report. On a B70 (issue
8, 1.8.0) Inkling's tg128 came out 30.9 / 31.0 / 32.1 at depth 0 / 4k / 32k against the README's 45.3 / 41.6 /
39.0, "18–32 % below" and not attributed, the prompt pass at or above. On a B60 (issue 11, 1.8.3) Inkling IQ4_NL
served at 37.7–43.3, and Unsloth's UD-Q4_K_XL dropped its NVFP4 experts to the CPU (14 t/s). The B390 is in none
of these: the 2D K-quant tiles were searched on the B70 (`0xe223`) and are taken by device id there; a card it
does not know, this one, keeps the defaults (`0132-opencl-g31-kq2d-tiles.patch`), with 96 compute units against
their 256 and 160 to size its waves.

**What running it would take:**

- **The build:** the device-free stub build and its unit tests, run here on the CPU (2027-01-01, 17:37–17:40):
  CMake 4.5.2 configures in 0.4 s, GCC 16.2.1 builds `arcint`, `arcint-test` and the rest with 10 warnings (7
  `-Wmissing-field-initializers`) and no error; `ctest -L unit`: 34 of 34 pass in 52 s, the `tls` test skipped
  (no `-DARCINT_TLS=ON`); `arcint --stub --port 8797` boots and `/props` names `2.0.1 (af83421583e4)`, GNU 16.2.1.
  The serving build, llama.cpp at `74e7f44` with the 440 patches, was not attempted. Here already: `ocl-icd
  2.3.5`, `intel-compute-runtime 26.44.40734` (the README measured 26.27 and notes that 26.35 holds ~341 MiB
  more), `libdrm 2.4.134` with `/usr/include/drm/xe_drm.h`, which the card probe compiles against, and
  `level-zero-headers 1.34.0`. Not installed as a package: `opencl-headers` (oneAPI's copy is under
  `/opt/intel/oneapi/compiler/2026.3/include/CL/`; whether the build finds it is unread).
- **Models: GGUFs, and not one is on disk** (0 under `~/local/models`; 521 GB free on `/home`): the README's
  configurations are Qwen3.8-27B Q4_K_M, Inkling-2-Mini IQ4_NL (16.41 GiB, issue 8), Qwen4-35B-A3B Q4_K_M (its GGUF
  must carry `attention.recurrent_layers` and `full_attention_interval`) and Muse Glimmer 1.5 30B; the files
  lunatic-local's recipes name above are the same ones, about 65 GB.
- **Memory: no cap below the guard's budget.** The budget on this card is OpenCL's 58.07 GiB (above): a start
  accounting less than that passes, and the guard has no flag to lower the line. `--n-ctx` (0: the trained length,
  at most 32,768), `--llama-kv`, `--llama-swa-window`, `--parallel` and the drafter size the plan;
  `--llama-allow-spill <GiB>` only widens the rule, by a spill it asks the host's `MemAvailable` to cover above a
  2 GiB floor. A launcher here would size the context by arithmetic to hold what the port's caps hold (`memory.md`).
- **Stopping:** one `SIGTERM` or `SIGINT` sets the stop flag and "every request prepared while it is set carries it
  into the backend, which ends at its next token or ubatch boundary" (`src/http/server.cpp`). So one signal, idle
  or not: to be checked with a generation in flight before the rule is trusted.
- **First start:** the runtime compiles the OpenCL kernels once, "~90 s on a B70 against ~14 s warm"
  (`docs/docker.md`; the cache under `GGML_OPENCL_KERNEL_CACHE_DIR`).
- **Determinism:** "The B60's run-to-run determinism on this engine is not measured" (`DESIGN.md`); its acceptance
  gates compare the md5 of answers between two arms in one window.
- **Known limits of its own:** named lanes (`--lane-ctx`) are refused at start, a slot-collision defect in its
  paged KV (patch `0119`); Inkling 2 Mini needs a full GPU offload; the patch grows `ggml_tensor` by 64 bytes
  (`GGML_MAX_SRC=20`, `GGML_MAX_OP_PARAMS=80`), so tools built against stock llama.cpp do not link with it.
- **A launcher:** `--device GPU.0` (two GPUs are visible here), `--host 127.0.0.1` and port 8090 by default (8090
  is free here, 8080 is taken); `engine-running` lists `b70-serve`, `b70-decode` and `xenithium-server` by name,
  so `arcint` needs its name there and the launcher the check.

**Against the two engines installed:** by its own figures, measured on cards with memory of their own, ahead of
both on plain decode (19.9 against 6.9–7.6 on Qwen3.8-27B) and on their drafted figures (about 48 with MTP 5
against 9.4–31.5 and 9.2–37.8); behind the port on the prompt pass where it publishes one (844 at pp512 against
407–1,048; 429–338 against 1,241 on Inkling); silent on Muse Glimmer and on Qwen4's prompt pass. Its edge over
stock llama.cpp is the prompt pass and the MoE and hybrid kernels, not dense decode, and all of it was measured on
a B60 or a B70. What it has that neither has: the GGUF models neither reads (GPT-OSS 20B, Gemma 4 E4B, Mistral
Small 3.2, Cydonia 24B in the `runs` tier), Qwen3.8-Flash-Next through a host-RAM expert cache, TTS and
embeddings. A measured round on the four models is not worth 65 GB of GGUFs: lunatic-local, which names this card
in its recipes, is ahead of it for that. The round worth having is a GGUF-only model, and for it the memory rule
comes first: on this card arcint caps nothing below 58.07 GiB, and its expert cache and loan read a card this
machine does not have.

Evidence: clone at `/tmp/opencode/arcint` (`af83421`, 2026-12-27 02:41 +0100), `clinfo` output at
`/tmp/opencode/clinfo.txt` and `clinfo-raw.txt`, the region query's source and output under
`/tmp/opencode/xe-query/`, the stub build's logs at `/tmp/opencode/arcint-{cmake,build,ctest,stub}.log` and its
tree at `/tmp/opencode/arcint-build/`. `/tmp` is a tmpfs here, so none of this is durable.

### lunaroute/lunatic-local (inspected 2027-01-01; run 2027-01-02; removed 2027-01-02, history)

A single Rust binary that serves LLMs, vision, speech and "decisions" over HTTP (Apache-2.0, "Copyright 2026 LunaRoute,
Inc.": a hosted-inference company, whose service the README pitches). On Intel Arc it runs Vulkan through Mesa's ANV
("Xe2 and Xe3, including Panther Lake"), with kernels of its own for the die: SIMD32 forced on the heavy `M=8` shaders,
and int8 XMX cooperative-matrix GEMMs (`VK_KHR_cooperative_matrix`, the `8×16×32` `SINT8` shape;
`crates/vk/src/device.rs`). It reads GGUF, twenty quant types from `IQ2_XS` to `Q8_0`, and NVFP4 GGUF; a few HF
directories, on CUDA. It serves OpenAI Chat Completions and Responses, Anthropic Messages and `/v1/decisions`; prefix
caching; KV snapshots saved at `SIGTERM` and restored at start; `--slots N` concurrent greedy decode on Linux Vulkan for
Qwen4, Qwen3.x and Inkling; and a `proxy` mode that gives several models one address in `exclusive_pool` groups. First
commit 2026-11-19. Read 2027-01-01 from a clone: 641 commits, 557 of them one author's; 35 tags, `v0.9.0` of 2026-12-30,
87 commits on 2026-12-31 alone; 588,830 lines of Rust in 543 files and 88,709 lines of shaders in 165; 212 dated plan
and spec documents under `docs/superpowers/`. By the GitHub API at 16:37: no issue was ever filed (0 open, 0 closed), 16
open and 100 or more closed pull requests, 25 stars, 18 forks; the Linux `v0.9.0` archive shows 12 downloads. Installed
from its release and run on 2027-01-02: below.

**XMX, read again (2027-01-01).** The two Xe3 shapes it keys on are on this driver's list (`xmx.md`). 93 files name
cooperative matrices, shaders and their Rust hosts, among them `gemm_kq_xmx.comp`, `gemm_kq_q6k_xmx.comp`,
`qwen4_qsa_dec_xmx.comp`, `vit_fa_xmx.comp` and `asr_attn_xmx.comp`; and `crates/kernels/src/caramel_vk.rs`:
"Linear on Intel XMX (8x16x16 F16 cooperative matrices, SIMD16 subgroups)".

**The card, read without a model (2027-01-01).** `vulkaninfo` at 16:35, a driver query with no load: one
device, `Intel(R) Arc(tm) B390 (PTL)`, Mesa 26.3.3 (`vulkan-intel 3:26.3.3-1`; the recipes measured on 26.2.5
and 26.3.1), Vulkan 1.4.363, one heap of 50,124,165,120 B, 46.68 GiB, three quarters of the 62.24 GiB of RAM
(their 32 GB machine reports 23.16 GiB, the same fraction), and every extension the Xe3 path keys on
advertised: `VK_KHR_cooperative_matrix`, `VK_EXT_subgroup_size_control`, `VK_KHR_shader_float16_int8`,
`VK_KHR_16bit_storage`, `VK_KHR_vulkan_memory_model`. `ttm.pages_limit` is 8,158,230 pages, 31.12 GiB, here:
the default half of RAM, `-rw-r--r-- root root` under `/sys/module/ttm/parameters/`, nothing on the kernel
command line. The project treats that limit as part of an Intel UMA recipe, since every B390 recipe raises it
by hand (`ttm.pages_limit=5997757`, 22.9 GiB on a machine of 30.9 GiB, whose default of 15.43 GiB
`crates/cli/src/budget.rs` names as `LIMIT_GIB`), while `probe` applies it to AMD cards only and plans an Intel
iGPU against the heap ("ANV, Integrated UMA", `crates/cli/src/probe.rs`), not against `MemAvailable`. So
`probe` would say 46.68 GiB here, and whether an allocation past 31.12 GiB succeeds on `xe` is not read. No
GGUF is on disk (0 under `~/local/models`); 524 GB free on `/home`.

**Known speed on the B390: the project's own, on another machine.** A Core Ultra X7 358H at 35 W PL1 with
30.9 GiB of RAM, a 23.16 GiB Vulkan heap and Mesa 26.2.5 or 26.3.1, its GPU `8086:b082` (this one is
`8086:B080`); the `*-arc-b390.md` recipes and `docs/BENCHMARKS.md`, read 2027-01-01. Tokens a second: plain
decode, with its drafter, the prompt pass. Each range spans the prompts and builds of its recipe. The other two
columns are this machine's (`benchmarks.md`; the port's Qwen3.8-27B is on 2.1.0), measured on the GPTQ and
B-Line packs with this repository's prompts, not on GGUFs with theirs: a placement, not a round.

| Model | lunatic-local, published | the port, here | B-Line, here |
|---|---|---|---|
| Qwen3.8-27B | 5.3–6.9; 8.8–11.2; 150–179 | 6.9–7.3; 9.4–31.5; 407–1,048 | 7.5–7.6; 9.2–37.8; 793–877 |
| Qwen4-35B-A3B | 26–32; 36–48; 930–1,300 | 34–36; 39–168; 2,200–2,500 | 28.8–32.6; 40.7–68.9; 2,000–2,600 |
| Muse-Glimmer-1.5-30B | 6.1–6.7; 14.6–18.2; 51–307 | 7.6; 8.2–31.2; 458 | 7.6; 13.0–46.2; 831 |
| Inkling-2-Mini | 23.5; 25.7–34.5; none published | 23.1–24.9; 23.6–47.8; 1,241 | 18.2–18.7; 12.9–38.8; 562 |

The prompt pass of the two engines on Inkling is on 34,000 ids. Their drafters are MTP for Qwen4 and Qwen3.8 (two
tokens verified), DFlash-2 for Qwen4 and Muse Glimmer, DSpark for Inkling. Their counting prompts run far ahead of
these ranges (Qwen4's `BurstEdit` 69–82, Muse at 40.6) and are left out. Qwen4 with its experts streamed from NVMe,
their mode for a 15 GiB scope, decodes at 16–24 plain; a machine with 62 GiB would not stream a 4-bit file. Against
the GGUF engines this machine has run (history, `benchmarks.md`), it is ahead on Qwen4: XeMaya and xpu-serve read a
prompt at 325–350 and 750–790 tok/s, and decoded at 34–36 and 43–44 with a drafter.

**Run here (2027-01-02, on the user's word):**

- **The binary:** the release `v0.9.0` (2026-12-30), `lunatic-local-v0.9.0-x86_64-unknown-linux-gnu.tar.gz`, 50.1 MB,
  its SHA-256 the release's digest (`79b7d2f5a5da…`, as the first reading had it), unpacked under
  `~/.local/share/lunatic-local/0.9.0/` (the binary 108 MB, `perf_inkling`, the README and `AGENTS.md`); no installer,
  no root. `lunatic-local 0.9.0`.
- **The card, read by its `probe`** (02:00, no engine running): "Linux CachyOS · Intel(R) Core(TM) Ultra X9 388H; RAM:
  62.2 GiB total; CPU ASR: avx2 (12 threads, int8-act GEMV), AVX-VNNI available"; "GPUs: [0] Intel(R) Arc(tm) B390 (PTL)
  (Vulkan 1.3) · effective GPU budget 46.7 GiB · ANV, Integrated UMA, XMX ASR, Vulkan 1.4.363"; "Target: Intel Arc Xe2 /
  Xe3 (Arc B390 / Panther Lake) [id: intel-arc]". Its model table: "Qwen4-35B-A3B IQ4_XS 20.1 GiB Recommended".
- **The model:** its recipe for this card, Qwen4-35B-A3B `UD-IQ4_XS` (`unsloth/Qwen4-35B-A3B-GGUF` at `e1bd2361`: the
  model 20.5 GB and the PLE table in its second shard, 11.5 GB, both by the Hub's hashes) with the DFlash-2 file
  `dflash-Qwen4-35B-A3B-Q4_K_M.gguf` beside it (`models.md`). The first load wrote a sidecar, the re-laid-out weights,
  in the store: `…-00001-of-00002.qsc`, 20,506,030,080 B, and the drafter's, 229 MB; a second copy of the weights, by
  design.
- **The plan, by its `info`** (the model at 131,072 tokens, one slot, inside a scope of 40 GiB): weights 19.72 GiB, KV
  1.46, state 0.18, fixed 0.29; "total 21.65 GiB / card (GPU heap 46.68 GiB / card)"; "non-pool 23189 MiB, safe budget
  26207 MiB; omitted extra history banks". The server at a start prints "non-pool 32125 MiB, safe budget 40869 MiB" with
  one slot (28982 MiB with four), figures wider than what the kernel then sees (`memory.md`, its section).
- **The launcher:** `~/local/bin/run-lunatic` (`bin/run-lunatic`): `lunatic-local serve` on the first shard, the
  context 131,072, one slot, the DFlash-2 drafter by default (`DRAFT=0`), port 8096; the binary's own name is what
  `engine-running` lists. The chain is `scripts/measured-round/chain.sh` with `scripts/b390-lunatic/variants.txt`.
- **Memory:** no cap of its own. By the kernel: 20.86 GiB resident with one slot and no drafter, 21.44 with it, 26.95
  with four slots (GPUActive 22.50, 23.09 and 28.59 GiB; MemAvailable 28.4, 27.6 and 22.2 GiB from about 49.8). Ready in
  32–48 s, the first start included.
- **Stopping:** one SIGTERM: "received shutdown signal, flushing MoE profile & kv snapshot, exiting cleanly...", gone
  in 0–1 s on four stops. By its code (`crates/serve/src/http.rs`), the accept loop stops and then takes the engine
  lock, so a generation in flight finishes before it goes; none was tried.
- **The bare code prompt ends at once on these weights:** `/v1/completions` answers with `completion_tokens: 0`,
  `finish_reason: stop`: the model's first greedy token is its end-of-text. With `ignore_eos` the reply begins with a
  literal `<|endoftext|>` and a Go program; with a trailing newline, `def main(): ...` in Python; as a chat turn without
  thinking, "# Code Review: `clamp` Function". So its round takes the port's three golden prompts with a newline after
  the code one (`scripts/b390-lunatic/prompts`); the other two engines' answers to the bare prompt are code.
- **The stream:** pieces come in bursts (128 tokens in 97–115 pieces); the server's own lines (`lunatic: done`, with
  `first_ms`, `gen` and `total_ms`) agree with the client's rates.

**Measured here (2027-01-02, 02:14–02:20, mains; this repository's prompts through
`scripts/measured-round/round.py`; `benchmarks.md` has the steps):** tokens a second.

| | one slot, no drafter | one slot, DFlash-2 | four slots, DFlash-2 | the port | B-Line |
|---|---|---|---|---|---|
| one stream: prose / code / cjk, 128 tokens | 30.8 / 33.0 / 32.9 | 32.1 / 59.3 / 31.4 | 29.5 / 60.1 / 31.2 | 34–36 plain; 39 / 168 / 68 with its MTP head | 28.8–32.6 plain; 40.7–54.0 with DBlaze-V4 |
| 2 streams, 256 tokens each | one after the other: 33.4 aggregate | one after the other: 35.6 | 38.6 aggregate; 53.6 while both decode | one slot | one slot |
| 4 streams, 256 tokens each | one after the other: 33.4 | one after the other: 33.3 | 56.8 aggregate; 71.9 while all decode | one slot | one slot |
| the prompt pass at 2,392 / 8,754 / 32,826 tokens | 968 / 1,019 / 1,067 | 992 / 1,042 / 1,079 | 1,001 / 1,056 / 1,089 | 2,200–2,500 | 2,000–2,600 |

Their record on another B390 for this pack: plain 26–32, drafted 36–48, the prompt pass 930–1,300 (above): level. The
code answer ends by itself at 64 tokens (plain and drafted alike), so its rate is over 63 tokens.

**Against the two engines installed:** on other weights (a 20.5 GB GGUF with the PLE table beside it, against the port's
41 GB and B-Line's 42). Plain it is level with B-Line and just under the port; with DFlash-2 it gains 1 tok/s on prose
and loses 2 on cjk (their heads say "the Vulkan kernels are not run-to-run deterministic"; drafting that changes no
token is not its claim), and reaches 59–60 on code, where the port's MTP head reaches 168; the prompt pass is half the
port's. What neither has given this card before last night it does give: four streams decoding at once, 72 tok/s while
all four run, for 27 GiB (SGLang's recipe: 102 on 24 GiB). A candidate to keep for a small pack and several streams,
behind SGLang on both; on the user's word.

Evidence: `scripts/b390-lunatic/logs/` (the starts' logs, the chains' output),
`scripts/measured-round/logs/lunatic-0102-*/`, the probe's requests and answers under `/tmp/opencode/lunatic-run/`
(tmpfs), the clone at `/tmp/opencode/lunatic-local` (`42d14e9`), which is not durable either.

### zml/zml (inspected 2027-01-01)

A Zig framework that compiles a model's program to XLA (StableHLO) and runs it through PJRT on CUDA, ROCm, Metal, TPU,
Neuron, Furiosa, CPU and, marked "EXPERIMENTAL", oneAPI (Apache-2.0, 4,565 stars, 227 forks, made 2024-09-24, pushed
2026-12-31; read at `5816e84` of 2026-12-24, 833 files). It is not a server: `examples/llm` is a command-line chat for
Llama 3.1, Qwen 3.5 (dense and MoE) and LFM 2.5, built with Bazel. Not installed, and nothing of it run on the GPU.

**XMX: yes, in kernels of its own, and in the plugin's Triton.** `dsl/xegpu` emits upstream MLIR's `xegpu` dialect, and
its kernels call `xegpu.dpas` (`b.dpas`): the flash-attention decode and prefill (3 and 6 calls), which take bf16 or
fp16 and refuse other dtypes, and the paged-attention kernels (2, 6 and 7) (`zml/kernels/*/xegpu/`;
`dsl/xegpu/README.md` names "XeHPC / PVC, Xe2 / Battlemage, Xe3P"). The lowering is in the Intel plugin, a prebuilt
OpenXLA binary the build fetches
(`platforms/oneapi/oneapi.bzl`: `zml-oneapi-linux-amd64.tar.zst`, 236,106,887 B, its sha256 as pinned; downloaded
20:40). Its `libzml_oneapi.so`, 529,809,505 B and not stripped, holds XLA's SYCL stream executor, the XeGPU-to-XeVM
compiler (`DpasOp`, `MMAOp`), Triton's Intel backend (`BlockedToDPAS<mlir::triton::DotOp>`, `MatrixDPASOp`), oneDNN's
GemmStone assembler (`dpas_t`) and MKL. So a dense dot takes XLA's Triton GEMM fusion or its LLVM emitter; which of them
on this target was not read. MoE goes through Triton on oneAPI (`zml/kernels/moe/moe.zig`).

**This card: not named, and the die is known to the plugin.** The tree never names the B390, Panther Lake or an iGPU
(its one "Xe3" is "Xe3P", the discrete die). The plugin brings its own driver stack (compute runtime 26.40.40196, IGC,
SYCL 9, a Level Zero loader, loaded through `ZE_ENABLE_ALT_DRIVERS`), and that runtime's `supported_devices.json` lists
`ptl-h` with device id 45184, `0xB080`, this card, under the family `xe3`. The plugin classes a device by one value of
`zeDeviceGetProperties`, the `ipVersion` of `ze_device_ip_version_ext_t`: `ipVersion >> 22` against a family number and
bits 14–21 against a range (`OneAPIComputeCapability::kXeArchInfos`, fourteen entries read out of the binary, in
`CreateOneApiDeviceDescription`). By that arithmetic a `ptl-h` value of `0x07800004` is family 30, `Xe3`, not `Unknown`.
Not run, so not seen.

**What running it would take:**

- **The build:** Bazel with `rules_zig` 0.17.0 and 39 `bazel_dep` and archive entries in `MODULE.bazel`; the plugin as
  above. CI builds the oneAPI target with `run_tests: false` (`.github/workflows/ci.yaml`).
- **Memory: it preallocates 90 % of what the device reports.** `zml/core/platform.zig`: the oneAPI platform's allocator
  is `bfc` with `preallocate = true` and `memory_fraction = 0.90` ("bump memory fraction from XLA defaults of 75 % to
  90 %"), against a device that here reports 58.07 GiB (the arcint section): 52 GiB taken at the start, on a machine
  where an uncapped start has been killed by the kernel (`memory.md`). A program sets the fraction when it is compiled;
  `examples/llm` has no flag for it, so that example needs a one-line change. Its own note on the plugin: "Small SYCL
  graphs consume device memory outside the XLA buffer pool" (`zml/core/Compiler.zig`).
- **Two places that model a bigger card.** The decode plan normalizes the core count as "128 or more: divide by 8, else
  itself" (`flash_attention/xegpu/xegpu.zig`: "oneAPI PJRT reports Xe-core count (32 on Arc Pro B70) or XVE count
  (256)"), so 96 EUs would be taken for 96 cores. The paged-attention Triton path fits its tiles to "B70 shared memory".
- **Models:** Hugging Face directories of safetensors; its quantized kinds are MXFP4, MXFP8, NVFP4 and FP8
  (`zml/quantization/`), none of them the GPTQ, AutoRound or compressed-tensors packs on this disk. No sharding ("only
  models that fit in the GPU memory"), one GPU, Linux.

**Against the two engines installed:** a framework whose Intel path is a nine-day-old plugin and whose own kernels on
it are the attention only; nothing to serve the four models as packed here, and a memory rule that is the opposite of
this machine's. Worth keeping in view for one thing: its XeGPU kernels are the plainest statement found of how to
write this die's matrix unit from Zig.

Evidence: clone at `/tmp/opencode/zml` (`5816e84`), the plugin unpacked at `/tmp/opencode/zml-oneapi/`, with
`libzml_oneapi.strings`, `libzml_oneapi.nm` and `refs.txt` beside it. `/tmp` is a tmpfs here, so none of this is
durable.

### kindlingai/tessera (inspected 2027-01-01)

A multi-platform inference engine in Rust (MIT, 188 stars, 36 forks, made 2026-11-09, pushed 2027-01-01, 2,874 Rust
files; read at `ae199af`). The platforms its README lists are CUDA, ROCm, Metal and CPU; the Intel GPU is a fifth one it
does not list, under `engine/gpu/gpukit/src/intel/` (Level Zero, 932 lines; `ocloc` through `libocloc.so`, 177) and four
sets of lowering rules that write OpenCL C at plan time: `engine/rules/intel-linear` (37 files, 14,410 lines),
`intel-attention` (20, 6,555), `intel-trellis` (32, 14,496) and `intel-relu2` (9, 1,940). Models are chosen from
`config.json`, among some forty architectures `qwen35`, `qwen4_exp`, `muse_glimmer` and `inkling2`, the families of the
four models here. Not installed, and nothing of it run on the GPU.

**XMX: yes, in the rules' kernels.** `mm.kernel` opens with "Intel Xe2 XMX BF16 DPAS GEMM kernels" and its main loop is
`intel_sub_group_bf16_bf16_matrix_mad_k16`; the same intrinsic is in `attend.kernel` (the score and the value products),
in `qsa_intel_score.kernel` and in the trellis `prefill.kernel`; the sub-group width is declared in 28 files. The
CHANGELOG's line for the port: "intel: add Xe2 XMX DPAS matmul, SIMD16 GEMV, DeltaNet, Conv1d, and FlashAttention-2
(#1623)".

**This card: not named, and the kernels compile for it.** Nothing in the tree names the B390 or Panther Lake; what it
knows is one platform file, `intel-xe2.json` (`"matches": ["intel 0xe2*"]`, the bf16 tile 8×16×16), six Battlemage
bandwidth rows in `chips.json` and one B70 preset in `presets.json`. The device layer is generous: every Level Zero
device of vendor `0x8086` is listed, an integrated one (`flags & 1`) is described with the host's memory, and its
arch is its PCI id, `0xb080` here (`intel/mod.rs`). That id is also the `ocloc` target (`ocloc compile`,
`-device <PCI id>`, `-spv_only`), the SPIR-V then compiled by the driver. Put to this machine's `ocloc` (26.44) at
20:56, with the prelude its Rust builds around `mm.kernel`: `-device 0xb080` answers "Auto-detected target ...
ptl-h-a0", the SPIR-V is byte-identical to the B70's (`-device 0xe223`, `bmg-g31`: 48,592 B each), and the two
binaries, 96,080 and 98,064 B, each hold eight `dpas.8x8` instructions and no spill line.

**What running it would take:**

- **A row for the die.** Without one `native_bf16()` is false on this card (`platform.rs`: for Intel it is
  `bf16_tile().is_some()`), so the planner would not take bf16 as native: a `platforms/intel-xe3.json` beside the Xe2
  file, a bandwidth row for `0xb080` (the fallback in the code computes one from a memory clock and a bus width), and a
  preset.
- **The build:** Rust 1.99.1 pinned in `rust-toolchain.toml` (1.101.0 is installed), the `intel` feature, and
  `libocloc.so` at run time (it is here).
- **Memory:** `engine/gpu/platform/src/pressure.rs` reads `MemAvailable` with a headroom of 4,096 MiB; the CLI has
  `--vram-gib` and `--host-gib` overrides and a recipe filter `integrated`. Whether a serve is capped by any of them was
  not read.
- **Models:** Hugging Face directories; no pack on this disk is its format.
- **Not read:** the server's port and stop rule; the tiles it would choose for 12 cores and a 32-lane sub-group.

**Against the two engines installed:** of the engines read today, the one whose matrix kernels reach this die with the
least work: no kernel to rewrite, three small files to add, then whatever the planner does with 12 cores. Not yet a
candidate, since nothing of it has run here and its Intel path is unlisted; a first measured round would be cheap.

Evidence: clone at `/tmp/opencode/tessera` (`ae199af`); the compiles, binaries and disassembly under
`/tmp/opencode/ocloc-tessera/mmfull.*` and `mmisa.*`. `/tmp` is a tmpfs here, so none of this is durable.

### Niko1221/Strata (inspected 2027-01-01; run 2027-01-02; removed 2027-01-02, history)

"Big AI models on any consumer hardware": an engine in C++ and CUDA (MIT, 72,748 stars, made 2026-09-24, pushed
2026-12-31, `v0.2.48` of that day; read at `0ad1f3d`, 11,869 files) with Metal, HIP and SYCL ports of its own engine,
behind one Python server ("OpenAI and Anthropic APIs, streaming, tool calls, MCP and the web app are unchanged") and a
desktop Terminal that installs the engine packages. Its families are Qwen3.8-Flash-Next, Qwen4-35B-A3B, Inkling-2-Mini,
Muse-Glimmer 1.5, Hy4-Flash, Ling 3.2, Nemotron and Swift, from GGUF files or its own `.strata` packs. The Intel port is
`engine/sycl/` (478 files) and `engine/src/inkling2/sycl/`, "an official platform since 0.1.40.2" (pull request 423).
Installed by its Terminal and run on 2027-01-02: below.

**XMX: yes, written three ways.** `joint_matrix` in 58 files (1,412 hits), ESIMD `dpas` in 78 (332), oneMKL in 26;
`engine/src/ling32/sycl/ling32_sy_k_moe_xmx.cpp`: "Battlemage (and PVC / Lunar Lake / Panther Lake) run joint_matrix
with 16-wide sub-groups, A 8x16, B 16x16, C 8x16; Alchemist ... with 8-wide sub-groups".

**This card: named, and measured on by its people.** `docs/INTEL_ARC.md`, "Integrated Arc GPUs: Lunar Lake (Xe2) and
Panther Lake (Xe3)": `intel_gpu_xe3()` is true for `intel_gpu_ptl_h` and `ptl_u` ("It has the Battlemage cards' matrix
(DPAS) units, 16- and 32-lane sub-groups and 256-register threads", `engine/sycl/include/strata/sycl_queue.hpp`), and
an Xe3 GPU "is classed with Battlemage" for kernels and defaults (`STRATA_INTEL_GEN`, `docs/INTEL.md`). One path is held
back on it by the engine itself: "Xe3 Panther Lake iGPUs (B390) SIGFPE in IGC on INT8 DPAS ESIMD prefill", so
`STRATA_PREFILL_MMQ` is off on Xe3 by default (issue 8448, `engine/sycl/src/prefill/esimd_moe.dp.cpp`).

**Memory: it counts the reclaimable pool, as the port does.** On such a GPU the room is "`MemAvailable`, plus the
pages the GPU driver keeps pooled from an earlier load (`GPUReclaim` in `/proc/meminfo` ...) less a headroom left for
the rest of the system (`STRATA_UMA_HEADROOM_GIB`, 6 GiB unless set)". And "`./setup.sh --backend sycl` still stops at
built-in graphics, so such a GPU runs from a run config written by hand". On Linux the Terminal fetches an engine
package, `linux-x86_64-sycl`, "compiled from SPIR-V at the first start"; `docs/data/release.json` lists a
`strata-glimmer-0.1.99-linux-x86_64-sycl` package as well.

**Known speed on the B390: theirs, on other machines.** Two records. First, `docs/INTEL_ARC.md`: an Arc Pro B390
(`8086:b086`), Core Ultra X9 388H, 62 GiB of LPDDR5X shared, Linux 7.2, compute runtime 26.35, Swift 1.5 IQ3_XXS at a
128K context: all 24,576 experts in one 39.97 GiB cache and at least 6.2 GiB of RAM left; decode 26.3 tok/s on a code
prompt and 20.4 on the answer to a 6K prompt (19.1 and 13.3 before this planning); a 6K prompt read at about 335 tok/s.
Second, `docs/bench-results/2026-12-06-community-arc-b390-igpu-qwen4-ud-q4-k-xl/`: a LattePanda Sigma 2, Core Ultra X7
358H, Arc B390 (`8086:b080`), 61 GB, Ubuntu 26.04, runtime 26.40.40196.15 and IGC 2.42.14; Qwen4-35B-A3B UD-Q4_K_XL
(33.74 GiB, 26.97 GiB of it on the device), `--kv int8`, MTP drafting. The prompt pass, medians of three: 993.5 tok/s at
4K, 1,201.6 at 16K, 1,193.4 at 32K. "chat decode 30.80 tok/s (27.20–42.90)". A 252,440-token cold read in 292.4 s (863.3
tok/s) with 30.1 tok/s of decode. And the fault: "The MMQ int8 DPAS prefill path does not compile on this GPU", the
engine dying with "IGC: Internal Compiler Error: Floating point exception", on NEO 26.27 with IGC 2.38.5 and on
26.40.40196.15 with 2.42.14 alike, so `STRATA_PREFILL_MMQ=0` is "mandatory on the B390 iGPU". This machine on the
model (`README.md`): the port 34–36 plain and 2,200–2,500 on the prompt pass, B-Line 28.8–32.6 and 2,000–2,600, on
other packs and other prompts: a placement, not a round.

**Run here (2027-01-02, on the user's word):**

- **The install:** the Terminal's one-line installer (`install.sh` of the release, 200 lines, read first: it downloads
  the Terminal archive named in the release's manifest, checks its SHA-256, unpacks it under
  `~/.local/share/strata/terminal/` and has it verify the release's signed feed; nothing outside the home directory and
  nothing for root): Strata 0.2.49 (build 0.1.101, its own Python 3.12.15; 354 MB on disk) at 23:40,
  `~/.local/bin/strata`. Its `update --check` names this PC's card `xe3-ptl` and gives it the generic engine 0.1.84
  linux-x86_64-sycl (195 MB; "oneAPI DPC++ 2026.1.1 (JIT from SPIR-V)"), passing over 0.1.97, which "has code for
  bmg-g31, bmg-g21".
- **Qwen4-35B-A3B: the engine its feed gives this card does not read the current file.** `unsloth/Qwen4-35B-A3B-GGUF`
  at `e1bd2361` (modified 2026-12-29), UD-Q4_K_XL in two shards, 34.10 GiB (`models.md`). `strata install --no-start`
  prepared it in 38 s: the shards indexed where they are, 162 tensors converted (80 exact, 82 rounded), a tokenizer
  under `~/local/packs`, the draft layer "off by default for UD-Q4_K_XL on this card because plain decoding with lookup
  is the faster start for this build on this Intel Arc card"; setup warned that the build "needs about 47 GiB of memory
  in all" and "this PC has less". The engine it installed for the model is `q4_lite` 0.1.84 again (the feed's newest
  `q4_lite`, 0.1.101, "has code for bmg-g31, bmg-g21"), and that engine stopped 5 s into the load at 00:22:20 with
  `strata generate: native dense projections: native dense: tensor absent from canonical table: blk.40.attn_k.weight`,
  the draft layer's tensors in the first shard. The community record of 2026-12-06 ran `q4_lite` 0.1.74 on the file as
  it was then (33.74 GiB).
- **Inkling-2-Mini SQ-20 runs, on two paths.** Strata's own pack (`strata-engine/Inkling-2-Mini-Strata` at `5623ceb4`:
  `Inkling-2-Mini-SQv2-20.strata`, 19,374,768,128 B, and the Vision shard; `dflash2.safetensors` from
  `strata-engine/Inkling-2-Mini-DFlash2` at `04ecd36f`; each by the size and the SHA-256 Strata pins; `models.md`),
  prepared in 5 s. Its engine, `strata-inkling` 0.1.101 linux-x86_64-sycl (29 MB; the feed's entry lists `spir64` among
  its archs, so this die is offered it), classes this GPU as `arch=Alchemist/Xe` by default. One oddity: the run config
  the installer wrote says `"backend": "hip"`, and the first start refused ("this PC needs hip (requested)") until the
  field read `sycl`.
- **The launcher:** `~/local/bin/run-strata` (`bin/run-strata`): `strata serve` on the run config, in the foreground,
  the server started through a link named `strata-serve` to the Terminal's private Python (the entry script hands over
  to whichever Python `STRATA_PYTHON` names, and seals the runtime off the user's site-packages only when it picks its
  own, so the launcher does that itself), so `engine-running` lists it and `stop-engine` can signal it. The engine's
  fast Intel Arc set is `STRATA_INK_INTELARC=1` (the `fast` variants of `scripts/b390-strata/variants.txt`, run by
  `scripts/measured-round/chain.sh`).
- **Memory:** 22.64 GiB resident on the default path (fp16 KV, 4,256 MiB at 131,072 tokens), 19.61 GiB on the fast set
  (fp8 KV, 2,240 MiB; a Q8 trunk that "saved 1054.2 MiB"; 512 experts transcoded to SF4, "saves 1829.0 MiB"), 0.9 GiB
  more with the drafter; all 3,072 experts on the GPU. Ready in 31–65 s. The pool it leaves behind (19.7–23.6 GiB) it
  takes back at its next start.
- **Stopping:** one SIGTERM to the server: "stopping ... [strata] stopped", gone in 2–3 s on six starts. With a request
  in flight it drains "for up to 30 s", then cancels and stops: the hung start below ended that way, 57 s after its one
  signal.
- **The fault (01:12:06):** with the drafter on the default path, six seconds into the first answer, the kernel logged
  `PAGEFAULT`, `Engine memory CAT error [18]: class=ccs`, `Engine reset`, `Timedout job ... in strata-inkling` and a
  device coredump (root's to read); the answer had stopped at 68 of 128 tokens, and the engine spun on one core until
  stopped. The desktop was not affected and every later start ran; the kernel's 105 lines are in
  `scripts/b390-strata/logs/strata-0102.dflash2-kernel.txt`. No other start faulted. So not with the drafter on the
  default path: `run-strata` serves the installer's config, whose `auto` drafting came up without it; for the drafter
  set `STRATA_INK_INTELARC=1` (the `fastdraft` variant), which took it without a fault.

**Measured here (2027-01-02, 00:53–01:45, mains; Inkling-2-Mini SQ-20; this repository's Inkling prompts through
`scripts/measured-round/round.py`; `benchmarks.md` has the steps):** tokens a second.

| | the default path (`arch=Alchemist/Xe`) | the fast set (`STRATA_INK_INTELARC=1`) | the port | B-Line |
|---|---|---|---|---|
| plain: prose / code / cjk, 128 tokens | 12.0 / 12.3 / 12.1 | 17.1 / 17.0 / 16.2 | 23.1 / 24.9 / 24.9 | 18.7 / 18.2 / 18.3 |
| with the drafter | the fault above | 38.6 / 32.2 / 14.9 (DFlash 2) | 45.8 / 47.8 / 23.6 (DFlash 2) | 38.8 / 29.9 / 12.9 (DBlaze-FT-V4) |
| 2 and 4 streams at once | served one after the other, 11.9 tok/s aggregate | not measured | one slot | one slot |
| the prompt pass at 2,421 / 9,003 / 33,903 tokens | 72 / 68 / 51 | 107 / 100 / 66 | 1,241 at 34,000 | 562 at 34,000 |

The default path's `auto` drafting came up with `dflash2=0`. The fast set's code and cjk answers differ from the default
path's from their first line, as its own description allows (the "lossless default" against `--turbo`).

**Against the two engines installed:** on this card Strata is two engines. By its default it is behind both on
Inkling-2-Mini (half the port's plain decode, under a tenth of its prompt pass), and its drafter faults the GPU. With
its fast set it is level with B-Line's drafter on prose and ahead on code and cjk (38.6 against 38.8, 32.2 against 29.9,
14.9 against 12.9), behind the port's DFlash 2 on all three, behind both plain, an order of magnitude behind on the
prompt pass, and one sequence at a time. For Qwen4-35B-A3B it does not run here today. Not a candidate beside the two;
worth an issue to its project with the two findings (the `blk.40` tensors, the drafter's fault on `Alchemist/Xe`).

Evidence: `scripts/b390-strata/logs/` (the starts' logs, the chains' output, each round's `/metrics`), the installer's
and the fetches' logs under `/tmp/opencode/strata-run/` (tmpfs), the clone at `/tmp/opencode/strata` (`0ad1f3d`), which
is not durable either.

### SergiioB/xe-serve (inspected 2027-01-01)

A C++20 engine on Level Zero with no oneAPI, SYCL, Python or PyTorch: on Linux it links `ze_loader` and the threads
library and nothing else (`CMakeLists.txt`), and compiles its OpenCL C kernels ahead of time for the Battlemage cards
(`bmg_g21`, `bmg_g31`) or through Level Zero's JIT elsewhere (Apache-2.0, 234 stars, created 2026-12-03; version 0.20.1,
read at `c80a33c` of 2027-01-01, one commit behind `origin/main` at 21:21; 292,828 lines under `src/`, 145,486 under
`kernels/`). Twelve model families, among them Qwen4-35B-A3B (text and vision), Muse Glimmer 1.5, Gemma-4, Qwen3.5 and
3.8, Inkling-2, Llama 3.1 and 3.3 and NemotronH; three APIs (OpenAI Chat, Anthropic Messages, OpenAI Responses);
drafting by three heads (`--mtp-k`, DFlash-2, ngram PLE tables), "lossless" by its own check (`ndiff = 0`); and
continuous batching, `--max-concurrent` 1..32 on Qwen4, which neither engine installed here has run with on this card
(B-Line one slot, its section in this file; "more than one slot in either" under Not measured, `benchmarks.md`). Weights
as Hugging Face EXL3 safetensors read as downloaded, its own KroQ, XeBit and XeFITQ formats, and INT4 QAT: no GGUF, and
no pack on this disk in a form it reads. Not installed, and nothing of it run on the GPU.

**This card: named in 26 files, with a guide, a profile and two fixes for it.** The B390 in 11 files, Panther Lake
in 23, `0xB080` in 7: `install.sh`, `kernels/build_all.sh` and eight under `src/`, the rest its docs, tests and READMEs.
`classify_intel_gpu_arch` (`src/l0_runtime.cpp`): family 30 of `ipVersion >> 22`, or PCI `0xB080..0xB0BF`, is `ptl`,
"Intel Panther Lake Xe3-LPG iGPU (Arc B390)"; an integrated GPU of any other family is refused at startup.
`docs/LAPTOP-IGPU-GUIDE.md` is written for Lunar Lake and Panther Lake laptops. `classify_single_card`
(`src/quickstart_advisor.hpp`) puts a host of more than 40 GiB in `ptl_64g`, this machine among them: EXL3 4.17
(17.19 GiB), the LM4 PLE table (9.54 GiB), the 1207 MTP head at `--mtp-k 2`, `--kv-quant int8 --max-seq 262144`.
`gpu_bandwidth_gbps` (`src/device_topology.hpp`) gives the card 136 GB/s, the figure `arc-ecosystem.md` borrows, against
the 108–115 GB/s implied here. The README still sends "Intel AI PCs (Panther Lake, Lunar Lake, or Arrow Lake iGPU/NPU)"
to Cascadia, the first section above. Its CHANGELOG for 0.20.0 holds two corrections found on this die: a Qwen4 snapshot
restore wrote wrong bytes "on Arc B390" when a parked request resumed, because buffers packed back to back shared a
64-byte line; and the prefill fix in `arc-ecosystem.md`, "What the Xe3 compiler did".

**XMX: yes, in 38 of its 51 kernel files.** 1,994 calls of the matrix intrinsics:
`intel_sub_group_bf16_bf16_matrix_mad_k16` 1,320, `intel_sub_group_i8_i8_matrix_mad_k32` 594, the f16 one 166, `i8_u8`
10; 1,382 kernel declarations and 1,264 lines declaring the sub-group width; `dg2_dpas.h` swaps the intrinsics for
scalar DPAS on DG2 only. The prompt pass is where it spends the unit: "full `M > 8` XMX prefill" on `ptl` (the guide),
and `--prefill-precision int8`: "367 TOPS s8 x s8 INT8 prefill" (its usage text).

**Memory: the rule the port arrived at, with more kept back.** On an integrated GPU `uma_safe_total_vram_bytes`
(`src/vram_reserve.hpp`) caps the device at `MemAvailable` less 2 GiB (`kUmaOsHeadroomBytes`), and
`mem_available_from_meminfo` (`src/host_util.hpp`) reads "MemAvailable plus GPUReclaim", as the port and Strata do; the
engine's reserve is then 256 MiB (`kUmaVramReserveDefaultMb`), `XE_VRAM_CAP_GIB` caps harder, and a Qwen4 prefill chunk
is 1,024 tokens on an iGPU, never raised to 4,096 or 8,192 (`kUmaQwen4DefaultPrefillChunk`,
`qwen4_allow_large_prefill_upgrade`). A second budget, for pinned host memory, is sized from its own reading: 4 GiB kept
back by default and 1 GiB on a UMA GPU (`HostPinBudget::apply_uma_default`), not coordinated with the first, as their
audit says (item 5). With `MemAvailable` at 41.2 GiB (21:23) the engine would have found 39.2 GiB allocatable of
this machine's 62; the port's rule keeps nothing back and is capped by hand (`MAX_VRAM_GB`, "Memory rules on a B390").

**Stopping it:** one SIGINT or SIGTERM sets a flag and wakes the accept loop (`serve_signal`,
`src/http_worker_pool.hpp`): "First signal requests graceful cancellation of all in-flight generations (#266); a
second signal restores the default disposition and exits immediately". A prefill loop polls for it at most two chunks
ahead of the GPU (`PrefillAbortGate`, `src/prefill_abort_gate.hpp`); at the end the listening socket is closed and the
worker threads are joined before "[http] Shutdown complete." So the rule here would be the port's: one signal, and never
a second while work is in flight. `--idle-exit <duration>` stops an idle server by itself.

**Kernels on this die: JIT by default, behind a gate that fails closed.** `load_module` (`src/l0_runtime.cpp`) takes
`<stem>_ptl.bin` from the kernel directory if there is one, else `<stem>.spv` through `zeModuleCreate`, with
`-cl-intel-256-GRF-per-thread` rewritten to `-ze-opt-large-register-file` for every module but the "pure 128" ones
(`src/l0_module_path.hpp`); it switches on the NEO persistent cache under `~/.cache/xe-serve/neo_compiler_cache`, so
the cold compile is paid once (their guide: over 120 s cold on the full EXL3 module). After `zeKernelCreate`,
`register_kernel_props` reads `spillMemSize`: a required kernel (`get_kernel`) that spills throws at once, "zero-spill
kernel contract violated for required kernel ... (set XE_ALLOW_KERNEL_SPILLS=1 only for diagnostics)", and an optional
one (`try_get_kernel`) at its first dispatch. The kernel build, `kernels/build_all.sh`, has gates of its own: an exact
kernel count per module, 0 B of spill everywhere, and exactly 128 GRF for the kernels dispatched from the filtered
`_decode128` modules.

**The kernels under this machine's compiler** (`ocloc` 26.44, IGC 2.44.5; 21:26–21:36; the script's own command, target
table and gate functions, on the CPU only: with `-device ptl`, then with `-device 0xb080`, then once from the shipped
SPIR-V as the driver's JIT would; nothing on the GPU):

- All 63 modules build (44 sources, 19 built a second time with a filter), 2,656 kernels, every module with the count
  the script expects; 182 s at six jobs and 155 MiB of binaries; the slowest module `qwen4_exl3`, 208 kernels in 163 s
  on one core. The two device names agree on every module: kernel count, register count and spill byte (63 of 63).
- 45 modules pass the script's gates. The two whole-file modules that fail are XeFITQ v4's, the KroQ kernels:
  `xefitq_v4_prefill` (2 of 55 kernels spill, two epilogues at 1,472 B a thread) and `xefitq_v4_moe` (9 of 66, up to
  1,088 B).
- None of the 16 filtered modules passes, 11 of them on the register count alone: where the gate wants 128 GRF, this
  compiler gives their 803 dispatched kernels 64 (337), 96 (350), 128 (104), 32 (4) or 160 (8). That half of the gate is
  a contract of the build; the engine at run time never looks at the register count.
- 24 kernels in 7 modules spill, at most 1,472 B a thread. Those on the Qwen4 path: `qwen4_gdn_step_pipelined_f32`
  (256 B) in `qwen4_ops_decode128`, and seven `exl3_mul1_moe_dec_*` in `qwen4_exl3_decode128` (`_b5` and `_b7` 512 B,
  `_b6` and `_nk2_b6` 192 B, `_nk1_b6`, `_slab_b6` and `_slab_b10` 64 B). For that last module the three routes gave
  the same 115 kernels with the same register count and the same spill bytes (the JIT route in 17 s).
- **So a Qwen4 load would stop here, by the engine's own rule.** `Qwen4Engine::load_kernels` requires
  `qwen4_gdn_step_pipelined_f32` for every Qwen4 model, whatever the quant (`src/qwen4_model.cpp:6536`); the EXL3
  loaders of Qwen4, Gemma-4, Inkling-2 and Llama require `exl3_mul1_moe_dec_b5`, `_b6` and `_b7` besides
  (`qwen4_model.cpp:7044`, `gemma4_model.cpp:1208`, `inkling2_model.cpp:552`, `llama_model.cpp:784`); DeepSeek-V4.1's
  requires its two slab kernels (`deepseek_v41_model.cpp:1512`). The Muse Glimmer path requires none of the spilling
  names. On the authors' compiler these kernels hold 0 B on this die (their Gemma-4 receipt: "SPIR-V JIT, `0 B` spill
  after `gemma4_attn_prefill_xmx_su_bf16_d512` fix"); the IGC of their runs on this die is not stated, and their
  install script knows that the gate moves with the toolchain ("IGC 0-spill gate failure on some toolchains such as
  IGC 2.42.6").

**What running it would take:** a clone on disk and `./install.sh --install-bin` (cmake 4.5.2, g++ 16.2.1, ninja 1.13.2
and the Level Zero headers 1.34 are here; the script builds the Battlemage kernel pack with the local `ocloc` or
downloads it, ends by running `--list-devices`, and links `~/.local/bin/xe-serve` to its build); a model to download,
`turboderp/Qwen4-35B-A3B-exl3` at 13.40 GiB (3.17 bpw) or 17.19 GiB (4.17), with the PLE table and the MTP head if
wanted; `--port 8000`, free here (8080 is the launcher's default and is taken on this machine); `--no-update-check`,
since a server otherwise asks `api.github.com` for the latest release once in 24 hours (`XE_SERVE_NO_UPDATE_CHECK=1`
and `DO_NOT_TRACK=1` also silence it); and then one of two things, because the Qwen4 load fails closed under IGC 2.44.5:
`XE_ALLOW_KERNEL_SPILLS=1`, which the engine marks as diagnostics, or kernels that hold 0 B on this compiler, which are
its authors' to write. An AOT `ptl` pack would cut the start, but its own script stops at the first failed gate here
(`ALLOW_MISSING_KERNELS=1` with `KERNEL_GATE_FREE_DEVS=ptl` relaxes them), and a pack built that way still spills.
Before a model: `xe-serve --list-devices` and `xe-serve doctor`, both driver queries.

**Known speed on the B390: theirs, on another machine** (`docs/LAPTOP-IGPU-GUIDE.md`, section 3; `arc-ecosystem.md` has
the table): Qwen4-35B-A3B EXL3 3.17, 7.54–9.5 GiB of UMA with the experts streamed from 1 GiB of host memory: decode
20.22 tok/s serial and 34.69 with the 1207 MTP head at K2, the prompt pass 657.9 tok/s median on 775 tokens; Gemma-4 12B
EXL3 4.00 bpw resident at 6.31 GiB: 9.87 and 589.7. This machine on the model (`README.md`): the port 34–36 plain and
2,200–2,500 on the prompt pass, B-Line 28.8–32.6 and 2,000–2,600; on another pack (EXL3 against GPTQ), another prompt
and a host with 20 GiB held: a placement, not a round.

**Against the two engines installed:** not a candidate as it stands. By its own receipt it is behind the port on this
card at both ends, its first start compiles for minutes, and under this machine's compiler its own gate would refuse
every Qwen4 load. What it has that the port and B-Line lack is continuous batching to 32 slots, the Anthropic and
Responses APIs, and EXL3 read as downloaded; a run worth making only for the first, and only on a Muse Glimmer INT4 or
EXL3 pack, whose required kernels spill nothing here. The spill reading under IGC 2.44.5, with the kernel names above,
is what an issue to the project would carry.

Evidence: clone at `/tmp/opencode/xe-serve` (`c80a33c`); the builds, their logs and readings under
`/tmp/opencode/xeserve/` (`build_ptl.py`, `analyze.py`, `ptl/`, `b080/`, `spv/`). `/tmp` is a tmpfs here, so none of
this is durable.

### SGLang on XPU: sgl-project/sglang with sgl-project/sgl-kernel-xpu (inspected 2027-01-01)

The serving framework (Apache-2.0, 40,370 stars; read at `840f2538`, 15,732 files). `arc-ecosystem.md` already has Sybil
Solutions' recipe, SGLang XPU in Docker on another B390; this is the code behind that. The XPU backend is
`python/sglang/srt/hardware_backend/xpu/` (19 files: a graph runner, FLA kernels in Triton, quantization in torch ops),
and it holds no kernel for the matrix unit: `joint_matrix`, ESIMD `dpas` and the OpenCL C intrinsics have no hit in the
tree. Its kernels come from `sgl_kernel` built for XPU out of a third repository, `sgl-project/sgl-kernel-xpu` (MIT, 41
stars, made 2025-07-21, pushed 2026-12-31; read at `7d7e10f`, 900 files), which SGLang's `docker/xpu.Dockerfile` builds
from source: "XPU ships no prebuilt wheel". Not installed, and nothing of it run on the GPU.

**XMX: in the kernels repository, not in SGLang.** `sgl-kernel-xpu` is CUTLASS kernels (210 files name it) and SYCL;
the OpenCL C matrix intrinsics (`intel_sub_group_f16_f16_matrix_mad_k16` and the bf16 one) stand in its `xe20` Qwen4 MoE
rows (`src/sycl/models/qwen4/xe20/full_rows/`, 14 lines of one file), and `joint_matrix` is named once, in a comment on
why it is not used. Its build passes `+SPV_INTEL_2d_block_io` and
`+SPV_INTEL_subgroup_matrix_multiply_accumulate` to the translator. On a die it does not know, SGLang falls back to
Triton attention and torch XPU's operators, and oneDNN 3.15 on this machine has `xe3` classes (`xmx.md`).

**This card: not named.** `sgl-kernel-xpu` knows two targets, and reads the same key as zml's plugin:
`cmake/DeviceDetection.cmake` prints `ipVersion >> 22`, and `BuildFlags.cmake` accepts `bmg` or `cri` ("Unrecognized
detected target ... No AOT target set" otherwise, with the SYCL compiled to `spir64_gen`); `src/sycl/Device.h` maps
Battlemage to capability {2, 0} and Crescent Island to {3, 5}, everything else to {0, 0}. So `is_xe2_arch()` and
`is_xe3_arch()` are both false here (their Xe3 is the Xe3P die), and a kernel that asserts one refuses, as `fp8_linear`
does ("runs the BMG (Xe2) dense W8A16 GEMM"). SGLang's `docs/docs/hardware-platforms/xpu.mdx`: the XPU attention
backend is for "Xe2 (Arc B-series) or Xe3P, the two architectures `sglang-kernel-xpu` builds attention kernels for";
any other XPU "defaults to `triton`".

**What running it would take:** Docker, as Sybil did (`lmsysorg/sglang-xpu`), and a model in its format; nothing to port
for a first token, since the fallbacks are torch's. To have its native attention and MoE kernels on this die: a `ptl-h`
entry in the build's detection and a third row in `Device.h`, then the kernels compiled for this die, which their
comments treat as Xe3P. Not read: vLLM's own XPU device code.

Evidence: clones at `/tmp/opencode/sglang` (`840f2538`) and `/tmp/opencode/sgl-kernel-xpu` (`7d7e10f`). `/tmp` is a
tmpfs here, so neither is durable.

### Sybil Solutions' SGLang XPU recipe, with trellis-serve's exl3xpu (run 2027-01-01; removed 2027-01-02, history)

The recipe behind `arc-ecosystem.md`, "Sybil Solutions": `sybil-solutions/local-ai-registry` (MIT, 584 stars),
`data/sources/ornith-b390-exl3/` at `17b1862f`, the `build.commit` of its accepted launch. A Dockerfile on SGLang
0.5.20's XPU image by digest (`lmsysorg/sglang@sha256:e4e10d66…`: Ubuntu 24.04, Python 3.12.3, torch 2.13.0+xpu,
`sglang-kernel-xpu` 0.2.0, `triton-xpu` 3.7.2, oneAPI 2026.0's `icpx`, and Intel's user-space driver of its own,
compute runtime 26.18.38308.1 with IGC 2.34.4 and Level Zero loader 1.32.0; 10.2 GB) fetches
`sybil-solutions/trellis-serve` at `0fab6452` (branch `ornith-b390-exl3`: "Arc B390 (Xe3) hill-climb: K4 MoE kernels,
MB64 prefill, GPU sampler, draft vocab", 2026-11-16), installs oneDNN 2026.0.2 from pip and compiles three SYCL
libraries against the image's torch: `_C.so`, `_C_dnnl.so` (the int8 prompt GEMMs and oneDNN's fused attention) and
`_moe.so` (64-row prefill blocks). The weights are `ultimatechris/Ornith-1.5-35B-A3B-EXL3-4bpw` at `6507c778`
(`models.md`): Qwen4-35B-A3B's family and tokenizer (the golden prompts count one token more than the port's ids for
them), another fine-tune at 4 bits, 19.83 GB.

**XMX: ESIMD `dpas` in trellis-serve's kernels, oneDNN in the long prompt pass.** `xpu/csrc/exl3_ops.sycl` (67 hits),
`exl3_moe.sycl` (17), `exl3_esimd.h` (14), `fa_esimd.h` (8), as `xmx::dpas` and `DpasKernel`, in the shapes
`_DPAS8_NT` to `_DPAS64_NT`, `_DPAS_MB24` and `_MB48`; no `joint_matrix`, no OpenCL C intrinsic. By its
`docs/DESIGN.md`: a vector GEMV serves 1 to 4 rows (decode), the DPAS GEMM 5 to 128 rows (one 16×16 EXL3 tile is one
DPAS B operand), and a prompt pass above 128 rows reconstructs fp16 weights and calls oneDNN, in int8 since the
Hadamard domain has no outliers (on a B70 "1,748 -> 926 ms" at 4,096 tokens, top-1 agreement 97.2 % with fp16). All of
it `-fsycl-targets=spir64`: the driver's JIT finalizes each kernel for the die, here the image's IGC 2.34.4, not this
machine's 2.44.5. SGLang adds its XPU attention backend and Triton for the GDN kernels.

**The card: the recipe is for it.** "Test machine: Dell XPS 14 DA14260, Core Ultra X7 358H, Intel Arc B390 (Xe3), 64 GB
LPDDR5X-9600"; `EXL3_TARGET_THREADS` and `EXL3_TARGET_THREADS_MB16` at 256 were "tuned for Xe3 (defaults came from a
larger card)"; the Fused K4 GEMV bug they fixed was "cross-Xe-core ordering on Xe3 (split-K partials held in writer
L1)".

**Docker on this machine is Kiri** (`kiri-lite 0.3.4`; read 2027-01-01): `docker`'s commands on a daemon of its own
(`/run/kiri/docker.sock`; the system `docker.service` is inactive). Containers share the host's kernel and disk; their
processes are root's on the host, so this user can neither read their `/proc/<pid>/fdinfo` nor signal them; `--init`,
`--shm-size`, `--memory`, `--device` and `--stop-timeout` are taken; `docker build` runs on a BuildKit builder with a
store of its own, so the base image came over the network twice (25 and 12 minutes on this machine's Wi-Fi, 21 MiB/s).

**What running it takes here:**

- **The build:** `scripts/b390-sglang/build.sh`, the three files the Dockerfile copies, fetched from the registry at
  the pin and laid out at their paths, then `docker build`. 22:35–22:53: the libraries in 163 s (theirs 91 s) at the
  byte sizes of their build log (3,048,864, 3,336,488 and 3,447,032 B); the image `ornith-b390-recipe`, 10.34 GB.
- **The weights:** `scripts/b390-bline/fetch_pack.sh`, 19 files, 19.83 GB, 22:14–22:44, 19 of 19 by the Hub's hashes.
- **The launcher:** `~/local/bin/run-sglang` (`bin/run-sglang`): the recipe's environment and arguments in a container
  with `--init`, 4 GiB of shared memory and the render node, on port 8000; two changes for this machine. The KV pool is
  262,144 tokens by default (`MAX_TOKENS`; the recipe's 1,052,672 is `MAX_TOKENS=1048576`), and the server runs as this
  user through a link named `sglang-serve` (`scripts/b390-sglang/entry.sh`: Sybil's by-path links, then `setpriv`),
  so that `engine-running` lists it and `stop-engine` can read and signal it. The link stands in the environment's own
  `bin`: run through a link elsewhere, Python is the system interpreter without the packages. SGLang starts its
  workers through the same link, so the server is the one process of that name whose parent does not carry it, and
  `stop-engine` reads the GPU's counters under the whole tree. `DRAFT=0` is the control.
- **Memory: nothing holds a line.** The server's accounting on XPU is the device's total by torch's count less what
  torch allocated: "avail mem=58.05 GB" at the start and 42.45 GB after the recipe's pool, when this machine had 12 GiB
  available.
  The driver's allocations are outside it, as the recipe's README says of the container's cgroup. What bounds a start
  is `--max-total-tokens`, and the footprint is read from the kernel (`memory.md`, its section): 24.31 GiB resident
  with 262,144 tokens, 23.22 GiB without the draft, and 34.2 GiB with the recipe's 1,052,672 (34.8 after a round;
  MemAvailable 11.3 GiB), against 37.1–38.1 GiB on their machine by a wider count (GTT plus anonymous memory). The
  pool an engine leaves behind (8.3–17.3 GiB) this one takes itself at its next start: three passes of the drain
  freed nothing, and the start went through.
- **First start:** 6 min 25 s cold (22:57:05 to 23:03:30), the image's JIT compiling for this die (1.2 GB in the
  persistent SYCL cache under `~/.cache/sglang-xpu`); 53–72 s warm (theirs 43 s).
- **Stopping:** the rule holds here. One SIGTERM to `sglang-serve`: granian stops, `kill_process_tree` ends the
  scheduler, and the server was gone 3–8 s after the signal at 23:11:45, 23:14:39, 23:18:34, 23:25:25, 23:28:27 and
  23:30:50, the container removed, no kernel fault line. With a request in flight it would kill the scheduler
  mid-work, which faulted their GPU; `stop-engine` waits for the GPU to be still first.
- **Determinism: the draft is not lossless here.** Greedy, with and without the draft, the text of each golden prompt
  parts inside the first sentence: at character 41 of prose, 15 of code, 16 of cjk. Their own log has it ("nospec vs
  s1 and vs s3 diverge early", "verify numerics": two rows take the DPAS path, one row the vector GEMV).

**Known speed on the B390: theirs, on another machine** (`arc-ecosystem.md`): one stream 53.0 tok/s, four 103
aggregate, the prompt pass 1,850 / 1,660 / 980 / 628 tok/s at 4K / 32K / 128K / 256K; medians of interleaved runs,
noise ±5–10 %.

**Measured here (2027-01-01, 23:24–23:31, mains; this repository's golden prompts through
`scripts/measured-round/round.py`, the client's figures from a streamed reply; `benchmarks.md` has the tables and the
server's own lines):** tokens a second.

| | plain (`DRAFT=0`) | the recipe's draft, 262,144 tokens | the recipe as pinned (the draft, 1,052,672 tokens) | theirs |
|---|---|---|---|---|
| one stream, 128 tokens: prose / code / cjk | 35.1 / 35.6 / 35.7 | 47.2 / 55.4 / 36.5 | 44.2 / 52.8 / 34.3 | 53.0 (their prompts) |
| 2 streams, 256 tokens each, while both decode | 56.5 | 75.9 | 73.6 | none published |
| 4 streams, while all decode (aggregate over the whole window) | 86.5 (85.8) | 99.5 (90.2) | 101.8 (91.2) | 103 aggregate |
| the prompt pass at 2,392 / 8,754 / 32,768 tokens | 1,158 / 1,920 / 2,005 | 1,497 / 2,075 / 1,886 | 1,124 / 1,723 / 1,929 | 1,850 / 1,660 at 4K / 32K |

A step is 28.5 ms plain and about 32 ms with the draft; the draft's acceptance by the server's lines is 1.38 on one
stream, 1.74 on two, 1.63 on four. The stream adds nothing: the pieces arrive at a steady cadence from the host and
from inside the container alike, and a request without streaming takes the same 6.3 s for 256 tokens.

**Against the two engines installed:** on other weights (a 19.8 GB EXL3 pack against the port's 41 GB and B-Line's
42), so a placement. Level with the port plain (35 against 34–36); with the draft ahead of it on prose (47 against
39), far behind on code (55 against 168) and behind on cjk (37 against 68), and B-Line's DBlaze-V4 is at 40.7–68.9;
behind both at every prompt length (1,900 at 32K against 2,200–2,500 and 2,000–2,600). What neither has given this
machine is the third row: four streams at 86–100 tok/s on 24 GiB, the first engine to serve them here. A candidate to
keep for that, on the user's word; its cost is a 10 GB image, a container on Kiri and a driver of its own in it.

Evidence: `scripts/b390-sglang/logs/` (`build.log`, the starts' logs, `ornith-0101.variants.out`),
`scripts/measured-round/logs/ornith-0101-*/`, the image `ornith-b390-recipe` on Kiri, trellis-serve at `0fab6452`
under `/tmp/opencode/trellis-serve` (tmpfs).

### vllm-project/vllm-xpu-kernels (inspected 2027-01-01)

"A vLLM component that provides optimized custom kernels for Intel GPUs (XPU)": not an engine but the native half of
vLLM's XPU backend (Apache-2.0, 94 stars, made 2025-07-17, pushed 2026-12-30; read at `165614c`, 468 files, `csrc/` in
SYCL and oneDNN). vLLM "calls `import vllm_xpu_kernels._C` at startup, which registers all custom ops into the PyTorch
dispatcher". Not installed, and nothing of it run on the GPU.

**XMX: not in its own source; through oneDNN and CUTLASS.** No `joint_matrix`, ESIMD `dpas` or OpenCL C matrix intrinsic
in the tree; oneDNN in 26 files, the translator told to keep `SPV_INTEL_subgroup_matrix_multiply_accumulate` and
`SPV_INTEL_2d_block_io`, and the attention is "the XE2 cutlass kernel (also used as WA for XE3/XE3P)"
(`csrc/xpu/attn/attn_interface.cpp`). CUTLASS's headers arrive at build, so the instruction they carry was not read.

**This card: the die is known by name, the card is not.** `csrc/utils.h`: `is_xe3_arch()` is true for `intel_gpu_ptl_h`,
`intel_gpu_ptl_u` and `intel_gpu_wcl`, and `cmake/utils.cmake` maps `ptl-h` to an ahead-of-time target. But "XE3" in
its CMake is the other die: `XE3_AOT_DEVICES "cri,cri-a0"` behind `VLLM_XPU_ENABLE_XE3P`, and the defaults are
`AOT_DEVICES "pvc,bmg"`, so a wheel built by default holds no image for this die; "an empty device list yields no target
flags (JIT, generic spir64)".

**What running it would take:** a source build, `VLLM_XPU_AOT_DEVICES=pvc,bmg,ptl-h` or empty, with PyTorch 2.16.0+xpu
(2.16.0 is installed) and "Intel OMIX 0.5, including the oneAPI 2026.2 DPC++ compiler" (2026.3 is here); then vLLM
itself, whose XPU device code and memory rule were not read.

Evidence: clone at `/tmp/opencode/vllm-xpu-kernels` (`165614c`). `/tmp` is a tmpfs here, so it is not durable.

### simoneiacomino/xenolith (inspected 2026-12-24)

A pure-C inference engine for Intel iGPUs on Linux (MIT), first commit 2026-08-17, 59 commits,
43 stars. The GPU does the prefill through Level Zero (five SPIR-V modules embedded in the
binary and JIT-compiled for the actual GPU at startup); the CPU does the decode (AVX2 +
AVX-VNNI, one worker per physical core). The author says the kernels were generated with AI
tooling ("a mix of Fable and Sol"); the tree carries a numerical-validation workflow (Google
FP64 reference, llama.cpp Vulkan baselines).

**XMX, read in the code (2027-01-01).** At `2995b0b`: the matrix intrinsic in three kernel files
(`xenolith_f16.cl`, `xenolith_attention.cl`, `xenolith_shared_gate_up.cl`), the sub-group width declared in each of them
and in `xenolith.cl`, and the card in the engine's table by id (`xenolith.c`: `case 0xb080`, commented "Core Ultra X7
358H / Arc B390", the other Panther Lake ids `0xb081` to `0xb0b0` beside it).

**When inspected (2026-12-24) it was the only evaluated engine that officially supports the B390**; B-Line's own
B390 support (the section above) was evaluated here three days later. `0xb080` is in the tested
set in `xenolith.c` (`xe_gpu_classify`), and the Panther Lake baselines in
`tools/quality/fixtures/gemma4/manifest.json` were captured on a Core Ultra X7 358H / Arc B390.

**It runs exactly one model.** The shape is hard-coded (`XE_LAYERS 30`, `XE_EMBD 2816`,
`XE_EXPERTS 128`, `XE_EXPERTS_USED 8`, `XE_TENSOR_COUNT 658`, …) and `xe_bind_tensors()` demands
the exact name, GGML type (Q4_0 or F32) and shape of all 658 tensors, a 262,144-token vocabulary
with 514,906 merges, and the Gemma 4 chat template. The Qwen GGUFs this machine had until 2026-12-28 are
rejected; another architecture means rewriting the kernels and the loader.

**Verified here without a model** (commit `2995b0b`, 2026-12-04, the XMX prefill commit):

- Builds in 6 s with the local GCC 16.2.1 and `ocloc` 26.44 (`-O3 -march=native`); one
  `-Wformat-truncation` warning. The only missing dependency is `level-zero-headers`. For this
  test build the Arch package `level-zero-headers-1.34.0-1` was unpacked to
  `/tmp/opencode/ze-headers` and `CPATH` pointed at it; nothing was installed system-wide.
- `./xenolith check-device`: `Intel(R) Arc(TM) B390 GPU (8086:b080) — tested`.
- `make check-gpu` (no model): exit 0 in 38 s. 92 KV prefill checks at capacities 64–71, 95, 129,
  519–528 and 1025 against a CPU reference, the 88-case KV edge matrix, session capacities up to
  262,144, snapshots, KV store, 33 route-reset cases, attention and vision-ring checks.
- Dispatch chosen on this GPU: `projections=f16-all`, `global_attention=three-stage` (context
  ≥ 4096, 512 MiB scratch), `dense_slm_activation=block-2d`, `shared_gate_up_kernel=
  xe_f16_shared_gate_up_2d`, i.e. the XMX paths.
- `make check-vnni` (CPU decode arithmetic), `make check-workers`, `make check-host`: exit 0. The
  host log contains `zeModuleCreate F16 ALL failed: 0x70000004`; that is the deliberate fault
  injection of `tests/test_gpu_alloc.c` (mocked Level Zero in a forked child), not a GPU result.
- The smallest GPU test (two engine opens, kernel JIT included) takes 3.3–3.6 s.

**What running it would take:**

- Model: `unsloth/gemma-4-26B-A4B-it-qat-GGUF`, file
  `gemma-4-26B-A4B-it-qat-UD-Q4_K_XL.gguf`, 14.25 GB, SHA-256 `a7c5bc715f5ff8e9…` (the file used
  for the B390 measurements); optional `mmproj-F16.gguf` 1.19 GB for vision (not downloaded).
  The model and the drafter were on disk from 2026-12-24 until the GGUFs were removed on 2026-12-28;
  `models.md` keeps their record.
- Memory: there is no `MemAvailable` check. Weights are repacked from the mmap into Level Zero
  shared memory in parts of at most 512 MiB and the source pages are dropped, so the file cache
  is not counted twice: ~13.3 GiB. KV is FP16 for the 5 global layers only (sliding window 1024
  on the other 25): K+V 1.25 GiB at context 65,536, 2.5 GiB at 131,072, 5.0 GiB at the default
  262,144; plus four 100 MiB sliding-window slabs, 0.5 GiB scratch and the workspace. The disk
  KV cache defaults to 16 GiB under `~/.cache/xenolith/kv`.
- CPU plan: the X9 388H is not in the SKU catalog (`cpu_policy.c` lists the X7 358H), so the
  engine prints `generic fallback (CPU SKU not in catalog)` and uses 6 workers on CPUs 0–5
  (4P + 2E). The measured 358H recipe is 12 workers (4P + 8E): `--cpu-list 0,1,2,3,4,5,6,7,8,9,10,11`
  here.
- Interface: no OpenAI-compatible HTTP endpoint. A stateful JSON protocol over a Unix socket
  (`xenolith serve`) or stdin/stdout (`xenolith wire`), one generation at a time. Clients are
  `xenolith chat`, XenoPi (pi) and CodeXe (Codex fork); anything else needs an adapter.
- No speculative decoding (the Unsloth repo ships an `mtp-…gguf` that the engine does not use).
- Releases: `v0.1.0-rc.1` (2026-11-09) predates the XMX prefill, so XMX needs a source build.

**Known speed on the B390:** only CPU decode, measured by the maintainers on a remote Core Ultra
X7 358H with experimental builds: 28.2 → 34.3 tok/s (6 → 12 workers, prompt 512) and 21.8 → 25.2
tok/s (prompt 8192). No prefill figure for the B390 with XMX exists. The maintainer's i7-13700H
gets 204 / 171 tok/s at pp512 / pp2048, measured before XMX.

**xpu-serve ran the same model** (verified 2026-12-24: the files' GGUF headers, read over HTTP
range requests, then a served import; launcher `run-gemma4` above, measurements in
`benchmarks.md`): `general.architecture` is `gemma4` and
the layout is what `src/convert/gguf/gemma4.cpp` imports: all 23 `gemma4.*` keys are in its
known-key list, and the 658 tensors (266 Q4_0, 392 F32; fused `ffn_gate_up_exps`, router and
per-expert scales, no `attn_v` on the 5 full-attention layers) match its per-layer names. The
repository's `mtp-gemma-4-26B-A4B-it.gguf` is a `gemma4-assistant` (4 layers, 23 Q4_0 + 26 F32
tensors), the drafter for `--spec mtp --spec-k 2`, given with `--drafter <file>`. xpu-serve's
recipe names the non-QAT repository (`unsloth/gemma-4-26B-A4B-it-GGUF:UD-Q4_K_M`, 17.1 GB of
weights) and publishes only Arc Pro B60 numbers for the model (decode 62–73 tok/s, 84–102 with
the assistant). The import takes the file's size twice on disk (GGUF + pack). The header parser
(`scripts/gguf_header.py`) was removed with the engine.

Evidence: clone and build at `/tmp/opencode/xenolith`, headers at `/tmp/opencode/ze-headers`,
logs `/tmp/opencode/xenolith-{build,check-device,check-gpu,check-vnni,check-workers,check-host}.log`.
`/tmp` is a tmpfs here, so none of this is durable.

### urakozz/intel-arc-inference-server

Ported to the B390 on 2026-12-24 and running: see "intel-arc-inference-server (B390 port)" above. It is
not an installed upstream release; the engine is a local branch of the source, built on this machine. What
kept it from running as shipped, and the evidence gathered before the port, is in `port-b390-notes.md`.

### TensorFold (inspected 2026-12-23; kernels read 2027-01-01)

Read on 2026-12-23: released binaries target Metal, CUDA and HIP. The Intel path is an unofficial, source-only Level
Zero backend written for the Arc Pro B70 (Xe2, `0xe223`); the B390 is Xe3 (`0xb080`). Its admission check counts only
Sysman memory modules with `location == 1`, and the B390 reports its memory with `location == 0`, so it sees
`{free: 0, size: 0}` and refuses with `StreamDoesNotFit`. It also needs sharded safetensors checkpoints (MLX 4-bit or
GPTQ int4), not GGUF, Zig 0.17.0 exactly and oneDNN nGEN headers. A port is a larger effort than the engine above.

Read again on 2027-01-01 at `d741523e` (23,562 files; 2,928 stars, 637 forks; Apache-2.0; made 2026-06-19), in the code
this time. Both findings of December stand in `zig/src/xpu/ze.zig`: `memory()` keeps the Sysman modules with
`location == 1` only (where Sysman is absent, as under WSL2, it takes the core total), and `StreamDoesNotFit` follows
from it (`zig/src/native/xpu.zig`). The device gate itself would let the card through: `openPeers` tries the B70
(`0xe223`) first and otherwise opens the first Level Zero device by the PCI id it reads (`XPU_DEVICE_ID` overrides).
Not installed, and nothing of it run on the GPU.

**XMX: yes, throughout the XPU kernels.** 73 OpenCL C files under `zig/kernels/xpu/`, 20 of them with
`intel_sub_group_{bf16,f16}_*_matrix_mad_k16` or `i8_i8_matrix_mad_k32`, the width declared in 51; "Prompt attention
(FlashAttention-2 on bf16 DPAS)"; the prompt GEMMs are machine code that nGEN emits at build time. A second route to an
Intel GPU is its Vulkan engine, `engines/vulkan_tf` (GGUF, Inkling-2-Mini, a server): Zig emits SPIR-V with
`VK_KHR_cooperative_matrix`, and a gate keeps the matrices off only "an Intel integrated GPU that still runs SIMD8
(before Xe2)". It asks for four shapes of 16×16×16 (`gpu_init.zig`), and this card's driver offers none of them: all six
it offers have M = 8 (`xmx.md`). So here that engine would run its SIMD kernels, without the matrix unit, and its
Nemotron pipelines refuse a device without matrices.

**This card: not named** (the "b390" hits are hashes, lock files and Unicode tables), and the die is written for Xe2 in
three places: the build embeds `ocloc` output for `-Dxpu-device` (default `bmg`); it passes `xe2` to the nGEN generator
in all ten of its steps, though `w4_ngen.cpp` also takes `xe3` (`HW::Xe3`, `GenericXe3`, `Integrated`) for the one GEMM
family, and the W4A8 and W4A4 family is `HW::Xe2` only; and the kernel contract's card table lists the B70 (`bmg-g31`,
`0xe223`, 32 cores) and the B60 (`bmg-g21`, `0xe211`, 20 cores) alone.

**The kernels compile for this die.** Put to this machine's `ocloc` at 21:00 as `zig/build/xpu.zig` does
(`-cl-std=CL3.0 -cl-intel-256-GRF-per-thread`, `-device 0xb080`, that is `ptl-h-a0`): 13 of 15 kernel files build
whole, 122 kernels, 1,707 `dpas` in their machine code; the two that failed are composed by the build from several
parts (`fn_dpas.cl`, `attn_rows_g4.cl`), a matter of source, not of die. The Xe3 compiler reports spills in two kernels
of `qwen27/decode.cl`: `attn_prompt` "allocated 256 regs and spilled around 11", `attn_pref8` "around 78". Of the 21
files that use the width-sensitive block builtins, at most 7 have no width declared in the same file (several are
include parts whose parent carries it).

**What running it would take:**

- **XPU path, a port:** a build with `-Dxpu-device=ptl-h`; the generator's `xe3` argument in `zig/build/xpu.zig` and a
  `W4A8Prompt<HW::Xe3>` to write, against nGEN headers that know `GenericXe3`; a memory rule for a GPU without card
  memory (today `StreamDoesNotFit`; then a cap, for the core total is all of RAM); a PTL-H row in the contract with 12
  cores and the tiles to fit; the two spilling kernels; then its oracle, seam and close tests on the card. Days to
  weeks of kernel work.
- **Vulkan path, as shipped:** Zig 0.17.0 (`build.zig.zon`: the minimum; 0.17.1 is here) and a GGUF of a model it
  serves; on this card the SIMD kernels, so no gain over the GGUF engines in this file until its compiler emits the
  8-row fragment.
- **Models on XPU:** Qwen3.8-27B in MLX 4-bit or GPTQ int4 of group 128, Inkling 2, Gemma 4 E4B, Flash Next, LFM3,
  Nanbeige 4.3, Nemotron, Qwen3-ASR and Qwen4 TFQ; the 27B's GPTQ g128 checkpoint is not the port's export (groups of
  64).
- **Numbers on the B70, for scale** (`docs/xpu/README.md`, validation of 2026-10-13, GPTQ g128): the prompt pass 1,930
  to 1,975 tok/s from 8K to 1K tokens; one stream with its DFlash2 tree 133 tok/s on code and 90 on chat; 8 streams 270
  on code. There "Prefill is power-bound: at 230 W, the card runs at ~2,180 MHz during a prompt"; "The gate|up GEMM
  alone sustains 146 TFLOPS fp16".

**Against the two engines installed:** not a candidate as it stands. Of value for two things it shows about this die:
that a B70's OpenCL C matrix kernels compile for it with little loss (two kernels), and that a Vulkan engine written to
16×16×16 shapes gets no matrix unit here.

Evidence: clone at `/tmp/opencode/tensorfold` (`d741523e`); the compiles and disassembly under
`/tmp/opencode/ocloc-tessera/tf.0xb080/`. `/tmp` is a tmpfs here, so none of this is durable.

## Relationship between engines

The state of 2026-12-24, before the GGUFs and the three engines that read them were removed on 2026-12-28. Of the
engines below only the port is installed; B-Line, which came on 2026-12-27, is not in this list, and the current
recommendations are the README's ("Quick recommendations"). The imperative sentences below are kept as they were
written then.

**The state of 2027-01-02.** The port and B-Line are still the two kept, and five more engines were built or installed
and run on this card in the two nights: Sybil's SGLang XPU recipe, Strata, lunatic-local, OpenVINO GenAI on its own and
cascadia, each in its section above. In one table, `benchmarks.md`, "The engines evaluated beside the two kept, in one
table": none replaces either kept engine on its own model; Sybil's recipe (four streams at 86–102 tok/s on 24 GiB) and
lunatic-local (four slots at 72 tok/s on 27 GiB) are the two worth keeping for several streams; Strata, OpenVINO GenAI
and cascadia are behind both at every end. Strata's drafter faulted the GPU once on its default path: with it,
`STRATA_INK_INTELARC=1`. All five went on 2027-01-02 with their packs, installs and images (`models.md`, "The cleanup of
2027-01-02"): the two candidates are a fetch and a build away.

- **Qwen4-35B-A3B:** both xpu-serve and XeMaya run it on the B390. xpu-serve is faster on every
  measured axis with the same text and settings (prefill ~750–790 vs ~325–350 tok/s; drafted
  decode ~43–44 vs ~34–36 tok/s). Use XeMaya for it only when exercising its expert tiers or
  its server features.
- **Where XeMaya is the only option here:** Project Maya's other families (GLM-5.3-Flash,
  DeepSeek-V4.1-Flash, Qwen3.8-Flash-Next) and models larger than RAM through its VRAM/RAM/SSD
  expert tiers. None of those has been run on this machine yet.
- xpu-serve was consistently much faster for Qwen3.8-27B MTP decoding in local tests.
- inferzero plain decode was similar to xpu-serve plain decode, but inferzero MTP was roughly
  2–3× slower than xpu-serve MTP (~9–11 vs ~26–36 tok/s in the 8k short benchmark).
- Then: use xpu-serve for interactive Qwen3.8 performance, and inferzero when testing its automatic
  context planning, spill behavior, or other inferzero-specific features.
- Do not run two engines at once on this shared-memory iGPU.
- **Gemma 4 26B-A4B:** ran on xpu-serve alone (`~/local/bin/run-gemma4`, removed with it; numbers in
  `benchmarks.md`); gone with the GGUF.
  Xenolith also lists the B390 as tested and its GPU tests pass here, but it is not installed: it
  has no OpenAI-compatible endpoint and no drafter, and the CPU decode its maintainers measured
  on a sibling machine (25–34 tok/s) is in the band xpu-serve's GPU reached here without the
  assistant (32–37 tok/s) and below what it reached with it (42–59 tok/s). Xenolith has not been
  run on this machine, so that is a comparison across machines, not a measurement of it here.
- **Qwen3.8-27B on intel-arc-inference-server (the port):** the same model from a different export (W4A16
  GPTQ, 20 GB). On the same natural text: plain decoding is about equal (the port 5–10% ahead in the
  benchmarks); the prompt pass is xpu-serve's at 512 and 665 tokens (408–419 tok/s against the port's 230,
  and 229 against 172–177) and the port's at 2,048 and 4,096 (1.1–1.8× in bf16, 2.8–2.9× with the int8
  pass, which also reads the 665 tokens faster: 584 tok/s); on drafting the port with the DFlash 2 drafter is the faster (13.0
  against 9.0 tok/s on a 43-token prompt, 16.5 against 12.1 on 665 tokens, both on battery), and about
  equal with the model's own MTP head. xpu-serve's 27–33 tok/s in its own benchmark comes from a text on
  which it accepts 6–8 drafts a round. The advice then: for a short prompt or the smallest memory
  footprint, xpu-serve; for long prompts and turn after turn, the port with `PREFILL=l0-int8` and the DFlash 2
  drafter. Since 2026-12-27 B-Line takes xpu-serve's side of that on this model (first to the token and
  faster on a long prompt than the port's bf16 pass), and the port keeps its own. The port also
  brings a second, independent implementation to check the first one's output against,
  an Anthropic-compatible API, and the DFlash 2 / DSpine drafters.
