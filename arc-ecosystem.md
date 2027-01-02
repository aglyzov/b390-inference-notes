# The Intel Arc inference ecosystem, as read through supernovae/intel-arc-inference-lab

Read on 2027-01-01 between 18:10 and 18:50. The lab (`https://github.com/supernovae/intel-arc-inference-lab`) links
35 repositories, an agent skill and Intel's documentation; all of it was read, each README and the sources behind the
figures that concern this card. Nothing was run on the GPU. One thing was installed: the skill, into OpenCode. (Later
the same day, on the user's word, Sybil's recipe was built, installed in a container and run: `engines.md`.)

## The lab

"Real Linux LLM benchmarks, upstream Xe2 kernel & multi-GPU patches, and a living directory for Intel Arc Pro B70
(plus B60, B65, and B390) inference", by Byron Miller (`supernovae`), who places himself at Kybern and calls the work
"Independent community research, not an Intel product or support channel" (his training lab's README). MIT, created
2026-12-04, 22 commits (20 his, 2 by `riceharvest`), its head `701261e` of 2026-12-07,
11 stars (GitHub API, 18:24). The hardware is a rig of four Arc Pro B70 (32 GB each) over PCIe at a 230 W cap a card,
so most of what it measures is a different class of machine from this one. What travels is its method: every number
links to its commit, command, parity check and raw receipt, regressions included. Its 11 receipts are JSON that
`tools/receipt.py check` validates, and its CI gate passes here on the CPU: "11 receipts passed", 8 tests, 0.6 s
(18:21). For a B390 it has little beyond one row in its skill's hardware table: an iGPU on system DRAM, sharing
package power with the CPU.

## The skill `intel-arc-inference`: checked, and installed into OpenCode

**What it is.** `skills/intel-arc-inference/` of the lab: `SKILL.md` (57 lines), four references (a diagnosis tree, an
Xe2-to-CUDA mapping, hardware profiles, X-Forge orchestration), four Python scripts, and a four-line `openai.yaml`
(a display name for another harness). It adapts `sybil-solutions/inference-optimisation-skill` (MIT, 3,921 stars),
whose MIT notice it carries. Its method: seven rules (inventory the board; model the slowest rank; inspect real
checkpoint dtypes; do not trust idle PCIe or P2P flags; time every phase apart; no drafting claim without exact
parity and a concurrent run; stock, candidate, candidate, stock), then baseline, experiment, receipt.

**Checked (18:15–18:21).** Every file read in full.
- No network and no writes. The scripts import the standard library only; the one subprocess is `unitrace` with
  `--metric-list`, a 5 s timeout, and only if `unitrace` is on PATH (it is not here).
- No hidden text: the only characters outside ASCII are typographic (arrows, dashes, box drawing, `×`, `µ`, `−`, `’`).
- The frontmatter holds `name` and `description` and nothing else; no instruction in it reaches outside its task.
- It agrees with this repository's discipline (one variable at a time, a control in the same period, the phases timed
  apart, negative results kept), and it says "Follow the target project's GPU lock", which here is `AGENTS.md` and
  `bin/engine-running`.

**Verdict: legit.** Installed as a plain copy of the lab's directory at `701261e` into
`~/.config/opencode/skills/intel-arc-inference/` (18:33; 11 files, 84 KB, identical to the source, `diff -r`), where
`weavon` and `zword` already are. OpenCode lists it at once and loads it as `intel-arc-inference`. A copy, not a
clone: instructions an agent follows should change only when someone reads the change.

**Run here (18:20 and 18:35), none of it on the GPU:**
- `scripts/arc_inventory.py` (PCI sysfs only): one device, `0000:00:02.0`, `0xb080` named "Arc B390", driver `xe`,
  `renderD128`; the link fields read "Unknown" and 0 of 255, which say nothing for a GPU on the host bridge.
- `scripts/xforge_detect.py`: `"installed": false`, `recommended_modes` `manual_arc_skill_loop`; it finds `ocloc`,
  `clang` and `llvm-spirv`, and none of X-Forge, `unitrace`, VTune, `icpx` (the oneAPI wrapper puts `icpx` on PATH
  only when loaded) or an agent CLI.
- `scripts/rank_roofline.py`: the one script that pays here now; see the ceiling below.

**What holds on this card, and what does not.**
- Rule 1 holds: the PCI IDs `0xb080`–`0xb086` (this card is `0xb080`), "12 Xe cores" (Level Zero reports 2 slices × 6,
  96 EUs; `port-b390-notes.md`, "Verified on this machine"), "System DRAM", "Shares package power".
- Rules 2 and 4 (the slowest rank of a TP2/TP4 group, the PCIe link under load, "all 12 directed pairs" of four cards)
  are for the rig. One iGPU has no rank and no peer.
- Rules 3, 5, 6 and 7 (dtypes, phases, parity with concurrency, ABBA) hold anywhere.
- `scripts/xe2_occupancy.py` models Xe2: 8 threads a XVE, 64 sub-groups a core, 64 KB of GRF a XVE. This die reports
  10 threads an EU (`port-b390-notes.md`), so its occupancies do not transfer; `--threads-per-xve` is a flag, the rest
  of the Xe3 geometry is not in it. The skill says as much ("qualify via `ocloc` / device props").
- Its X-Forge branch is dormant here: X-Forge is not installed, and its first step, `x-forge calibrate`, is a GPU
  load, so by `AGENTS.md` it waits for the user's word and for no engine running.
- `references/diagnosis.md` names the toolchain: `intel_gpu_top` or `xpu-smi`; Level Zero timestamps, `unitrace`,
  VTune `gpu-hotspots` and `gpu-offload`, `ONEDNN_VERBOSE=1`, `ocloc`'s spill report; the engine's own bench. Here
  `intel_gpu_top` and `ocloc` are installed (`image-generation.md`: `intel_gpu_top` does not support `xe`),
  `xpu-smi`, `unitrace` and VTune are not. The two libraries `unitrace` needs for its `ComputeBasic` counters are
  here, `libigdmd` (`intel-metrics-discovery 1.16.200`) and `libigdml` (`intel-metrics-library 1.0.257`);
  `intel/gpu-ai-skills` builds `unitrace` from source in its `xpu-profile-unitrace` skill.

## The ceiling of plain decode on this machine, from the bytes a token

The notes had no bandwidth figure for this machine (the `membw_probe` went with xpu-serve). One can be had without
the GPU: the weight bytes an engine reads for one decoded token, from the safetensors headers, times the plain rate
already measured. Read on 2027-01-01 between 18:38 and 18:41 from `~/local/models/`; the plain rates are the README's,
measured on short prompts, so the KV reads are left out. Per token: every tensor under `layers` plus `lm_head`; not
`embed_tokens` (one row is read; 2.37 GiB in Qwen3.8-27B), not the vision tower (0.86 GiB; 1.54 in the port's Muse
pack), not the drafter (0.79 GiB in Qwen3.8-27B; 5.16 GiB in B-Line's Muse pack).

| Model and pack | Read a token (GB) | Plain here (tok/s) | Implied (GB/s) | `rank_roofline.py` at 115 GB/s |
|---|---:|---:|---:|---:|
| Qwen3.8-27B, the port's GPTQ export (groups of 64) | 15.72 | 6.9–7.3 | 108–115 | 7.32 |
| Qwen3.8-27B, B-Line's W4A16 AutoRound pack | 15.14 | 7.5–7.6 | 114–115 | 7.60 |
| Muse-Glimmer-1.5-30B, the port's INT4 | 13.67 | 7.6 | 104 | 8.41 |
| Muse-Glimmer-1.5-30B, B-Line's W4-g32 with the QAT overlay | 13.67–15.33 | 7.6 | 104–116 | — |

B-Line's Muse pack reads from two places, `W4-g32` (15.03 GiB of safetensors) and a `QAT-g256` overlay (13.40 GiB in
its own format) that replaces part of it, so its row runs from the port's count for the same model to every layer
tensor in `W4-g32`. The MoE models are left out: their bytes a token depend on the routing.

- **The two engines' plain decode of Qwen3.8-27B runs at 108–115 GB/s.** Given 115 GB/s, the skill's calculator returns
  7.32 and 7.60 tok/s against 6.9–7.3 and 7.5–7.6 measured: within 0.4–3 %. That 115 GB/s is another B390's figure, a
  device copy measured by Sybil Solutions (below); nothing here measured this machine's, and the arithmetic says it
  sustains at least that. It is 70–75 % of what LPDDR5X-9600 carries on 128 bits (153.6 GB/s); Intel specifies this
  CPU for "Up to LPDDR5X 9600 MT/s", and at what speed this machine's memory runs only root can read.
- **So plain decode of a dense model is at the bus here, and B-Line's plain lead on Qwen3.8-27B is its pack's**: 0.58
  GB fewer a token (15.14 against 15.72; a compressed-tensors pack against GPTQ in groups of 64), 3.8 %, each engine
  at its top rate near 115 GB/s. Muse on the port is 10 % under (104 GB/s).
- **What is left for plain decode** is fewer bytes: a smaller pack, or not reading all of the head, which in Qwen3.8-27B
  is 2.37 GiB of the 14.64 GiB read a token (16 %). Everything else is a drafter's or the prompt pass's.

## Other people's measurements of the B390

### Sybil Solutions: SGLang XPU in Docker (2026-11-15/16)

`sybil-solutions/local-ai-registry` (MIT, 584 stars), `data/sources/ornith-b390-exl3/`: a recipe, its Dockerfile, and
`hillclimb-2026-11-16/` with `THEORY.md`, `PLAN.md` and the evidence. It is the hill-climb behind
`inference-optimisation-skill`, which the Arc skill adapts. Machine: a Dell XPS 14 DA14260, Core Ultra X7 358H, Arc
B390 (Xe3), 64 GB LPDDR5X-9600, Linux `xe` driver, Docker with the render node passed through and 2 GiB of private
shared memory.

**The stack:** the image `lmsysorg/sglang@sha256:e4e10d66…` (an SGLang XPU base on Torch 2.13), trellis-serve at
`0fab6452` (its K4 grouped MoE decode and XMX/DPAS prefill kernels, an `xpu2` sampler), oneDNN
2026.0.2, and three SYCL libraries built in the image (INT8 prefill GEMMs and oneDNN SDPA; a MoE kernel with 64-row
prefill blocks). So SGLang's XPU backend runs on this GPU under Linux, in a container.

**The GPU, as they measured it in the container (2026-11-15, `THEORY.md`):** LPDDR5X-9600, 128-bit, 153.6 GB/s by the
spec; **about 115 GB/s** as a device copy, 106 GB/s as read-reduce; FP16 XMX GEMM 35.8 TFLOPS at 4096³ and 20 at 8192³
("clock/thermal drop").

**The model:** Ornith-1.5-35B-A3B, EXL3 at 4 bpw, FP8 KV, a context of 262,144, one MTP draft whose head reads a
vocabulary pruned to 256 blocks (32,768 of 248,320 tokens), sampling on the GPU, INT8 prefill in 4,096-token chunks.
1.648 GB read a token (experts 0.508, dense 0.758, head 0.382); 2.43 B active linear parameters.

| Metric | Their previous recipe (2026-11-15) | Hill-climbed (medians of interleaved runs) |
|---|---:|---:|
| Decode, 1 user | 43.6 tok/s | 53.0 |
| Decode, 4 users, aggregate | 84.7 | 103 |
| Prefill 4K / 32K | 1,341 / 1,037 tok/s | 1,850 / 1,660 |
| Prefill 128K / 256K, cold (single runs) | 521 / 297 | 980 / 628 |
| TTFT, a 256K prompt | 14 m 40 s | 6 m 51 s |
| KV pool | 264K tokens | 1,048,576 tokens |
| Startup | 113 s | 43 s (persistent SYCL, NEO and inductor caches) |
| Peak footprint (GTT + anon) | about 31 GiB | 38.1 GiB (cap 46) |

Their acceptance gates, run by their Lab on 2026-11-16 with thinking off: 41.0 tok/s decode (28.6 before) and 667 tok/s
prefill (255 before; 213,570 prompt tokens in 320.0 s). Their ceilings for one user: 68 tok/s without drafting, 97
with one draft and a pruned head, 103 with two, at 115 GB/s; they reached 53. What moved the numbers: the pruned draft
head (+14 %), the on-GPU sampler (+10 %), INT8 prefill with oneDNN (+50 % at 32K, 2× at 256K), 256 threads for the
prefill MoE block ("tuned for Xe3 (defaults came from a larger card)"). Measured and rejected: two or three drafts (this
model's head accepts about 14 % at depth 2), a fused GEMV, shared-expert fusion, MoE staging, prefill graphs, other
chunk sizes.

Three of their findings match this repository's: a forced stop during a long prefill "caused an xe GPU fault", so
requests finish before a stop; a long cold prefill starves the other requests (about one decode step a 4,096-token
chunk); the driver's XPU allocations "are not reflected in the container's cgroup memory", so they sampled
`drm-resident-gtt` over the container's processes.

**Run here on 2027-01-01, on the user's word:** the recipe built as pinned, started on this machine and measured. One
stream 34.3–55.4 tok/s with the draft (35 plain), four streams 90–102 tok/s aggregate (86 plain), the prompt pass
1,886–2,075 tok/s at 32K tokens; level with their record. It holds 24 GiB for a 19.8 GB pack and was the first engine to
serve four streams on this card (`engines.md`, "Sybil Solutions' SGLang XPU recipe"; `benchmarks.md`, its section).

### xe-serve: a laptop iGPU guide

`SergiioB/xe-serve` (Apache-2.0, 234 stars, created 2026-12-03; head `c80a33c` of 2027-01-01): a C++20 engine on
Level Zero with no oneAPI, SYCL, Python or PyTorch ("builds with `g++` + `libze1`"), OpenAI, Anthropic and Responses
APIs, and "lossless speculative decoding". Its kernels ahead of time exist for the discrete Battlemage cards only; an
iGPU "compile[s] the portable `.spv` modules through Level Zero JIT at startup" (over 120 s cold on the full EXL3
module). It names this card in 26 files (the B390 in 11, Panther Lake in 23) and `0xB080` in 7, and
`docs/LAPTOP-IGPU-GUIDE.md` is about Panther Lake (`ptl`, `0xB080..0xB0BF`, 12 Xe3 cores) and Lunar Lake. It states
a memory rule for this card, as the port and B-Line do (`engines.md`, its section there, has the rest): the device is
capped at `MemAvailable - 2 GiB` (`kUmaOsHeadroomBytes`, `src/vram_reserve.hpp`), and `src/host_util.hpp` reads
"MemAvailable plus GPUReclaim", as inferzero did from 2026-12-26 (`memory.md`); the budget for pinned host memory is
sized apart from it, 4 GiB kept back and 1 GiB on a UMA GPU (`src/host_pin_budget.hpp`), not coordinated with the first
(their audit, item 5).

| Their receipt on a Panther Lake (Arc B390, Linux) | Decode | Prefill | Their conditions |
|---|---:|---:|---|
| `xe-serve`, Qwen4-35B-A3B EXL3 3.17 | 20.22 tok/s serial (18.85–20.43); 34.69 with MTP-K2 (25.94–35.00) | 657.9 tok/s median (652.0–777.9) | Real sampling (T=1.0, P=0.95), `n=3`; 7.54–9.5 GiB of UMA, the MoE experts streamed; "host had idle `ovms` holding ~20 GiB RAM"; "clean-host resident curve pending" |
| OpenVINO 2027.0, Qwen4-35B-A3B INT4 | 30.3–32.7 tok/s | 1,134–2,012 tok/s | "External OpenVINO reference" |
| `xe-serve`, Gemma-4 12B-it EXL3 4.00 bpw | 9.87 tok/s median (9.75–9.88) | 589.7 tok/s median (568.7–690.3, 683 tok) | Real sampling (T=1.0, P=0.95, K=64), `n=3`; 6.31 GiB of UMA, resident; "SPIR-V JIT, `0 B` spill after `gemma4_attn_prefill_xmx_su_bf16_d512` fix" |

The same model here: the port 34–36 plain, the prompt pass 2,200–2,500 tok/s; B-Line 28.8–32.6 and 2,000–2,600
(`README.md`). A comparison across machines, and xe-serve's Qwen4 row was taken with 20 GiB of the RAM held. Their
ceiling for a dense Muse Glimmer 1.5 30B INT4 on this memory: 136 / 14.1 GiB, about 9.6 tok/s serial; the port here
reads 13.67 GB a token and runs at 7.6.

## What the Xe3 compiler did to other people's OpenCL kernels

Both projects ported Battlemage (`bmg`) kernels to this die and wrote down what broke: xe-serve in its audit (§6),
Sybil in its hill-climb README.

- **Sub-group width.** `qwen4_gdn_conv_silu_prefill_bf16` used `intel_sub_group_block_read_us8`/`write_us8` without
  `intel_reqd_sub_group_size(16)`: "Xe3 IGC compiled it as SIMD32 and broke subgroup-uniform `cbase` addressing", so
  every prefill chunk above 8 rows corrupted the output and the chunk was capped at 8. With the attribute (now enforced
  by `tests/audit_static.py`) the pass went from 112.3 to 727.6 tok/s at exact greedy parity.
- **Spills.** `gemma4_attn_prefill_xmx_su_bf16_d512` spilled 64 B (one register) "under Xe3-LPG IGC"; computing its tile
  mask on the fly brought back 0 B on `ptl`, `bmg_g21` and `bmg_g31`.
- **Split-K on 8–12 cores.** `exl3_dec_sk_split` always picked `sk = 8`, where the target is 24 work-groups on `ptl`
  against 64 on a B70: 128 work-groups and an 8× FP32 partial traffic for a 2,048 × 4,096 GEMV. Fixed for targets of 24
  and fewer.
- **L2 size.** When `zeDeviceGetCacheProperties` reports `l2_cache_bytes == 0`, an unknown card fell through to the
  B70's 12 MiB strip cap; now 4 MiB for this card.
- **Stores.** Sybil: "fused K4 GEMV split-K partials need L1-uncached stores + `fence(clean)` on Xe3", so that path
  stays off in their build. And XPU `torch.topk` "crashes on wide inputs", hence their staged sampler.

On this side: the port compiles its kernels for `ptl-h` ahead of time with `ocloc` (`port-b390-notes.md`), and its
147 `.cl` files state `intel_reqd_sub_group_size` in 107; 151 of 502 kernel declarations carry it on the line above
(the count is by declaration, templates in headers aside). The one file with the width-sensitive builtins and no such
attribute is `tools/probe/kv8_decode_loads.cl`, a probe. On this die 196 engine binaries spill registers, worst
`attn_v2_M16_T32` at 11,328 B a thread (`port-b390-notes.md`); xe-serve's gate demands 0 B, and under this machine's
IGC 2.44.5 it would refuse every Qwen4 load of its own (`engines.md`, the xe-serve section).

## What the directory says of the engines here, and of engines not yet looked at

- **`urakozz/intel-arc-inference-server`**, the port's upstream (AGPL-3.0, 93 stars, created 2026-09-28, pushed
  2027-01-01): listed as "custom Level Zero / OpenCL B70 server covering Qwen4, Flash Next, Qwen3.8-27B and Inkling 2
  Mini". Nothing in the lab that `port-b390-notes.md` does not have.
- **`Niluthon/Xenithium`**, B-Line's parent (Apache-2.0, 129 stars, created 2026-10-26, pushed 2026-12-29): its GitHub
  description is for "Intel Arc Pro B70, B65, B60, B50, B580 and B570 (Battlemage)", its README "Run local LLMs on
  Intel® Arc™ Pro B70, B65, B60 and B50 GPUs": neither names the B390, so the support stays B-Line's, as `engines.md`
  says. Its tested stack: loader 1.32+, `libze-intel-gpu1` 26.35+, IGC 2.41.15, oneAPI 2026.2.
- **TensorFold** (2,927 stars): its README says it "serves language models from a Zig binary on Apple Silicon, NVIDIA
  and AMD GPUs" and "runs Metal, CUDA or HIP kernels directly"; its description says "Metal, CUDA and Vulkan". No Intel
  line in either: the XPU path is the unofficial one `engines.md` found refusing this card. The lab submits to it
  upstream: four pull requests merged (#6372, #6423, #6424, #6426), the rest drafts or in review on 2026-12-05, among
  the 27 TensorFold pull requests and issues its `docs/upstream.md` links.
- **`steveseguin/b70-optimization-lab`** (88 stars, MIT-0) is "Arcane for Intel Arc Pro B70": a `b70` command and a
  `b70_engine`. Not the port: neither name is in the port's tree (`b390-port-2.0`, `271e5a26`) nor in these notes,
  whose `b70-serve` and `b70-decode` are the port's own targets.
- **`kindlingai/tessera`** (MIT, 188 stars, Rust; head `579f00e` of 2027-01-01): "Intel Xe2 OpenCL C" lowering rules
  for attention, linear layers, MXFP4 experts and trellis decode. The B390 and Xe3 are named nowhere in its tree (three
  regex hits: a hash and a byte literal). Read by its README here; assessed in the code the same evening (`engines.md`).
- **An offer.** `COLLABORATION.md`: "I have four Arc Pro B70s on PCIe. If you maintain an inference engine and want to
  try a kernel, a quant or a drafter on those cards, get in touch." For the port's pull request towards upstream
  (`plan-upstream-pr.md`, kept out of the repository) that is a second machine to test on; contact is on X or by a
  GitHub issue.

## A yardstick from the discrete card

The lab's receipts, all on B70s: TensorFold decodes Qwen3.8-27B plain at 34.0, 56.3 and 76.0 tok/s on one, two and
four cards, its W4A8 prompt pass at 3,203 tok/s (TensorFold #3583); Qwen4-35B-A3B in its TFQ Ultra pack at 30.15
plain on one card and 32.22 on four, with the embedded drafter on one card group 32.3 to 55.9 on code and 48.8 on chat,
and four-way chat down from 80.3 to 72.4; its FP8 pack at 74.2 plain and 227.1 drafted on four cards. Sybil's B70:
Qwen3.8-27B in EXL3 at 91.2 tok/s on vLLM, 25.0 on llama.cpp Q4_K_M. Against this machine's 6.9–7.6 plain on
Qwen3.8-27B, the one card is 4.5–4.9× ahead, where its 608 GB/s bus (about 600 sustained) against the 108–115 GB/s
implied here is 5.2–5.5×: the dense model scales with the memory, as the arithmetic says it must. On Qwen4-35B-A3B the
port's 34–36 plain is level with a B70's 30.15 on a different pack.

## The official stack

- **`intel/compute-runtime`**: Panther Lake and Wildcat Lake are under "Integrated" in "Supported Platforms" (production
  quality: OpenCL 3.1, Level Zero 1.18); "Crescent Island" is listed as pre-release, and is the discrete D270. Here:
  26.44.40734.
- **`intel/metrics-library`**: "Xe3 graphics devices (formerly Panther Lake, Wildcat Lake, Nova Lake)", metrics 6.15
  for Panther Lake. The counters exist for this die; `unitrace` is the piece not installed.
- **vLLM's XPU install page** (`docs.vllm.ai`, the developer preview): "Intel Data Center GPU, Intel ARC GPU",
  Python 3.14 (here 3.14.10), `vllm-xpu-kernels` as the dependency, compute runtime 26.18 or newer from its v0.1.10,
  the images `vllm/vllm-openai-xpu:latest` (stable from v0.26.0) and `:nightly`, and a Recipes key for "Intel Arc Pro
  B70" (`--hardware arc_pro_b70`). "vLLM initially supports basic model inference and serving on Intel GPU platform."
  The Intel section names no iGPU; `intel/llm-scaler` (614 stars) is for "Intel® Arc™ Pro B60 and B70 GPUs".
- **SGLang's XPU roadmap** (#44674, 2026Q4, opened 2026-10-16, open): sparse and linear attention, MXFP4/MXFP8 GEMM and
  MoE, and "begin enabling the Intel Data Center GPU code-named Crescent Island": the D270 again, not this die.
- **`intel/gpu-ai-skills`** (Apache-2.0, 59 stars): Intel's own skills pack, 26 of them, for PyTorch XPU, vLLM XPU,
  SGLang XPU and llama.cpp SYCL: setup, sizing (`model-can-it-fit`, `model-config-recommend` "against Intel Arc
  B-series specs"), running, benchmarking, profiling (`xpu-profile-unitrace`, `vtune-gpu-hotspots`,
  `vtune-xpu-offload`), migration. Its `scripts/install.sh` installs "into every agent skills directory it detects",
  opencode among them. Not installed here: it is for the vLLM and SGLang stacks, which are not here.
- **`IntelLabs/X-Forge`** (Apache-2.0, 37 stars): "Agentic inference optimization for GPUs and CPUs … In active
  development: interfaces change without notice, and it is not meant for production." It needs an LLM endpoint or an
  agent CLI and a PyTorch XPU stack. The lab's `docs/x-forge.md` is its guide for Arc.
- **`jonathanding/llm-learning`** (9 stars, no licence file, last push 2026-04-28): the iGPU path the lab's
  architecture review adapted, 13 chapters from Xe2 architecture through oneDNN and OpenVINO to the NPU. "All content
  … is AI-generated. It may contain errors or inaccuracies", and the lab found several of its constants to be Xe1's.

## The directory

The 35 repositories the lab links, by the GitHub API at 18:24 (stars; last push 2026 unless said). "Card" is whether
the README or the tree names the B390, Panther Lake, Xe3 or an iGPU.

| Group | Repository: what it is (stars, licence) | Card |
|---|---|---|
| Engines of the port's family | `urakozz/intel-arc-inference-server` (93, AGPL-3.0); `Niluthon/Xenithium` (129, Apache-2.0); `steveseguin/b70-optimization-lab`, Arcane (88, MIT-0); `marfrit/arcint` (39, Apache-2.0) | no (Arcane: one line) |
| Other native engines | `SergiioB/xe-serve` (234, Apache-2.0); `ashhart/TensorFold` (2,927) and `supernovae/TensorFold`, its fork (0); `kindlingai/tessera` (188, MIT) | xe-serve only |
| Intel's stack | `intel/compute-runtime` (1,485); `vllm-project/vllm-xpu-kernels` (94); `intel/llm-scaler` (614); `oneapi-src/level-zero-tests` (66); `intel/metrics-library` (19); `IntelLabs/X-Forge` (37); `intel/gpu-ai-skills` (59) | compute-runtime, metrics-library |
| vLLM, SGLang, llama.cpp, EXL3 | `sgl-project/sglang` (40,367); `ggml-org/llama.cpp` (141,522); `sybil-solutions/exl3xpu` (38, MIT; last push 2026-09-26); `snailium/llama.cpp-sycl-intel-b70` (13); `riceharvest/vllm`, a fork (0) | no |
| Recipes and records | `sybil-solutions/inference-optimisation-skill` (3,921, MIT); `sybil-solutions/local-ai-registry` (584, MIT; not in the lab's list, found through it); `SergiioB/intel-arc-pro-b70-inference-cookbook` (226); `riceharvest/b70-cookbook` (7); `MikeCaldera/intel-arc-pro-b70-qwen38-vllm` (50); `wu1ff/B70-LLM-Controller` (5); `Hal9000AIML/arc-pro-b70-inference-setup-ubuntu-server` (36) | Sybil's two |
| B70 tools | `PMZFX/intel-arc-pro-b70-benchmarks` (99; last push 2026-04-22); `kyuz0/intel-b70-ai-toolboxes` (49); `exzile/intel-arc-pro-fan-control` (42); `riceharvest/b70-sram-superopt` (1) | no |
| The lab's own | `supernovae/intel-arc-inference-lab` (11, MIT); `supernovae/model-lab` (106); `supernovae/kybern-workshop` (59); `supernovae/intel-arc-training-lab` (0): training on B70s | the lab |
| Learning | `jonathanding/llm-learning` (9) | no |

Twenty-nine of the 35 READMEs never name this card, its generation or an iGPU, and `urakozz`'s names only the D270.
The directory is for discrete B70s; for this machine its value is the few that do (xe-serve's guide, Sybil's recipe,
Intel's two driver repositories), the method, and a pointer: xe-serve sends "Intel AI PCs (Panther Lake, Lunar Lake,
or Arrow Lake iGPU/NPU)" to `cascadia`, which is in `engines.md`.

## What this repository can take from it

1. **Ceilings first** (Sybil's first principle; the Arc skill's Step 1). The table above is this machine's, for dense
   plain decode. A measurement of this machine's own bandwidth would replace the borrowed 115 GB/s: X-Forge's
   `calibrate` does it, or a probe like xe-serve's or the removed `membw_probe`'s, on the user's word.
2. **Concurrency is reported two ways**: the aggregate over the whole window and the rate in the interval where every
   stream decodes; and a drafter is judged on both a solo and a concurrent run, since one can lift the first and lower
   the second (TensorFold's native MTP: +73 % solo, −10 % on four chat streams; their receipts). The benchmarks here
   are single-request, and B-Line serves one slot on this card.
3. **A drafter result lists proposed, accepted and committed tokens**, with the drafting disabled as the control (it
   must propose 0). `benchmarks.md` records the token ids; the counts would sit beside them.
4. **`rank_roofline.py` is installed and enough for one GPU.** It is in the skill's `scripts/` directory and takes
   `--rank <GB a step> <GB/s>` for each rank, `--tokens-per-step <n>`, and, for the compute roof, `--flops-per-step`
   with `--peak-tflops` (35.8 TFLOPS FP16 XMX on another B390, 20 when it warms).
5. **For the port's kernels**, the Xe3 list above: a declared sub-group width, 0 B of spills under this die's IGC
   (2.44 here), and split-K sized for 12 cores.
6. **When a report goes upstream** (`plan-upstream-pr.md`, `issue-draft.md`): the lab's norms are this repository's. A
   minimal public reproducer and a known-good baseline; a runtime failure told from a model-format or engine one; and
   private host names, paths and prompts removed.

## Not done

Nothing installed but the skill; nothing run on the GPU; `intel/gpu-ai-skills`, X-Forge and `unitrace` not installed;
xe-serve's receipts on this card not reproduced here (its code is read in `engines.md`; nothing of it was run; Sybil's
recipe was, later the same day: `engines.md`); this
machine's bandwidth and memory speed not measured; the B70 projects not read beyond their READMEs; the 27 TensorFold
and six Tessera pull requests the lab links, not opened.

Evidence: the lab cloned to `/tmp/opencode/arc-lab` (`701261e`); the 35 READMEs, the metadata (`meta.json`), Sybil's
recipe, Dockerfile and hill-climb notes, xe-serve's guide and `src/l0_runtime.cpp`, Intel's spec page and the vLLM page
under `/tmp/opencode/arc-lab-links/`; xe-serve cloned to `/tmp/opencode/xe-serve` and Tessera to
`/tmp/opencode/tessera` (depth 1 each). `/tmp` is a tmpfs here, so none of this was durable, and all of it went with
`/tmp/opencode` on 2027-01-02 (`models.md`, "The cleanup of 2027-01-02"). The skill's copy in
`~/.config/opencode/skills/` is.
