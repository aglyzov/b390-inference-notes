# Intel Arc B390 local inference notes

Working notes from installing, tuning, and benchmarking local LLM inference on this machine.
Last updated: 2027-01-02.

## Machine and stack

- **OS:** CachyOS Linux (rolling, Arch-like)
- **Kernel:** `7.4.0-6-cachyos` x86_64 (`uname -r`, booted 2026-12-28 20:25; `7.4.0-2-cachyos` from 2026-12-23
  22:17 until that reboot; the earlier notes say `7.4.0-1`)
- **CPU:** Intel Core Ultra X9 388H, 16 threads
- **GPU:** Intel Arc B390 integrated GPU (PCI `8086:B080`, driver `xe`)
- **Memory:** 62.24 GiB shared UMA RAM. Swap was off when this was checked on 2026-12-24 and again on 2026-12-28
  (`SwapTotal` 0, no `/dev/zram0`); the 2026-12-23 notes describe 62 GiB of zram swap (`/dev/zram0`),
  `vm.swappiness=150`
- **oneAPI:** wrapper loads `/opt/intel/oneapi/setvars.sh`
- **Engines, the two kept on this machine:**
  - intel-arc-inference-server 2.2.0 (1.13.0 as it came; 1.15.0 from 2026-12-27 to 2026-12-30; 2.0.0 and 2.1.0 to
    2027-01-01), ported to the B390 ("the port"): source and build in `~/local/src/intel-arc-inference-server/`
    (branch `b390-port-2.0`; `b390-port` keeps 1.15.0), launchers `~/local/bin/run-b70-qwen38`,
    `~/local/bin/run-b70-qwen4`, `~/local/bin/run-b70-muse` and `~/local/bin/run-b70-inkling`
  - B-Line v1.5.13.2 as the package `b-line-ptl-h-git` since 2026-12-29 (`/usr/bin/xenithium-server`, built from
     upstream `main`: `engines.md`, "As pacman packages"; the clone `~/local/src/b-line/` removed 2026-12-30);
     the service `xenithium-server@.service` in the package since 2026-12-30, a template with six profiles,
     serving since 12:20:48 as `xenithium-server@qwen38-27b-dspine` (`engines.md`, "The service in the package");
    launchers `~/local/bin/run-bline` for Qwen4-35B-A3B, `~/local/bin/run-bline-qwen38` for Qwen3.8-27B,
    `~/local/bin/run-bline-muse` for Muse Glimmer 1.5 and `~/local/bin/run-bline-inkling` for Inkling-2-Mini
  - the port on Qwen4-35B-A3B: launcher `~/local/bin/run-b70-qwen4` (2026-12-27; the fastest path for this model)
  - since 2026-12-29 every launcher turns its model's vision tower on (`--vision on` on the port, `--vision 1` on
    B-Line): a chat request may carry images, and OpenCode's eight entries under `b70` and `bline` take image input
    (`engines.md`, "Images" under each engine)
  - **Removed on 2026-12-28 at the user's request: xpu-serve, inferzero and XeMaya**, with their sources, installs,
    caches (`~/.cache/xpu-serve`, `~/.inferzero`, `~/.local/share/xemaya`), their 15 entries in `~/local/bin`
    (`xpu-serve`, `run-qwen38`, `run-qwen38-q4`, `run-xpu-serve`, `run-gemma4`, `stop-xpu-serve`, `serverz`, `runz`,
    `run-inferzero`, `inferzero-launcher`, `gguf_dump`, `gpu_bench`, `membw_probe`, `xemaya`, `run-xemaya`) and the
    models only they read (every GGUF: Qwen3.8-27B, Qwen4-35B-A3B, Gemma 4): 229 GiB. What the records say of them
    below and in the other files is history. Their scripts and prompts went the same day (`scripts/q6/`,
    `scripts/inferzero/`, `gemma4_*.sh`, `gguf_header.py`, `prompts/`), so those sections' "Reproduce" blocks no
    longer run. So did the port's second worktree (`intel-arc-inference-server-recut`, a clean copy at the same
    commit with two build directories) and the empty `~/local/opt`.
- The GPU shares RAM with the desktop and every process. Run **one large engine at a time**.
- **The five engines evaluated beside the two kept were built or installed on 2027-01-01 and 2027-01-02 for measured
  rounds and removed on 2027-01-02 with their packs, installs and images, so the bullets down to cascadia are history
  (`models.md`, "The cleanup of 2027-01-02"). SGLang on XPU by Sybil Solutions' recipe** with trellis-serve's exl3xpu,
  a container on Kiri (this machine's `docker`): the image `ornith-b390-recipe` (10.3 GB), the launcher
  `~/local/bin/run-sglang`, the weights of Ornith-1.5-35B-A3B in EXL3 (`models.md`). It served four streams at
  86–100 tok/s on this card, the first engine to do so here (`engines.md`, "Sybil Solutions' SGLang XPU recipe").
  - **Strata** (its Terminal 0.2.49, `~/.local/bin/strata`, installed 2027-01-01 23:40; the launcher
    `~/local/bin/run-strata`), on Inkling-2-Mini SQ-20: 12 tok/s plain by its default path and 17 by its fast Intel
    Arc set (`STRATA_INK_INTELARC=1`), 39 / 32 / 15 on prose / code / cjk with DFlash 2 on that set, the prompt pass
    at 66–107 tok/s; Qwen4-35B-A3B does not load here, and the drafter on the default path faulted the GPU once
    (`engines.md`, the Strata section).
- **lunatic-local 0.9.0** (its release binary under `~/.local/share/lunatic-local/0.9.0`; the launcher
  `~/local/bin/run-lunatic`), on Qwen4-35B-A3B Unsloth UD-IQ4_XS: 31–33 tok/s plain, 32 / 59 / 31 with DFlash-2 on
  prose / code / cjk, the prompt pass at about 1,000–1,090 tok/s, and with four slots 72 tok/s while four streams decode
  together, on 27 GiB (`engines.md`, its section).
- **OpenVINO GenAI 2027.0** (a nightly of 2026-12-31 in a private Python environment,
  `~/.local/share/openvino-notes/venv`; the launcher `~/local/bin/run-openvino`, a server of this repository's own), on
  Intel's Qwen4-35B-A3B int4 IR: 27.6–29.4 tok/s plain, 33.9–42.9 with the IR's MTP draft model, the prompt pass
  741–1,058 tok/s; two requests at once fail inside it on this model (`engines.md`, its section).
- **cascadia 0.2.7** (its Linux bundle under `~/.local/share/cascadia/0.2.7`; the launcher
  `~/local/bin/run-cascadia`), on Intel's Qwen3.8-27B int4 IR through OpenVINO 2026.4.1: 6.7–7.0 tok/s plain, the prompt
  pass 467–749 tok/s; its listener on every interface and its mDNS registration stay on (`engines.md`, its section).

## Quick recommendations

- **Qwen3.8-27B, the port against B-Line on the same prompts (2026-12-27/28, mains):** each leads on its own side.
  - `~/local/bin/run-b70-qwen38` (the port) decodes faster where a drafter pays: 16.3 / 37.1 / 9.8 tok/s with its
    DFlash 2 and 13.5 / 40.5 / 12.6 with DSpine on prose / code / cjk, against B-Line's 16.4 / 30.2 / 9.2 and
    15.8 / 37.8 / 11.8. It holds 40-41 GiB under `MAX_VRAM_GB=36`.
  - `~/local/bin/run-bline-qwen38` (B-Line, on the stock 18 GiB pack) is 5 % ahead plain (7.5-7.6 tok/s), first
    to the token (0.18 against 0.24 s), 26-33 % faster reading a long prompt than the port's bf16 pass (793-877
    against 596-695 tok/s; the port's `PREFILL=l0-int8` is faster still, and lossy), and holds 28-32 GiB.
    B-Line's correctness suite: 33 of 34 questions for B-Line, 34 of 34 for the port; drafting changes no token.
  - xpu-serve was not in that period: the ordering against it rests on 2026-12-24 (`benchmarks.md`).
- **No Q6 or Q8 path is left on this machine (2026-12-28).** Neither champion reads a GGUF, and the port has nothing
  between int4 and int8 (int8 only for Qwen4, a 61 GB export not tried here). Q6_K and Q8_0 GGUFs ran on the removed
  engines; Q6_K measured 14-56 % under the champions there (`benchmarks.md`, "Q6_K against the Q4_0").
- **Before loading a large model:** run `~/local/bin/gpu-mem-status`.
  - Watch `MemAvailable`, `GPUReclaim` and swap. (Its last figure, a "budget", is an estimate of the kind the removed
    inferzero planned by; the port and B-Line do not plan by it.)
- **Fastest Qwen4-35B-A3B path tested: `~/local/bin/run-b70-qwen4`** (the port, 2026-12-27, on battery)
  - The project's W4A16 GPTQ export (41 GB), native context 262,144: decode 34–36 plain and 39 / 168 / 68 tok/s
    with its MTP head on prose / code / cjk; the prompt pass 2,200–2,500 tok/s (`PREFILL=l0-int8` for more, at more
    memory). B-Line's DBlaze-V4 drafter is ahead of it on prose alone (40–42 against 39 tok/s).
  - Every figure was measured under `MAX_VRAM_GB=36`: it held 36–37 GiB and left the host 18 GiB. That cap and
    `PREFIX=4` are the launcher's defaults since 2026-12-29 (before: no cap, the cache on auto), and the engine
    keeps nothing back beyond a cap: a start of this export with `CTX=auto` and no cap was killed by the kernel
    (2026-12-25; `memory.md`, "Without a cap the rule can take the machine's whole memory").
  - Port 8080 is taken for good on this machine (seen 2026-12-27 and after the reboot of 2026-12-28), so the launcher's
    default is `PORT=8093` since 2026-12-28.
    Stop it with one SIGTERM when idle.
- **Second: `~/local/bin/run-bline`** (B-Line; the figures are v1.5.12's: the installed build, v1.5.13.2 since
  2026-12-29, changes Qwen4's prefill path by default and is not yet run here)
  - Its own int4 pack (42 GB), context 40,960, one slot: decode 28.8–32.6 plain, 40.7–54.0 with MTP depth 2 and
    **68.9 tok/s on the quick suite's benchmark mix with its DBlaze-V4 drafter, the launcher's default since that
    evening**; the prompt pass 2,000–2,600 tok/s. It holds 31–33 GiB and leaves the host 22 GiB.
  - Start it in a unit of its own, the pool drained first; stop it with one SIGTERM when idle (`engines.md`).
- **Qwen4-35B-A3B on a GGUF: no longer available.** The engines that read GGUFs were removed on 2026-12-28; on the
  UD-IQ4_XS they read a long prompt at 704–786 tok/s and decoded at 27–32 plain (xpu-serve), far behind the two
  above (`benchmarks.md`).
- **Inkling-2-Mini, the port against B-Line (2026-12-28, battery): the port, at everything but the first token of a
  short prompt.**
  - Plain 23.1 / 24.9 / 24.9 against 18.7 / 18.2 / 18.3 tok/s; with a drafter the port's DFlash 2 45.8 / 47.8 / 23.6
    against B-Line's best 38.8 / 29.9 / 12.9 (`~/local/bin/run-b70-inkling`; `~/local/bin/run-bline-inkling`).
  - Long prompts 1,241 against 562 tok/s on 34,000 ids. The first token of a short prompt is B-Line's (0.22 against
    0.33 s).
  - The port's drafting changes no id (five runs alike on every prompt); B-Line's drafted runs part from its plain
    ones, as its own readmes say they do on this model.
- **For Muse-Glimmer-1.5-30B: `~/local/bin/run-bline-muse`** (B-Line: the W4-g32 pack with Meta's QAT overlay and its
  DBlaze-P8 drafter). The port against B-Line on the same prompt ids (2026-12-28, mains): B-Line with its
  drafter.
  - Level plain (7.6 tok/s both). With a drafter B-Line's DBlaze-P8 is 34-59 % ahead of the port's: 15.8 / 46.2 /
    13.0 against 11.8 / 31.2 / 8.2 tok/s on prose / code / cjk (`~/local/bin/run-b70-muse` is the port's).
  - Long prompts too: 831 against 458 tok/s on 30,000 ids (the port's `PREFILL=l0-int8` reads 1,110-1,349, lossy).
  - On this model B-Line's drafted run departs from its own plain run (at id 6 / 23 / 4 of 128); the port's four runs
    are identical. B-Line's correctness suite: 34 of 34 questions and 5 of 6 tool tasks for B-Line, 33 of 34 and 4
    of 6 for the port. It holds 17-19 GiB; the port 21-23 GiB, and 37 after a long prompt.
  - On its own quick suite and the raw golden texts (2026-12-27, mains): 43 tok/s on the benchmark mix with the
    drafter, 7.3-7.6 plain; the drafter's gain depends on the text (2.1x prose, 4.2x code, 1.3x cjk).
  - On `2bd7693f` the skip-tail is on by default (2026-12-30, mains): the same 64 greedy tokens after an 11,768-token
    prompt with it skipped and run, and the first token 7-9 % sooner at 2,000 tokens, 2-3 % at 8,000, 0.6-4.6 % at
    32,000 (`benchmarks.md`, "Muse on B-Line's `2bd7693f`: the skip-tail").
- **The port on Qwen3.8-27B: `~/local/bin/run-b70-qwen38`** (intel-arc-inference-server, the B390 port)
  - Reads the project's own GPTQ export (20 GB) since 2026-12-30, 2.0.0's loader refusing compressed-tensors packs;
    the uncensored pack it read from 2026-12-29 is `MODEL=` on a 1.15.0 build (`engines.md`, the port's launcher
    and "On 2.0.0"); drafts with its DFlash 2 drafter (up to 7).
  - History, against xpu-serve on the same natural text (2026-12-24, both on battery within five minutes; that
    engine is removed): drafted decoding was faster on the port (13.0 against 9.0 tok/s on a 43-token prompt, 16.5
    against 12.1 on 665); reading a 512-token prompt was xpu-serve's (408–419 against 230 tok/s) and the port's from
    2,048 on: 1.1–1.8× in bf16 and 2.8–2.9× with `PREFILL=l0-int8` (1,079 against 374 tok/s at 2,048).
    `PREFILL=l0-int8` takes about 24 GB more memory: pair it with `MAX_VRAM_GB`.
  - It takes whatever RAM the host has available and keeps nothing back: with its defaults until 2026-12-28
    (64k context, no cap) the host was left about 8 GiB; since then the launcher defaults to `CTX=150016` and
    `PREFIX=4`, with `MAX_VRAM_GB=48` to 2026-12-30 (about 9 GiB left) and 40 since, on 2.0.0 (9.3 GiB;
    `memory.md`). No kernel limit on GPU memory
    is in force on this machine.
  - It needs no drain of the GPU's pool before starting (the engine counts it). Stop it with one Ctrl-C or SIGTERM.
- **Gemma 4 26B-A4B ran on xpu-serve only: gone with it** (2026-12-28). Its measurements are in `benchmarks.md`.
- **Engines evaluated beside the two kept (2027-01-01 and 2027-01-02):** five, each in `engines.md` and in one table
  in `benchmarks.md`, "The engines evaluated beside the two kept, in one table". Worth a second look only for what
  neither kept engine has, several streams decoding at once: Sybil's SGLang XPU recipe (four streams at 86–102 tok/s on
  Ornith-1.5-35B-A3B; `~/local/bin/run-sglang`, a container on Kiri) and lunatic-local (four slots at 72 tok/s on a 20
  GB Qwen4 GGUF; `~/local/bin/run-lunatic`). Strata, OpenVINO GenAI and cascadia are behind both kept engines at every
  end. None replaces the port or B-Line on the four models. Do not run Strata with its drafter unless
  `STRATA_INK_INTELARC=1` is set: on its default path the drafter faulted this GPU once. All five were removed on
  2027-01-02 at the user's request, packs, installs and images included (`models.md`, "The cleanup of 2027-01-02"): the
  two candidates are a fetch and a build away, by the scripts their sections name.

## Documentation index

Since 2026-12-28 the port and B-Line are the engines kept here (five more were built or installed for measured rounds
on 2027-01-01 and 2027-01-02, and removed with their packs on 2027-01-02: `models.md`, "The cleanup of
2027-01-02"); what these files say of xpu-serve, inferzero, XeMaya and the GGUFs is history. One lesson from xpu-serve
is worth keeping: ending an engine while its GPU work is in flight faulted this GPU (kernel page fault, engine reset),
so stop each engine by its own rule in `engines.md`.

- [models.md](models.md) — the models on disk (Qwen3.8-27B as the GPTQ export, Qwen4-35B-A3B, Muse Glimmer 1.5, Inkling 2 Mini, B-Line's packs, the models the engine's tests name, the Ornith-1.5-35B-A3B EXL3 weights of 2027-01-01, the two Qwen4 GGUFs, Strata's Inkling pack and Intel's two int4 IRs of the night after), hashes and drafters; the GGUF sections and the xpu-serve pack cache are history, and the cleanup of 2027-01-02: the six packs of the engines evaluated, with their caches and installs, removed
- [engines.md](engines.md) — the ported intel-arc-inference-server and B-Line: behavior, launchers, options, source findings; the xpu-serve, inferzero and XeMaya sections are history; engines evaluated and not installed (cascadia, arcint, lunatic-local, zml, Tessera, Strata, xe-serve, SGLang with sgl-kernel-xpu, vllm-xpu-kernels, Xenolith, TensorFold), each with its use of the matrix unit read in the code, and SGLang XPU by Sybil Solutions' recipe with trellis-serve's exl3xpu, built, installed in a container and run on 2027-01-01; Strata installed by its Terminal and run on 2027-01-02 (Qwen4-35B-A3B's engine for this card stops at the load; Inkling-2-Mini measured on both its paths); lunatic-local 0.9.0 from its release, OpenVINO GenAI 2027.0 on its own and cascadia 0.2.7 from its bundle, run on 2027-01-02 (Qwen4-35B-A3B UD-IQ4_XS; Intel's Qwen4-35B-A3B and Qwen3.8-27B int4 IRs); the five removed on 2027-01-02, their sections history and their launchers and scripts kept as the record
- [port-b390-notes.md](port-b390-notes.md) — the intel-arc-inference-server port: where it is, its three commits (and the eight they replace, kept as a branch until 2026-12-28) and what each decides, what is verified, what is still open, its figures on the newer models
- [benchmarks.md](benchmarks.md) — measured results of the port and B-Line on four models, then the xpu-serve, inferzero and XeMaya results (history), the Gemma 4 vs Qwen4 same-text comparison, upstream B390 reference numbers; SGLang XPU by Sybil's recipe on Ornith-1.5-35B-A3B (2027-01-01); Strata on Inkling-2-Mini SQ-20 (2027-01-02); lunatic-local on Qwen4-35B-A3B UD-IQ4_XS (2027-01-02); OpenVINO GenAI 2027.0 on Intel's Qwen4-35B-A3B int4 (2027-01-02); cascadia on Intel's Qwen3.8-27B int4 (2027-01-02), the five engines since removed (2027-01-02); `scripts/b390-bline/prompts/` and `scripts/` hold the benchmark inputs
- [memory.md](memory.md) — UMA accounting, `GPUActive`/`GPUReclaim`, what the reclaimable pool does to a new load (measured), the port's memory rule, B-Line's memory rule, SGLang's in Sybil's recipe, Strata's, lunatic-local's, OpenVINO GenAI's, cascadia's, the three times the machine ran out of memory, the drain tool, the status tool; the inferzero budget formula is history
- [image-generation.md](image-generation.md) — image generation as of 2027-01-01, research only: the hyped local image models, the tools (sd.cpp, OpenVINO GenAI, SD.Next, AI Playground, Forge Neo, ComfyUI with Omni, xpu-fast-ops, ComfyUI-GGUF-XPU) and their Intel Arc paths, native engines with no Python (ncnn, OpenCL with Intel kernels, OpenVINO from C++, Rust, Zig, LocalMaxxer; not AmaFloat) and what the B390's Vulkan driver offers them, the optimizations that matter on Arc, other people's measurements on the B390 iGPU, what the issue trackers, the AUR and the boards say, what is installed here, the next steps; nothing installed or run
- [arc-ecosystem.md](arc-ecosystem.md) — the Intel Arc inference ecosystem as read on 2027-01-01 through supernovae/intel-arc-inference-lab: its agent skill (checked and installed into OpenCode; what holds on this card), the ceiling of plain decode from the bytes a token (the two engines at 104–116 GB/s), other people's measurements of the B390 (Sybil's SGLang XPU hill-climb, xe-serve's iGPU guide), the Xe3 compiler lessons they met, the official stack, the B70 directory and which of its 35 repositories name this card
- [xmx.md](xmx.md) — the matrix unit (XMX) on this card, read on 2027-01-01: how to see it in each stack's code, the six Vulkan matrix shapes the driver offers (all of eight rows), `ocloc` and oneDNN on this die, the number that names a die's family, what the unit buys on a machine whose plain decode is at the memory bus, and the thirteen engines in one table

## Relevant scripts and files

| Path | Purpose |
|---|---|
| `~/local/bin/run-b70-qwen38` | intel-arc-inference-server (`b70-serve`) on Qwen3.8-27B, the project's GPTQ export since 2026-12-30 (2.0.0 refuses the uncensored compressed-tensors pack it read from 2026-12-29: `MODEL=` names it on a 1.15.0 build), with the DFlash 2 drafter; `CTX=150016` and `PREFIX=4` by default since 2026-12-28, the cap `MAX_VRAM_GB=48` to 2026-12-30 and 40 since (`MAX_VRAM_GB=` removes the cap: not advised; until that day `CTX=65536` with no cap; the engine's `--max-vram-gb`), `PREFILL=l0-int8` for the int8 prompt pass, port 8093 (8080 until 2026-12-28), no drain of the GPU's pool needed; another drafter by `--spec dflash --draft-model <folder>`; see `engines.md` |
| `~/local/bin/run-b70-inkling` | intel-arc-inference-server (`b70-serve`) on Thinking Machines' Inkling-2-Mini release (the experts in their NVFP4 and MXFP8 codes) with upstream's DFlash 2 drafter by default (`SPEC=mtp` the release's own head, by `b70-decode` only: the server refuses it; `SPEC=off` plain; `DRAFT=` another); the trained `CTX=1048576` with the int8 KV cache (`KV=`) and a cap of 40 GiB by default (`MAX_VRAM_GB=` uncapped: not advised, `memory.md`); `PREFIX=4` by default since 2026-12-29; `PORT`; no drain of the GPU's pool needed; port 8093 (8080 until 2026-12-28) |
| `~/local/bin/run-bline-inkling` | B-Line's server on its own Inkling-2-Mini pack (`B70-B60-NVFP4-MXFP8-Q8`: the release's expert codes in a Q8_0 trunk), int8 KV, the trained `CONTEXT=1048576` by default (35.5 GiB held; `CONTEXT=131072`: 20.8 GiB); by default B-Line's `DBlaze-FT-V4` drafter, `DRAFTER=` the pack's own head at `MTP_DEPTH` (its default depth 5), `MTP_DEPTH=0` plain (B-Line's `--drafter` is on by default); drain the GPU's pool first; port 8092; since 2026-12-29 it advertises `SERVED` (default: the model folder's name; `xenithium` stays an alias) |
| `~/local/bin/run-b70-muse` | intel-arc-inference-server (`b70-serve`) on Meta's Muse-Glimmer-1.5-30B-INT4 with its own DFlash 2 drafter by default (`SPEC=off` plain; `DRAFT=<folder>` another); the trained `CTX=1048576` by default; `MAX_VRAM_GB=36` and `PREFIX=4` by default since 2026-12-29 (until then no cap and the cache on auto: 45.7 GiB held, the host left 9 GiB), `PORT`; no drain of the GPU's pool needed; port 8093 (8080 until 2026-12-28) |
| `~/local/bin/run-b70-qwen4` | intel-arc-inference-server (`b70-serve`) on the Qwen4-35B-A3B GPTQ export with its MTP head or DFlash 2 drafter (`SPEC`; `DRAFTER=<folder>` names another drafter); native `CTX=262144`, `--parallel 1`, `MAX_VRAM_GB=36` and `PREFIX=4` by default since 2026-12-29, the cap the measured runs used (until then no cap, which is not advised: `memory.md`); port 8093 by default since 2026-12-28 (8080 before, which another program took on 2026-12-27) |
| `~/local/bin/run-bline` | B-Line on Qwen4-35B-A3B: context and KV pool 1,048,576 by default since 2026-12-29 (the trained length; 40,960 until then, still the comparison's by `CONTEXT=40960`), `--kv int8-v4`, the DBlaze-V4 drafter by default (`DRAFTER=` the pack's MTP head at `MTP_DEPTH`, default 2; `MTP_DEPTH=0` none); port 8092; since 2026-12-29 it advertises `SERVED` (default: the model folder's name; `xenithium` stays an alias) |
| `~/local/bin/run-bline-muse` | B-Line on Muse Glimmer 1.5: W4-g32 with the QAT g256 overlay, int8 KV, context and KV pool 1,048,576 by default since 2026-12-29 (the trained length; 40,960 until then, still the comparison's by `CONTEXT=40960`), the DBlaze-P8 drafter (`DRAFTER=0` off); port 8092; since 2026-12-29 it advertises `SERVED` (default: the model folder's name; `xenithium` stays an alias) |
| `~/local/bin/run-bline-qwen38` | B-Line on Qwen3.8-27B: a W4A16 AutoRound pack it serves (18 GiB), the uncensored one since 2026-12-29 (noon-at-cgn's int4 of orcarouter's refusal-removed build, `models.md`; `MODEL=` the stock dbirks pack), context and KV pool 262,144 by default since 2026-12-29 (the trained length; 40,960 until then, still the comparison's by `CONTEXT=40960`), `--kv int8`, Tencent's DSpine b16 drafter by default (`DRAFTER=` the pack's MTP layer at `MTP_DEPTH`, `MTP_DEPTH=0` none, `DRAFTER=<folder>` z-lab's DFlash 2 or another block drafter); port 8092; since 2026-12-29 it advertises `SERVED` (default: the model folder's name; `xenithium` stays an alias) |
| `~/local/bin/run-strata` | Strata's server (`strata serve` of its Terminal) on the run config its installer wrote for Inkling-2-Mini SQ-20 (`PROFILE` names another): the engine package its signed feed gives this card, the server as this user under the name `strata-serve`, `STRATA_UMA_HEADROOM_GIB` 10 and `STRATA_PREFILL_MMQ` 0 by default, port 8095 (`PORT`); the fast Intel Arc set by `STRATA_INK_INTELARC=1`; one SIGTERM when idle stops it (`stop-engine`); `engines.md`, the Strata section |
| `~/local/bin/run-sglang` | SGLang on XPU by Sybil Solutions' recipe, a container on Kiri (the image `ornith-b390-recipe`, built by `scripts/b390-sglang/build.sh`), on Ornith-1.5-35B-A3B EXL3 4 bpw (`MODEL`): the recipe's one NEXTN draft with the pruned head (`DRAFT=0`: none, the control), a KV pool of 262,144 tokens (`MAX_TOKENS`; the recipe's own 1,052,672), up to 4 requests at once (`RUNNING`), port 8000 (`PORT`), the server as this user under the name `sglang-serve`; one SIGTERM when idle stops it (`stop-engine`); `engines.md`, its section |
| `~/local/bin/run-lunatic` | lunatic-local 0.9.0 (its release binary under `~/.local/share/lunatic-local/0.9.0`) on Qwen4-35B-A3B Unsloth UD-IQ4_XS (`MODEL`: the first shard; the PLE table is the second beside it), the context 131,072 (`CTX`), DFlash-2 drafting from the file beside the model (`DRAFT=0`: none), one slot (`SLOTS`), port 8096 (`PORT`); no cap of its own, so run it in a unit of its own; one SIGTERM when idle stops it (`stop-engine`); `engines.md`, its section |
| `~/local/bin/refusal-test` | The refusal test of every launcher, the safe way: a copy of `sleep` named like an engine is started, no launcher runs unless `engine-running` lists it, and each must refuse within 5 s; one that fails to refuse is reported, never killed (2027-01-02) |
| `~/local/bin/run-openvino` | OpenVINO GenAI (2027.0.0 nightlies of 2026-12-31 in `~/.local/share/openvino-notes/venv`) on a folder of Intel's OpenVINO IR (`MODEL`; default Qwen4-35B-A3B int4), through `scripts/b390-openvino/serve.py`: a `VLMPipeline` behind `/v1/completions` (raw prompts, streamed), the folder's MTP draft model by default (`DRAFT=0`; `DRAFT_TOKENS`), a continuous-batching pipeline with `KV_GB=N`, port 8000 (`PORT`); the server named `openvino-serve`; one SIGTERM when idle stops it (`stop-engine`); `engines.md`, its section |
| `~/local/bin/run-cascadia` | cascadia 0.2.7 (its Linux bundle under `~/.local/share/cascadia/0.2.7`) on a whole-model OpenVINO IR (`MODEL`; default Intel's Qwen3.8-27B int4) with its default engine `ov-genai` on the GPU, on loopback port 8097 (`PORT`); its probe listener on 0.0.0.0:9100 and its mDNS registration stay on; one SIGTERM when idle stops it (`stop-engine`); `engines.md`, its section |
| `~/local/bin/gpu-reclaim-pressure` | Drains a stale `GPUReclaim` pool with stepped, guarded memory pressure (heavy; see `memory.md`) |
| `~/local/bin/engine-running` | Lists the engines running (`b70-serve`, `b70-decode`, `xenithium-server`, `sglang-serve`, `strata-serve`, `lunatic-local`, `openvino-serve` and `cascadia`) with their pids, nothing if none; every launcher calls it and refuses while it prints a line (2026-12-28; the five later names since 2027-01-01 and 2027-01-02) |
| `~/local/bin/gpu-mem-status` | Read-only RAM and GPU memory overview |

The sixteen scripts of this table are in [`bin/`](bin/) (since 2026-12-28; `run-sglang` since 2027-01-01; the other five
since 2027-01-02), and `~/local/bin` holds a link to each, so the paths above hold. `gpu-reclaim-pressure` is a binary
built from `scripts/b390-port/pressure_test.c`, and stays in `~/local/bin` only. The five launchers of the engines
removed on 2027-01-02 (`run-sglang`, `run-strata`, `run-lunatic`, `run-openvino`, `run-cascadia`) stay as the record
of how each was built and run, and run nothing.

This directory is the GitHub repository `aglyzov/b390-inference-notes` (2026-12-28). It holds the notes, the scripts,
the prompt sets and the reports of the runs: the benchmark reports under `scripts/b390-bline/bench-runs/`, the `.out`
and `.summary` reports under `scripts/b390-bline/logs/` and `scripts/b390-port/ctest/`, and each comparison's
`xscore.json` and `pairs.json`. The raw output beside them is left out by `.gitignore` and stays on this machine:
about 24 MB in 1,850 files, the per-request `*.metrics` samples, the per-prompt answers under `compare/*/fig`,
`text` and `gen`, and the `*.log` files but the three the notes cite by name. Two files of this directory are not in
the repository: `plan-upstream-pr.md`, the plan of the pull request towards upstream, and `issue-draft.md`;
`port-b390-notes.md` refers to the plan by name.

Note: port 8080 is held by another program on this machine for good (seen 2026-12-27, and after the reboot of
2026-12-28). The four port launchers defaulted to it until 2026-12-28 and to `8093` since, the port the notes of the
days before passed by hand; `PORT=` names another.

## Upstream references kept locally

- B-Line's Arc B390 page, `docs/ptl-b390.md`: the flags used here and the figures its claims rest on — upstream's
  (`https://github.com/nxtlvlyt/b-line/blob/main/docs/ptl-b390.md`) since the clone went on 2026-12-30; the package's
  build folder (`scripts/b390-bline/pacman/*/src/b-line/`) holds a copy while it lasts
- `~/local/src/intel-arc-inference-server/docs/` — the engine's own documentation (flags in `17-running-models.md`, `b70-decode` in `18-development.md`, hardware in `01-hardware.md`)
