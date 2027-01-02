# The matrix unit (XMX) on this card, and the engines read for it

Read on 2027-01-01 between 20:36 and 21:36, on the word to look into the code of several engines for XMX and, for
those that have it without naming this card, to say what it would take to run here. Nothing was run on the GPU and no
engine was started. The card was read by one device query and by the offline compiler; every kernel named below was
compiled with `ocloc` on the CPU. Each engine's section is in `engines.md`, "Engines evaluated and not installed".

## How to see XMX in code

XMX, the matrix unit of every Intel GPU from Xe-HPG on, executes DPAS instructions. Each stack spells it its own way,
and a search for these spellings found every use below.

| Stack | What the source calls it |
|---|---|
| OpenCL C, Intel's extensions | `intel_sub_group_<a>_<b>_matrix_mad_k16` or `_k32` (`cl_intel_subgroup_matrix_multiply_accumulate`), with `intel_reqd_sub_group_size(16)` and the 2-D block loads of `cl_intel_subgroup_2d_block_io` |
| SYCL | `joint_matrix`; ESIMD `dpas` and `dpasw` |
| Vulkan | `VK_KHR_cooperative_matrix`: the cooperative-matrix type and its loads, stores and multiply-add |
| Level Zero with machine code | nGEN, oneDNN's header-only assembler; `dpas` in the disassembly |
| Compilers | MLIR's `xegpu.dpas` (XeGPU to XeVM to SPIR-V); Triton's Intel backend (`BlockedToDPAS` to `MatrixDPASOp`); oneDNN's GemmStone |

## The card, read today

- **Vulkan: six matrix shapes, all of eight rows.** Mesa 26.3.3 on this die, asked at 20:54:10 with no engine running
  (`vkGetPhysicalDeviceCooperativeMatrixPropertiesKHR`: an instance and properties, no device; a hundred lines of C
  against `libvulkan.so.1`). All six are in subgroup scope, and there is no seventh. `vulkaninfo` says the extension is
  there but does not list the shapes.

  | M×N×K | A × B, accumulated into C |
  |---|---|
  | 8×16×16 | FLOAT16 × FLOAT16, FLOAT16 and FLOAT32 |
  | 8×16×16 | BFLOAT16 × BFLOAT16, BFLOAT16 and FLOAT32 |
  | 8×16×32 | SINT8 × SINT8, SINT32; UINT8 × UINT8, UINT32 |

  A Vulkan engine written to the 16×16×16 shapes of other vendors gets no matrix unit here unless it asks for M = 8:
  TensorFold's Vulkan engine does not (`engines.md`, the TensorFold section), lunatic-local does.
- **`ocloc` knows the id.** `ocloc` 26.44 takes `-device 0xb080` ("Auto-detected target based on 0xb080 device id:
  ptl-h-a0") and `-device ptl-h`. Compiled for it, kernels with the OpenCL C intrinsics hold `dpas.8x8 (16|M0)` in
  their machine code: eight in Tessera's matmul, 1,707 across the 122 kernels of TensorFold's XPU files that built.
- **oneDNN knows the family.** `/usr/lib/libdnnl.so.3.15` on this machine, with torch 2.16.0's XPU build, has classes
  for `xe3` and `xe3p` and the `dpas` assembler in it. Whether a given operator lands on them is a question for a run.
- **The number that names the die.** Level Zero hands a device's `ipVersion` to `zeDeviceGetProperties`
  (`ze_device_ip_version_ext_t`), and two of the engines read `ipVersion >> 22` as its family: 20 is Xe2 (Battlemage),
  30 is Xe3 (Panther Lake, Wildcat Lake, Nova Lake), 35 is Xe3P (Crescent Island). This card's is `0x07800004`, so 30,
  by the plugin's own device table (`engines.md`, the zml section). zml's plugin has a row for 30; the build of SGLang's
  kernels accepts 20 and 35 only.
- **What the OpenCL runtime advertises** is in `engines.md`, the arcint section (`clinfo`, 17:36):
  `cl_intel_subgroup_matrix_multiply_accumulate` among the extensions.

## What it buys here

For one stream decoding a dense model, nothing: a token reads each weight once, and the rate is the memory bus's
(`arc-ecosystem.md`, "The ceiling of plain decode": 108–115 GB/s implied here). The unit is spent where many rows meet
the same weights: the prompt pass, and the drafted or batched steps. On another B390 an FP16 XMX GEMM reaches 35.8
TFLOPS at 4096³ and 20 at 8192³ (`arc-ecosystem.md`, Sybil Solutions). So the engines with XMX and without this card
would change this machine's prompt passes, not its plain token rates, and the question for each is what else it would
cost to get there.

## The engines, in one table

"Names this card" is whether the tree names the B390 or Panther Lake; where only the architecture is known, the cell
says so.

| Engine | Stack | The matrix instruction in its code | Names this card | To run here |
|---|---|---|---|---|
| Strata | SYCL, ESIMD, oneMKL | `joint_matrix` in 58 files, ESIMD `dpas` in 78; its int8 DPAS prefill off on this die by its own issue 8448 | yes, with two records measured on a B390 | the Terminal's package for this card: Qwen4's engine 0.1.84 stops at the load of the current UD-Q4_K_XL; Inkling-2-Mini's runs, 12 tok/s by its default path (the die classed `Alchemist/Xe`), 17 plain and 15–39 with DFlash 2 on its fast set (`STRATA_INK_INTELARC=1`, `jm_xmx=1`) |
| xe-serve | Level Zero; OpenCL C by `ocloc`, or JIT from SPIR-V | the intrinsics in 38 of 51 kernel files (1,994 calls); 2,656 kernels built here for this die | yes: `ptl`, a guide, two records measured on a B390 | nothing to port; but under this machine's IGC 2.44.5 its zero-spill gate refuses every Qwen4 load (`XE_ALLOW_KERNEL_SPILLS=1` lifts it) |
| Tessera | Level Zero; OpenCL C through `ocloc` | `intel_sub_group_bf16_bf16_matrix_mad_k16` in four kernels; eight `dpas.8x8` when built here | no: `intel 0xe2*` | a platform row, a bandwidth row, a preset; then the planner on 12 cores |
| TensorFold, XPU path | Level Zero; OpenCL C by `ocloc`, nGEN | the intrinsics in 20 kernel files, nGEN for the prompt GEMMs | no | a port: a build target, nGEN for Xe3, a memory rule, a card class, two spilling kernels |
| TensorFold, Vulkan path | Vulkan | cooperative matrices, 16×16×16 only | no | its SIMD kernels as shipped; the 8-row fragment to write for XMX |
| zml | XLA's PJRT plugin: XeGPU, Triton, oneDNN | `xegpu.dpas` in its attention kernels; `BlockedToDPAS` in the plugin | no | a memory fraction set in the program; a command-line chat only |
| arcint | llama.cpp under 440 patches, OpenCL C | the intrinsics in 19 kernel files, compiled at the first start | no: `0xe223` and `0xe211` only | a memory rule and a working card probe; GGUFs |
| SGLang with sgl-kernel-xpu | Python; SYCL, CUTLASS | in the kernels repository (CUTLASS; the intrinsics in its `xe20` rows), none in SGLang | no: `bmg` and `cri` only | Docker; it falls back to Triton and torch; a `ptl-h` row for its own kernels |
| SGLang XPU by Sybil's recipe (trellis-serve's exl3xpu) | SYCL ESIMD, oneDNN, Triton | ESIMD `dpas` in four kernel sources (`xmx::dpas`, `DpasKernel`: 5 to 128 rows); oneDNN's int8 GEMM and fused attention for the prompt pass; a vector GEMV for 1 to 4 rows | yes: the recipe is for this card | nothing to port; built and run here on 2027-01-01, in a container on Kiri |
| vllm-xpu-kernels | SYCL, oneDNN, CUTLASS | none of its own; oneDNN's and CUTLASS's | the die by name (`intel_gpu_ptl_h`), the card no | a source build with `ptl-h` among the targets, or JIT; then vLLM |
| cascadia | OpenVINO; llama.cpp's SYCL backend | OpenVINO's, per kernel unread; `dp4a`, not XMX, in llama.cpp's matmuls | yes | nothing to port; its bundle; run 2027-01-02 on Intel's Qwen3.8-27B int4 (6.7–7.0 tok/s plain) |
| OpenVINO GenAI 2027.0, a nightly | OpenVINO's GPU plugin, oneDNN | through the plugin's kernels (`GPU_HW_MATMUL` among the capabilities it reports for the card; which kernels this model lands on the unit not read) | the card read as `arch=v30.0.4` | a private environment with the nightlies; run 2027-01-02 on Intel's Qwen4-35B-A3B int4 (28–29 plain, 34–43 with its MTP draft) |
| lunatic-local | Vulkan | cooperative matrices: 8×16×32 int8, 8×16×16 fp16 | yes | nothing to port; its release binary; run 2027-01-02 on Qwen4-35B-A3B UD-IQ4_XS (31–33 plain, four slots at 72 tok/s together) |
| xenolith | Level Zero, SPIR-V | the intrinsic in three kernel files | yes | nothing to port; one model |

## Not done

Four engines of this list run: SGLang XPU by Sybil's recipe, on the user's word the same evening (2027-01-01,
23:24–23:31), and Strata, lunatic-local and cascadia the night after (2027-01-02: Strata's Inkling engine on the GPU,
its fast set with the matrix unit on, its Qwen4 engine stopping at a load; lunatic-local's cooperative-matrix kernels;
cascadia through OpenVINO's plugin), and OpenVINO GenAI on its own beside them: each in `engines.md`, its section.
xe-serve's 63 modules were compiled with `ocloc` on the CPU for this die (`engines.md`, the xe-serve section) and none
of them executed; no other engine built or run; the Triton, CUTLASS and oneDNN code that three of them depend on not
read beyond the names in their binaries; SGLang's and vLLM's own memory rules not read (the recipe's footprint on this
machine was measured instead); the query's source and output not kept in this repository.

Evidence: `/tmp/opencode/cmquery/` (the query and its output of 20:54), `/tmp/opencode/ocloc-tessera/` (Tessera's and
TensorFold's compiles, binaries and disassembly), `/tmp/opencode/xeserve/` (xe-serve's builds, readings and scripts),
`/tmp/opencode/trellis-serve/` (the recipe's kernels at `0fab6452`), and the clones named in each section of
`engines.md`. `/tmp` is a tmpfs here, so none of this was durable, and all of it went with `/tmp/opencode` on
2027-01-02 (`models.md`, "The cleanup of 2027-01-02"); the recipe's run left its reports in
`scripts/b390-sglang/logs/` and `scripts/measured-round/logs/`.
