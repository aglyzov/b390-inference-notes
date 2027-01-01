# Image generation: the models, the tools, and what is on this machine

Last updated: 2027-01-01.

> **State of 2027-01-01: research only.** No image model, tool or benchmark has been installed or run on this machine.
> Every speed figure below is someone else's run, read from the web on 2026-12-30 and 2027-01-01 and named by its
> source; the "B390" rows are other people's B390s (one is a Lunar Lake), and nine of the thirteen run on Windows. What
> was read from this machine is in "On this machine" and says so. "Next steps" lists what a first run would take; each
> starts on the user's word, by `memory.md`, "Pre-run checklist".

## The models that are hyped (read 2026-12-30)

Three boards disagree on the best open model, which is itself the finding:

- **Artificial Analysis, AA-Image-T2I v2.1:** Ming-Image-0.2-Design leads the open weights at 1,095 Elo, 24th–26th
  overall and 171 behind GPT Image 2.6 (1,264–1,265); then MiniMax H3-Image at 1,066, and Qwen-Image-2.1, FLUX 3
  Image Klein and Fibo 2.0 together at 1,037–1,049, with FLUX.2 dev fixed at 1,000 (read by gpuwerk on 2026-12-07, by
  iadecider on 2026-12-13 and by aireiter).
- **LMArena text-to-image** (update of 2026-11-29, 7,167,079 votes, 88 models): Qwen-Image-2.1 is the best open model;
  Ming and H3-Image are not on the board. Its image-edit board has Qwen-Image-2.1 first among open models at 1,363
  (gpuwerk, thehype.news).
- **Downloads** (Hugging Face, 30-day deltas, December): Ideogram 4.6 Dev 580k in two weeks (its CEO on
  r/StableDiffusion); Qwen-Image-2.1-Uncensored-Omni quantized 1.6M; Z-Image-Turbo-GGUF 1.2M; Krea2 Turbo diff LoRAs
  831k; Chroma-GGUF +469 %; Qwen-Image-Edit-Rapid-AIO +192 %; Lumina-Image-2.0 +94 % (aimodelscomparison.com).

| Model | Maker, released | Size | Why it is hyped | Licence |
|---|---|---|---|---|
| Ideogram 4.6 Dev | Ideogram, 2026-12-09 | 9.3B | The editing model: its Snapback step keeps untouched pixels through 15 chained edits; clean text, Cyrillic included. Complaints: plain text-to-image, censorship, LoRA training | commercial under $1M revenue |
| Ming-Image-0.2-Design | Ant Group inclusionAI, 2026-11-25 | 6B DiT, 17B VLM encoder path | Top open model on Artificial Analysis; posters, hero images, UI drafts; released without announcement. Validated at 80 GB BF16; community INT8 in ComfyUI | MIT |
| MiniMax H3-Image | MiniMax, 2026-11-03 | 33.1B, 6 steps | 16 MP natively (4–20 MP), edits with up to 16 references; topped HF trending in November. BF16 is 68.65 GB plus a 66.7 GB encoder | grants no rights in the US, EU, UK, South Korea |
| Qwen-Image-2.1 (Turbo 2026-10-09) | Alibaba Qwen, 2026-09-20 | 7.1B, Qwen3-VL 8B encoder | Best open model on LMArena for generation and editing; "still king" for identity consistency; 10 references, RGBA, 2K; an 8-step Turbo | Qwen Research, non-commercial |
| FLUX 3 Image Klein | Black Forest Labs, 2026-10-15 | 5.6B | Best quality on an 8 GB NVIDIA card (INT8); about 4 s per megapixel on an RTX 5090 (BFL citing NVIDIA); 10 references, 4K. FLUX 3.1 (2026-12-03) is hosted-only | Kommunity: commercial output free under $5M revenue |
| Z-Image Turbo, Z-Image Base | Alibaba Tongyi, 2025-11, 2026-01 | 6B, 8 steps | "The default pick" for 16 GB; the base the photoreal fine-tuners moved to (Moody Pro Mix ~207k downloads, Zenith 80k, CyberRealistic Z-Image Turbo 48k on Civitai) | Apache 2.0 |
| Anima (Turbo v1.2/v1.2b, SnapRef v3) | CircleStone Labs with Comfy Org, 2026-01; Turbo 2026-12-02 | 2B on Cosmos-Predict2-2B | The anime model: about 6 s at 1024² on an 8 GB card, LoRA training from 8 GB, SnapRef draws a character from one reference | model non-commercial; outputs may be sold |
| Krea 2, 2 Turbo | Krea, 2026-06 | 12.8B | Photoreal and text; FrameLab 7.96 of 10, behind H3-Image's 8.25 | gated, custom |
| FLUX.2 Klein 4B | Black Forest Labs, 2026-01 | 4B, 4 steps, ~13 GB | Last winter's "best for most people" and still the speed pick of several guides: 15–16 s per 1024² on an M6 Mac mini (teamday) | Apache 2.0 |
| MOSS-Image | OpenMOSS, 2026-10 | 5.1B | Layout by bounding box (7Bench mIoU 0.679) and dense text (Mean-6 96.3), by the maker's own report | Apache 2.0 |

Smaller buzz: P-Image-OSS (Pruna AI, November; an image model cut from MiniMax's H3 video model), SenseNova
U1.6-8B-MoT (SenseTime, November; an LLM that generates and edits images, Apache 2.0, 24 GB), Fibo 2.0 (Bria, October),
ERNIE-Image (Baidu, April; the first local model with usable Japanese, says note.com/hirorohi03), Lumina-Image-2.0 and
Chroma (Lodestone; a fine-tune base).

Fading or gone: Ollama removed image generation in v0.32.6 (2026-08-04) and LM Studio never had it, so ComfyUI is the
tool the guides assume. The SD 3.5 line ended in February 2026. SDXL, SD 1.5, Illustrious and NoobAI keep the largest
LoRA libraries and still fill the trending list, but no new base ships there.

For this machine: 62 GiB of shared memory fit every model above at int8, so compute is the limit, and the hyped models
with a published run on an Intel GPU are the small ones: Z-Image Turbo, Qwen-Image 2.1 Turbo, FLUX.2 Klein 4B, Krea 2
Turbo and MOSS-Image. I found no run of Ideogram 4.6 Dev, Ming-Image-0.2-Design or H3-Image on an Intel iGPU.

## The tools, and their Intel Arc path

| Tool | What it is | Intel Arc path | Verdict for this machine |
|---|---|---|---|
| stable-diffusion.cpp (leejet) | One C++ binary on ggml: `sd-cli`, an embedded web UI, an OpenAI-style `sd-server`; GGUF and safetensors | Vulkan prebuilt; SYCL as a self-build with oneAPI | The baseline: the only tool with a published Linux number for this GPU; the xpu-fast-ops rows below are several times faster on the same iGPU |
| OpenVINO GenAI, FastSD CPU | Intel's runtime: `Text2ImagePipeline` is C++ first and Python wraps it; FastSD CPU is a small GUI and API over it | OpenVINO `GPU` through oneDNN on Xe3; `NPU` for FLUX.2 Klein 4B | `openvino 2026.5.1` is installed with its C++ headers; `openvino-genai` is not; no B390 iGPU number published |
| SD.Next (vladmandic) | An A1111-style web UI on Diffusers | `--use-ipex` (autodetected) or `--use-openvino`; SDNQ attention for Intel | The only full web UI with an official Intel path |
| Intel AI Playground 3 | Intel's open-source desktop app: chat, image, video | OpenVINO, ComfyUI on PyTorch XPU and llama.cpp on Vulkan behind one UI | Windows and Ubuntu packages; the iGPU gets the reduced "Essentials" set; on Arch, build it |
| Forge Neo (Haoming02) | The A1111/Forge fork with the new models | Community builds only: Windows `.bat`, torch 2.14/2.15 XPU, tested on a B580 | Upstream is NVIDIA-only; on Linux you are on your own |
| ComfyUI with the Omni stack | ComfyUI plus `omni_xpu_kernel`, `ComfyUI-OmniXPU`, `comfy-kitchen-xpu`, `comfy-aimdo-xpu` | Native INT8 kernels, CUTE attention, DynamicVRAM | The widest model list; on Linux a source Docker build for `ptl-h`, no published acceptance results |
| xpu-fast-ops (chaster987) | Standalone CLIs for MOSS-Image 5B and Krea 2 12B on PyTorch XPU, and a drop-in INT8 ConvRot backend for ComfyUI's `comfy-kitchen`: own SYCL 2020 + oneDNN kernels, Triton-XPU SageAttention | torch 2.16.0+xpu, AOT for `ptl-h`; the only binary is a Windows `.pyd` | The best B390 numbers found (MOSS-Image 7.67 s at 1024²), on the torch version this machine has; on Linux a self-build with no build script |
| ComfyUI-GGUF-XPU (ggg233m's fork) | city96's GGUF loader for ComfyUI with its own SYCL dequant kernel (19 formats) ahead of Comfy Kitchen | torch XPU; three shipped `.pyd` chosen by GPU IP version | Dequant only, so the rest runs on torch XPU's bf16; no AOT build for Panther Lake (IP 30.0), and no Linux binary |
| nihui's ncnn engines | `zimage-ncnn-vulkan`, `qwenimage-ncnn-vulkan`, `h3image-ncnn-vulkan`: portable C++ binaries on ncnn, no Python; community ports of MOSS-Image, Fibo 2.0 and FLUX.3 Klein | Vulkan, every vendor; bf16 weights run as fp16 | The cheapest native run (AUR packages exist); no Intel timing published; no cooperative matrix in its matmuls on any vendor, and one Lunar Lake refused to start it |
| arcint-imggen (marfrit) | stable-diffusion.cpp's `sd-server` on ggml's OpenCL backend with a maintained Intel XMX kernel series | OpenCL through Intel's compute runtime, under `xe` | 2.14 s a step for Z-Image Turbo on an Arc Pro B60; built for B70 and B60 cards, untested on an iGPU |

What each supports, read on 2026-12-30:

- **stable-diffusion.cpp:** day-0 support for Qwen-Image-2.1, FLUX.3 Image Klein and MOSS-Image, day-1 for MiniMax-H3;
  also Z-Image, FLUX.1 and FLUX.2, Krea 2, Anima, Ideogram 4 and 4.6, Chroma, HiDream-O1, Wan and LTX video. The
  official Linux archives are CPU, Vulkan and ROCm; no SYCL build is published for any platform (localm's docs). In
  the AUR on 2026-12-30: `stable-diffusion.cpp-vulkan-git r972` and `stable-diffusion.cpp-git r919`; the two SYCL
  packages are orphaned at r256.
- **OpenVINO GenAI** (release notes): 2026.4 (2026-09-16) added FLUX.2 Klein, FLUX.2-Klein 4B on the NPU and an
  experimental ERNIE-Image-Turbo, shipped early releases of Qwen-Image and Z-Image-Turbo, and lists Xe3 iGPU
  optimizations; 2026.5 added Qwen-Image 2.1 with several input images and moved Z-Image-Turbo onto the GenAI pipeline.
  `OpenVINO/FLUX.2-klein-4B-fp16-ov` (2026-12-02) needs OpenVINO 2026.5.0 and Optimum Intel 2.3.0. **FastSD CPU**
  runs such models with `DEVICE=GPU`: FLUX.2 klein 4B ("tested on CPU and iGPU"), FLUX.3 Image Klein int4
  (2026-10-25), Fibo 2.0 Edit Turbo, Qwen-Image 2.1 DMD2, LCM SD1.5 and SDXL; its engine is inside Intel's OpenVINO AI
  Plugins for GIMP.
- **SD.Next:** torch 2.14.0+xpu and openvino 2026.4.0 in its changelog; Qwen-Image 2.1, Ming-0.2-Design, H3-Image,
  MOSS-Image, FLUX.3 Klein, Fibo 2.0, Anima, Illustrious and video; a Linux launcher and `webui.sh`. Its own comparison
  table lists no Intel backend for Fooocus, Forge, Forge Neo or SwarmUI, and only "external instructions" for InvokeAI.
- **Intel AI Playground 3** (v3.2.0 beta): SD1.5, SDXL, FLUX.1 schnell and Kontext, FLUX.2 Klein, Z-Image, ERNIE-Image;
  LTX and WAN video, "best on discrete GPUs or high-memory Core Ultra systems". The full "Studio" set wants an Arc card
  with 8 GB; "Essentials" is for Core Series 3 with 12 GB. Its Linux guide assumes Ubuntu 24.04 with Intel's OMIX or
  Level Zero from Intel's repository, and notes that PyTorch XPU covers Arc DG2 and the Core Ultra iGPUs of Meteor,
  Lunar and Panther Lake. It also notes that `intel_gpu_top` does not support `xe`, and reads the GPU clock from
  `/sys/class/drm/card0/device/tile0/gt0/freq0/cur_freq`.
- **Forge Neo:** Qwen-Image 2.1, Krea 2, Anima, Z-Image, MOSS-Image, FLUX.2 Klein, Wan 2.2. The Intel builds are the
  zh-TW one of DianNaoTou (2.34-DNT: `webui-user-intel-arc.bat`, torch 2.14.1+xpu, tested on an Arc B580 12 GB) and
  Xeno443's portable (torch 2.15 XPU, "experimental"); both record `DEVICE_LOST` on XPU with the largest models.
- **ComfyUI with the Omni stack:** Intel's `intel/llm-scaler`, directory `omni`: `omni_xpu_kernel` (SYCL and ESIMD
  kernels, oneDNN INT8 GEMM, CUTLASS-SYCL attention), `ComfyUI-OmniXPU`, and the XPU providers of `comfy-kitchen` and
  `comfy-aimdo`. The build targets are `bmg` (Battlemage) and `ptl-h` (Panther Lake H). The published Docker image
  `intel/llm-scaler-omni:0.2.0-b3` is for B-series only; for `ptl-h` the Python source is shared, but "the native
  wheel, the shared objects, the Docker image and the acceptance results are not" (comfy-kitchen-xpu). The build wants
  torch 2.13.x or 2.14.0+xpu, oneAPI 2026.0 with oneDNN 2026.0.0 and CUTLASS-SYCL; this machine has oneAPI 2026.3.
  The Windows stacks built on it, `wildersa/ComfyUI-Intel-Arc-XPU` and `XL233QAQ/ComfyUI-ARC-BMG-XPU-Turbo`, are
  PowerShell installers. The earlier `ComfyUI-AIMDO-XPU` of allanmeng is deprecated since August 2026 in its favour.
- **xpu-fast-ops:** created 2026-12-24 as `krea2-intel-xpu`, v0.5.0 on 2026-12-28, 26 commits, Apache-2.0, 5 stars.
  Its test platform is an Arc B390 with 32 GB on Windows 11, CPython 3.11, PyTorch 2.16.0+xpu and oneDNN 3.11.2: the
  only Intel project found that targets torch 2.16, the version on this machine. Standalone, MOSS-Image 5B
  (`generate_moss_xpu.py`: 42 layers of INT8 ConvRot at 5.41 GB, a streaming Qwen3.5-9B int8 text encoder, the FLUX.2
  small VAE, an optional DMD LoRA for 6 and 8 steps, and a Chebyshev "Spectrum" step forecast for the undistilled 25
  steps) and Krea 2 12B (`generate_krea2_b390.py`, `krea2_session.py` for a resident session; Qwen3-VL-4B text encoder;
  18 to 19 of 28 blocks resident on 32 GB). Both refuse to start without the native extension (`MOSSImageDiT` raises).
  In ComfyUI it is a `custom_nodes` plugin that registers the backend `xpu_krea2` in `comfy_kitchen.registry`, covers
  all five `input_act` modes (`none`, `gelu_tanh`, `swiglu`, `situ`, `rms_norm`), patches `supports_int8_compute()` and
  `TensorWiseINT8Layout.supports_fast_matmul()` only where they are not already True, and falls back to OmniXPU,
  Triton or eager; switches `XPU_FAST_OPS_ENABLE`, `_SCOPE`, `_BACKEND`, `_PATCH_COMFY_CORE`, `_SAGE_ATTN`,
  `_ONEDNN_DIR`, `_TILE_MLP` (the old `KREA2_XPU_*` names still work). It also trains a MOSS LoKr adapter (2.79 million
  parameters, the only LoRA-family training path found for XPU). Two issues, both closed, both filed by allanmeng, the
  author of the deprecated AIMDO stack. Its PR #443 to Comfy-Org/comfy-kitchen (zero-copy `weight.T` in eager
  `int8_linear`) is open since 2026-12-24. The companion `krea2-xe3-esimd` writes raw Xe3 ESIMD: `dpas.s8` at
  118.97 TOPS, one 12.9 s Krea 2 four-step at 1536×1024, "consistent sub-13-second runs remain a research target".
- **ComfyUI-GGUF-XPU (ggg233m):** a fork of `xiangyuT/ComfyUI-GGUF-XPU`, itself city96's; created 2026-12-07, 31
  commits ahead of its parent and 0 behind, Apache-2.0, 2 stars, no issues. It adds
  `xpu_dequant/gguf_dequant_xpu_*.pyd`, a SYCL kernel (1,005 lines of C++) that dequantizes in FP32 registers straight
  into bf16, fp16 or fp32, for 19 formats
  (Q2_K to Q6_K, Q4_0, Q4_1, Q5_0, Q5_1, Q8_0, BF16, IQ1_S, IQ2_XXS, IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S, IQ4_NL, IQ4_XS)
  where Comfy Kitchen takes 5. On XPU the routes are tried as: this kernel, Kitchen, Triton, PyTorch
  (`COMFYUI_GGUF_XPU_SYCL=0`, `COMFYUI_GGUF_BACKEND=auto|kitchen|xpu|eager|triton`, `COMFYUI_GGUF_DEBUG=1`). The
  build is chosen by the GPU's IP version as `ocloc ids` reports it: 12.55 loads `dg2`, 20.1 loads `bmg`, anything else
  the portable `spir64` build, which JIT-compiles in about 2.7 s on its first call and in 9 ms once
  `SYCL_CACHE_PERSISTENT=1` and `SYCL_CACHE_DIR` are set before `import torch`. Also new: an "Unload Text Encoder
  (GGUF)" node, a GGUF reference node for MiniMax H3 video, PyTorch kernels for MXFP4 and NVFP4, zh and en node
  names, and tests that check the SYCL kernel bit for bit against `gguf.quants.dequantize`; it needs `gguf>=0.19.0`.
  The build script is `build_xpu_dequant.bat` (icx-cl with MSVC), and `dequant.py` hardcodes the three `.pyd` names.
- **nihui's ncnn engines:** `zimage-ncnn-vulkan` (528 stars, release 20260626 with a Linux zip) runs Z-Image Turbo and
  Base with LanPaint inpainting and ControlNet; `qwenimage-ncnn-vulkan` (382 stars) runs Qwen-Image-2.1 text-to-image,
  editing with up to 10 references, RGBA output, the Turbo 8-step and 4-step LoRAs and ControlNet, in bf16 without
  quantization and with "2 GB VRAM, no CPU offload"; `h3image-ncnn-vulkan` (227 stars) runs MiniMax-H3-Image in 6 steps
  with weight streaming and VAE tiling. Each needs 16 GB RAM on Linux, loads ncnn-format weights from `nihui-szyl` on
  the Hub, and prints its GPU features at start. In the AUR: `zimage-ncnn-vulkan-git 20260212` and
  `qwenimage-ncnn-vulkan-bin 20261010-3`. On AMD and NVIDIA they beat sd.cpp on the same driver: Qwen-Image 4.17 s/it
  against 5.31 (and torch ROCm 6.12) on an RX 9060 XT; H3-Image 4.57 against 9.24 there, and 10.03 against 11.83 on an
  RTX 3060. On an RX 7600 (RDNA3) it is the other way round: 8.6 s a step at 512² and 41.7 s at 1024², 5 to 6× behind
  ggml's Vulkan (qwenimage-ncnn-vulkan issue #19), and on the Lunar Lake of fxmartin's bench `qwenimage-ncnn-vulkan`
  "fails to start (Vulkan budget)". Community ports on the same pattern: `Edwardssss/moss-ncnn-vulkan`,
  `SpasaevDonut/fibo2-ncnn-vulkan` and `HeiSir2014/flux3-ncnn-vulkan` (FLUX.3 Klein with a quantized GEMM).
- **arcint-imggen:** `sd-server` and `sd-cli` built against arcint's patched llama.cpp and ggml OpenCL backend, as a
  separate binary because sd.cpp builds ggml with another `GGML_MAX_NAME`. The patch series brings Intel kernels to a
  backend that is "tuned for Adreno" upstream: K-quants, i-quants, NVFP4 and MXFP4 on XMX DPAS, fused RoPE, Q8_0 on
  DPAS, an OpenCL 3D convolution for Qwen-Image, leaky ReLU for RealESRGAN. Its units pin `--conv-direct auto,vae=on`.
  On an Arc Pro B60, 24 GB: Z-Image Turbo Q8_0 at 1024², 8 steps, 2.14 s a step, 6.12 s VAE, about 23.4 s an image,
  42.6 dB against a CPU reference; RealESRGAN from 512² to 2048² in 27.9 s. Written for B70 and B60 cards under `xe`;
  nothing says whether its kernels see a Panther Lake iGPU.

## A native engine with no Python (read 2026-12-30 and 2027-01-01)

What an engine is written in matters less on this GPU than whether its matmuls reach the XMX matrix engines. The
B390's Vulkan vector path peaks at 5,080 GFLOPS FP32 (vkpeak fp32-vec4, the mean of four results on OpenBenchmarking;
an A770 16,302, a B580 9,333), while Intel rates its XMX at about 120 TOPS INT8, TechPowerUp lists 245.8 TOPS INT8 and
122.9 TFLOPS FP16 at the 2.5 GHz boost, and oneDNN has measured 104 to 107 TOPS on it (above). An engine gets there
through SYCL, oneDNN or Level Zero, through OpenVINO, through ggml's OpenCL backend with Intel kernels, or through
Vulkan cooperative matrix with tiles cut for Xe. Two B390 projects do the last of these for LLMs: synacktic's llama.cpp
branch `qwen4-b390-vulkan` and the Rust engine `lunaroute/lunatic-local` ("Intel Xe 8×16×16 XMX CoopMat tiles", Mesa
26.2.5 ANV) run Qwen4-35B-A3B with prefill above 1,300 tok/s and decode in the thirties. ncnn cannot: its
cooperative-matrix shaders are convolution kernels only (`src/layer/vulkan/shader/convolution*_cm.comp`), and its
`Gemm`, `InnerProduct`, `Matmul` and `Packing` layers use none, so its engines compute a DiT's matmuls as fp16 shader
arithmetic on every vendor. The banner's `fp16-cm` says only what the VAE could use: `8x8x16` on an Arrow Lake iGPU
(an AUR comment, Arch) and `fp16-cm=0  int8-cm=0  bf16-cm=0  fp8-cm=0` on the Windows iGPU of zimage-ncnn-vulkan
issue #31. ggml's Vulkan backend does report `KHR_coopmat` on the B390 (bigfox.me) and still measures 7.4 s a step
there; why is not known.

The Vulkan driver on this machine, from `vulkaninfo`: `shaderFloat16`, `shaderInt8`, 8-bit storage access,
`shaderIntegerDotProduct`, `shaderSubgroupRotate`, `timelineSemaphore`, `bufferDeviceAddress`, `scalarBlockLayout`;
`VK_KHR_cooperative_matrix` (compute stage; robust buffer access false), `VK_NV_cooperative_matrix2`,
`VK_KHR_shader_float16_int8`, `VK_KHR_shader_integer_dot_product`, `VK_KHR_16bit_storage`,
`VK_INTEL_shader_integer_functions2`, `VK_EXT_memory_budget`; subgroup sizes 16 to 32; 48 KB shared memory; a
storage-buffer range of 4 GiB minus 4 bytes; 256 B of push constants. Every fast path below is available here; which
of them are fast is the open question.

| Engine | Written in | GPU path | Models | State |
|---|---|---|---|---|
| nihui's ncnn engines | C++ on ncnn, portable Linux zips | Vulkan; fp16 and int8 shader paths; cooperative matrix in convolutions only | Z-Image, Qwen-Image 2.1, H3-Image; MOSS, Fibo 2.0, FLUX.3 Klein in ports | The cheapest native run; no Intel timing published; no XMX in its matmuls on any vendor, a device lost at 1024² on one Intel Arc iGPU that nihui answered "this error occurs on slow GPUs, try `-s 512,512`" (issue #31; 256² worked), and a refusal to start on one Lunar Lake (fxmartin) |
| stable-diffusion.cpp | C++ on ggml | Vulkan prebuilt; SYCL as a self-build; OpenCL for Adreno only, by its docs | SD to FLUX.3, Qwen-Image, Z-Image, H3, Wan | The 59.0 s baseline; its build guide calls SYCL FP32 "recommended for better performance in most cases"; `--conv-direct` untested here |
| arcint-imggen | C++: sd.cpp's `sd-server` on a patched ggml OpenCL | OpenCL on XMX DPAS | Z-Image Turbo, Qwen-Image 20B, FLUX.2 klein 4B, RealESRGAN | 2.14 s a step on an Arc Pro B60; the native road to XMX that exists today, for B-series cards |
| OpenVINO GenAI `Text2ImagePipeline` | C++; the Python API wraps it | OpenVINO GPU plugin, oneDNN on Xe3 | FLUX.2 Klein 4B, FLUX.3 Klein, Qwen-Image 2.1, Z-Image Turbo | The runtime with 562 C++ headers is installed, GenAI is not; no B390 number; the first compile takes 10 to 13 min for the big DiTs on a Meteor Lake iGPU (ovtool), cached after |
| libwaifu (ling0322) | Rust over the C++ runtime `flint`, own GLSL compute kernels | Vulkan 1.2; fp16 and fp8 packages | SDXL, Anima, Krea 2 Turbo, Qwen-Image 2.1 Turbo | "Has only been run on Linux so far"; no Intel number |
| TensorPencil (qskousen) | Zig, hand-written SPIR-V | `cpu`, `vulkan`, `zig-cuda`, `cuda`; an `intel` backend it "would like to eventually support" | Krea 2, Z-Image, Anima, MOSS, Qwen-Image 2.1, SD 1.5, SDXL, H3 | Alpha, 2 stars; the Vulkan backend "tested on an Intel Arc A310"; INT8 ConvRot at 2.34 s a step against 1.12 on CUDA (RTX 3090) |
| zml | Zig to MLIR | CUDA, ROCm, oneAPI, TPU, Trainium | LLMs; `briheet/zml_diffusion` runs Z-Image on CUDA | Not an image engine today |
| LocalMaxxer (LocalMaxxer) | Rust over `ash`, GLSL compute compiled at build; an Electron app in TypeScript | Vulkan 1.3: FP32 shader arithmetic with the 8-bit weights decoded to float; int8 dot and subgroup size control are requested, cooperative matrix is in no shader | Qwen-Image 2.1 Turbo, Z-Image Turbo, FLUX.2 klein; MiniMax H3 Turbo and Wan 2.2 5B Turbo for video | 1,616 stars in its first 17 days and 110 open issues and PRs; no image time published anywhere, none on Intel; its LLM loaders compute on discrete GPUs (a CPU-versus-iGPU race for general models since v0.4.0) and its image tab takes the first GPU it finds; not in the AUR |

Not options: the Rust `burn` ports of SD 1.4 and SDXL (2024); `candle` and `mistral.rs` (CPU, CUDA and Metal
backends, no Intel); `diffusion-rs`, `yasdig` and the other Rust wrappers over sd.cpp (as fast as it is); `ligma` (a
Rust studio over an isolated Python worker); the WebGPU ports (2023 and 2024); AmaFloat (images through a CUDA or HIP
PyTorch extension, its Vulkan backend being LLM decode, and a memory saver on a machine that has none to save). One
curiosity: Microsoft's WebNN developer preview runs Z-Image Turbo as a 1.7 GB INT4 model in Edge, and a guide says
Core Ultra Series 3 devices "work best with ONNX Runtime Web's WebGPU backend" (zimage.run; its "~5–15 seconds" is a
claim, not a measurement read).

## The Intel Arc optimizations that matter

- **Stock ComfyUI hardcodes `supports_int8_compute()` to False on XPU** (`comfy/model_management.py`, quoted by
  XL233QAQ), so int8 weights are dequantized to bf16 on every pass. The Omni kernels restore native INT8: one patch to
  ComfyUI 0.39 moved an Arc Pro B70 from 18.85 to 10.63 s on Qwen-Image 2.1 int8 at 1280×720, 25 steps
  (lygsam75-buddy). Their wheels are built per Torch minor (2.13, 2.14, 2.15); this machine's system
  `python-pytorch-opt-xpu` is 2.16, so each tool needs its own venv. xpu-fast-ops restores the same flag without Omni
  and targets torch 2.16 (below).
- **Vulkan on the B390** reports `uma: 1`, `fp16: 1`, `bf16: 0`, `warp size: 32` and `KHR_coopmat` (bigfox.me,
  Windows). Two flags are mandatory in sd.cpp there: `--vae-tiling`, without which the VAE decode of a 1024² image took
  541 s instead of 16 s (the device's 48 KB shared-memory limit defeats the pinned buffer), and `--eager-load`. One
  `sd-cli` at a time per card: a second one wedges the `xe` driver (Frosty40).
- **SYCL in sd.cpp:** `-DSD_SYCL=ON` with icx and icpx, optionally `GGML_SYCL_F16=ON`. At 1024² it needs
  `--vae-tiling` too, because the SYCL VAE's im2col overflows int32 (Frosty40). On a Lunar Lake iGPU the SYCL build
  failed at block 0 on its free-memory report while Vulkan ran (fxmartin).
- **Vulkan stays far from the XMX peak.** On an Arc Pro B70 the best Vulkan attention kernel reached 18 TFLOPS against
  oneDNN's ~95 with 256-GRF SYCL kernels (horvay), and StorageReview's profiling puts the B390's cost in the VAE decode
  of "this specific Vulkan backend build". torch XPU with oneDNN reaches the peak on the B390 (next bullet); OpenVINO
  is the other path built for Xe3, and nobody has published it on this GPU.
- **`xe` limits, from horvay's B70 work:** the job timeout is 5 s by default and 10 s at most through sysfs as root, and
  longer dispatches die with "device lost"; a 4 GiB Vulkan storage-buffer limit makes the scheduler run some layers on
  the CPU. Both are worth remembering before a long dispatch is blamed on the model.
- **Memory accounting:** sd.cpp keeps its weights in `Vulkan_Host` buffers, driver allocations that do not appear in
  the process RSS (fxmartin), and on a UMA iGPU the Vulkan budget is carved out of system RAM. `gpu-mem-status`, not
  RSS, is the measure here.
- **INT8 ConvRot on torch XPU reaches the XMX peak on the B390** without the Omni stack (xpu-fast-ops, Windows): its
  oneDNN `s8→bf16` GEMMs with a cached `dnnl::stream` run at 104–107 TOPS, 87–89% of the 120 TOPS the author takes as
  the B390's INT8 peak; its Triton-XPU per-block INT8 SageAttention (Xe2/Xe3 2D block loads, `grf_mode="256"`) runs
  44–50.4 TFLOPS, 1.56–1.88× oneDNN's BF16 SDPA at M=4096–6232, with a guard that keeps the one outlier block (Krea 2's
  block 0, QK-Norm max 52.84) in BF16 (latent cos 0.999318, PSNR 34.74 dB); its fused SYCL QK-Norm, RoPE and quantize
  kernels are 1.67–1.74× BF16, and the 28-block linear, norm and SwiGLU stack is 1.86–2.18× PyTorch XPU BF16. So the
  18 TFLOPS horvay measured on Vulkan is the Vulkan backend's gap, not the GPU's.
- **The VAE is not slow on torch XPU.** On the author's 32 GB Windows B390 the Qwen-Image 2D VAE decodes 1536×1024 in
  851.8 ms with stock PyTorch XPU and 535.6 ms with xpu-fast-ops' bit-exact SYCL RMSNorm+SiLU; MOSS's FLUX.2 small VAE
  in `channels_last` BF16 decodes 1024² in 0.53–0.56 s and 1536×1024 in 0.85–1.07 s. Against sd.cpp Vulkan's 16 s
  tiled and 541 s untiled at 1024² (bigfox.me), the VAE bottleneck the sd.cpp runs saw belongs to that backend's VAE.
  Nobody has timed a VAE on this machine.
- **comfy-kitchen's eager `int8_linear` copies the whole weight matrix on every forward** (`weight.T.contiguous()`,
  about 13.5 GB/step on Krea 2 12B) and turns the TN layout into NN; on torch XPU `torch._int_mm` takes the zero-copy
  view (oneDNN `format_tag::ba`), and the fix is PR #443, open (xpu-fast-ops). On NVIDIA it is a 4.12× GEMM gain on a
  Tesla T4.
- **GGUF dequant on XPU:** the fork's SYCL kernel took 2.61 ms against 8.66 ms for the PyTorch fallback on an A770
  (Q8_0, a 5376×28672 tensor), bit-identical. The builds bind to the torch ABI they were compiled with, which "has
  proven wider than the version number suggests" (one built for 2.15.0 ran on 2.13.0); one that fails to load falls back
  to SPIR-V and then PyTorch at the cost of startup time only, and one built for another architecture loads and
  JIT-compiles its embedded SPIR-V on the first call. Tensors of 16M elements or more that live on the CPU (token
  embeddings) are dequantized through the GPU. The fork's Triton route (from xiangyuT: "about 11× over PyTorch" for
  Q4_0) is disabled on Windows and exists on Linux only if `triton` imports.
- **Windows-only gains in xpu-fast-ops' loader:** `FastPinnedSafetensorsReader` reads into one pinned 104 MB buffer and
  copies with `non_blocking=True` (0.82 → 52.5 GB/s host to GPU) against Windows WDDM cold-mmap stalls; whether Linux's
  `xe` mmap path stalls the same way is unknown. Its `Krea2UMAEngine` keeps 18 to 19 of 28 blocks resident on 32 GB and
  streams the rest in the background, which costs little (sampling 25.86 s against 25.23 s with all 28 resident) and
  which this machine's 62 GiB would not need.
- **Direct convolution instead of im2col:** both VAE failures recorded on the B390 (the 48 KB shared-memory limit that
  defeats the pinned buffer, the SYCL int32 overflow) are im2col problems, and sd.cpp can skip im2col:
  `--conv-direct on|off|auto`, set per module (`--conv-direct auto,vae=on`). `auto` is the default; on Vulkan it
  benchmarks direct convolution against im2col on two small shapes and needs a 5% win, a failed probe defaults to
  `off`, and the other backends default to `off` (its backend guide). arcint pins `auto,vae=on` for 6.33 s against
  15.41 s on a 1024² VAE, saving 3.8 GiB. None of the three B390 sd.cpp runs above says whether it was on.
- **A long dispatch dies on a slow GPU, on every API:** nihui's answer to a device lost on an Intel Arc iGPU was "this
  error occurs on slow GPUs" (the native section); it is the same limit as the `xe` job timeout. An engine that sends
  one layer per dispatch is safer on this iGPU than one that sends one step.
- **OpenVINO compiles a model once per device:** 10.6 min for SD 3.5 and 12.7 min for FLUX.2 klein on a Meteor Lake
  iGPU, 1 to 3 min for smaller models, then 11 to 21 s warm loads (ovtool); the cache lives in the model folder, so
  the first run of any OpenVINO engine is not a timing run.

## Measured on Intel Arc (other people's runs)

The B390 iGPU:

| Where, when | Machine | Run | Result |
|---|---|---|---|
| omacom/omarchy-local-ai, 2026-11-27 | Dell XPS 16, Core Ultra X7 358H, 32 GB, Linux 7.3.6 | sd.cpp Vulkan in a container, Z-Image Turbo, 1024², 8 steps | 59.0 s per image (first 69.1 s), peak 14.5 GiB on the GPU; the same recipe: 27.5 s on an Arc B580, 21 s on an RX 9060 XT |
| bigfox.me, undated | HONOR MagicBook, X7 358H, 31.5 GB, Windows 11 | sd.cpp Vulkan, Qwen-Image-2.1-Turbo Q4_K, 1024², 8 steps | 136.5 s with `--vae-tiling`; 656.7 s without |
| StorageReview, 2026-11-09 | Dell Pro 5 Micro, Core Ultra 7 366H (the 4-Xe3-core B390), 64 GB, Windows | sd.cpp Vulkan | FLUX.2 klein 4B 0.84 images a minute, Z-Image Turbo 0.36, Qwen-Image 20B 0.06; the 12-Xe3-core NUC 16 Pro was slower on all three |
| fxmartin, undated | XPS 13, Lunar Lake (Arc 140V), 30 GB, Linux | Qwen-Image 2.1 Q4_K, 1024², 40 steps | sd.cpp Vulkan 2,704 s; sd.cpp SYCL failed at block 0; diffusers on XPU not run |
| chaster987/xpu-fast-ops v0.5.0, 2026-12-28 | Arc B390 (Xe3), 32 GB, Windows 11, torch 2.16.0+xpu, oneDNN 3.11.2 | MOSS-Image 5B int8_convrot, DMD LoRA 0.7, CFG 1, own SYCL and oneDNN kernels | 1024²: 7.67 s at 6 steps (7.13 s denoise, 0.54 s VAE), 8.93 s at 7; 1536×1024: 9.34 s at 4 steps, 13.58 s at 6, 16.96 s at 8; undistilled 25 steps at CFG 3: 55.37 s in BF16, 29.66 s with Spectrum-25 Turbo. Loading, text encoding and the PNG save excluded; 5.08 GiB on the GPU |
| same | same | Krea 2 12B int8 ConvRot, 1536×1024 | 6 steps: 48.29 s from process start to PNG, 27.04 s warm (25.86 s of it sampling), 18 to 19 of 28 blocks resident, 8.4–8.8 GiB on the GPU; 4 steps: 15.37 s best, 16.46 s as an ABBA average (3.28 s/it) |
| same | same | MOSS LoKr training, 512², BF16, factor 12, 10 steps | 6.05 GiB peak XPU allocation; 14.04 s for the first step, 5.46 s/step after |
| Arc B390, 16 GB, Windows 11 (XL233QAQ) | same | ComfyUI 0.45.3 and ComfyUI-ARC-BMG-XPU-Turbo, torch 2.13.0+xpu: Qwen-Image 2.1 int8, 12 steps | 10.9 s at 0.5 MP, 24.3 s at 1 MP, 60 s at 2 MP; stock ComfyUI 42–47 s, 66–71 s, out of memory |
| bigfox.me on juejin.cn, 2026-11-25 | the HONOR MagicBook above, Windows 11 | ComfyUI 0.46.0 on torch 2.9.0+xpu, no IPEX: Qwen-Image-2.1-Turbo Q4_K GGUF, int8 text encoder, 1024², 8 steps | 74.8–77.3 s an image (53.3 s with the models cached); 31.4 GB at peak against 14.88 GB for his sd.cpp run |
| omacom/omarchy-local-ai, 2026-11-27 | the XPS 16 above | sd.cpp Vulkan in a container, FLUX.2 Klein 4B Q8_0, 1024², 4 steps | 23.59 s per image (first 26.89 s), peak 11.6 GiB; the same recipe 33.57 s on an Arc 140V, 9.18 s on an Arc B580 |
| same, 2026-12-26 | same | sd.cpp Vulkan, Real-ESRGAN x4, 512² to 2048² | 5.33 s, peak 1.8 GiB |
| xgirls/MOSS-Image-SFT-HaDeS-Intel-GGUF, 2026-11-19 | Arc B390, Windows 11, driver 32.0.101.9033 | sd.cpp 532d2c1, MOSS-Image SFT with HaDeS, Q3_K, 4 steps | 512²: 4.57 s a repeat image (8.00 s the first); 384×384: 2.55 s (6.47 s); the standard profile 7.11 s at 512²; 5.9–7.9 GB on Vulkan, none in host memory |
| OpenBenchmarking, read 2026-12-30 | Arc B390, four results | vkpeak fp32-vec4 (the Vulkan vector peak; no image model) | 5,080 GFLOPS mean |

The xpu-fast-ops rows time another model, precision and scope than the sd.cpp rows (INT8 against Q4_K GGUF, denoise
and VAE only), so they give no like-for-like ratio; per step, MOSS-Image takes 1.19 s against at most 7.4 s for
Z-Image Turbo on the same iGPU. The one like-for-like pair on this GPU is bigfox's: the same laptop, model, size and
steps in 131–136 s on sd.cpp Vulkan and about 75 s on stock ComfyUI over torch XPU. That, and PyTorch's validation of
Panther Lake for torch 2.16 (the trackers section), is why the next steps below put torch XPU second. For scale on other
Intel iGPUs, through ComfyUI (Python): Z-Image Turbo bf16 54 to 60 s an image, 6.1 to 6.75 s/it, on an Arc 140V (ZOL);
0.88 s/it with an int8 SDNQ quant on an Arc A770 under Linux (Disty0 on r/StableDiffusion); about 23 s at FP8 is an
estimate for the 140V, not a run (doesitrun.ai).

Discrete Arc, for scale:

| Card | Stack | Result |
|---|---|---|
| Arc Pro B70, 32 GB, Windows | ComfyUI and the kernels of wildersa, torch 2.13.0+xpu | Z-Image Turbo bf16 1024², 8 steps: 5.19–5.27 s warm, 33.41 s cold; Qwen-Image 2.1 int8 1024², 25 steps: 11.4–12.6 s warm |
| Arc Pro B50, 16 GB, Linux | ComfyUI 0.39.0, torch 2.14.0+xpu, Omni `XPU_TARGET=bmg`, Docker, 2026-10-18 (mkhomutskyi) | Z-Image Turbo FP8 1024²: 15.20 s, 13.47 GiB; Z-Image BF16 at 28 steps: 96.74 s |
| Arc B580, 12 GB, Ubuntu 26.04, kernel 7.0, Docker (davetha) | ComfyUI, torch XPU from the xpu wheel index, Krea 2 Turbo Q4, all weights resident | 1.27 s/it, about 13 s an image; a 4096² fp16 torch matmul at 83.1 TFLOPS, 72 % of the card's XMX peak |
| Arc A770, 16 GB, Windows | ComfyUI 0.44.2, torch 2.15.0+xpu, Blackwood416's DG2 kernels | Z-Image Turbo 1024², 8 steps: 10.09 s hot |
| Arc A770, 16 GB, OS not stated | ComfyUI-GGUF-XPU (ggg233m), SYCL dequant kernel | Q8_0 over a 5376×28672 tensor: 2.61 ms against 8.66 ms for the PyTorch fallback; the dg2 build starts in about 9 ms |
| Arc Pro B60, 24 GB, Linux, `xe` | arcint-imggen: sd.cpp's `sd-server` on ggml OpenCL with arcint's Intel XMX kernels, `--conv-direct auto,vae=on` | Z-Image Turbo Q8_0 1024², 8 steps: 2.14 s a step, 6.12 s VAE, about 23.4 s an image, 13,373 MiB peak; the VAE 6.33 s with direct convolution against 15.41 s with im2col |

## What the trackers and the boards say (read 2027-01-01)

The issue trackers and pull requests of each project, AUR comments and PKGBUILDs, Reddit (through search snippets only:
reddit.com refuses direct fetches), juejin, Phoronix, the PyTorch and OpenVINO docs, allanmeng's guide and Intel's
WebNN blog. What they changed:

- **torch XPU is validated on Panther Lake, and beats sd.cpp 1.8× on this GPU even from stock ComfyUI.** PyTorch's
  "Getting Started on Intel GPU" page for 2.16 (updated 2026-12-07) lists "Intel Core Ultra Mobile Processors (Series 3)
  with Intel Arc Graphics (CodeName: Panther Lake)" for Windows 11 and Ubuntu 26.04. bigfox's follow-up is in the table
  above. In torch 2.16 `get_xpu_arch()` knows only Battlemage's device IDs, so on the B390 it answers `XPUArch.Unknown`;
  PR #206174 (merged 2026-11-23) teaches it Lunar Lake, Panther Lake and Nova Lake, so that NVFP4 `_scaled_mm` is tested
  there and two inductor gates that used `Xe2_Or_Later` as a stand-in for "has a flash-attention kernel" and "CUTLASS
  can target it" get their own checks. Eager mode does not consult it. torch 2.16 has `torch.xpu.mem_get_info()`, which
  ComfyUI PR #15487 (open since 2026-08-11) wants to use: today's XPU path estimates free memory as
  `total_memory - mem_reserved` and overestimates on a B580, hanging KSampler at 0 %. The oneDNN 3.15 upgrade is PR
  #211900 (open, 2026-12-30). A B390 owner's Docker log (YanWenKun #189, 2026-06) shows
  `Device: xpu:0 Intel(R) Arc(TM) B390 GPU` on Ubuntu 26.04 with torch 2.11, after segfaults that a kernel and a ComfyUI
  update fixed. davetha's B580 recipe (Ubuntu 26.04, kernel 7.0, `xe`) found `torch.xpu` aborting at the first dispatch
  until the compute runtime matched the kernel, which a rolling distribution keeps in step; forcing torch onto OpenCL
  (`ONEAPI_DEVICE_SELECTOR=opencl:gpu`) does not work, as its XPU layer accepts Level Zero devices only. On r/IntelArc a
  B390 user reports Krea 2 "runs fairly well" in Comfy Desktop, which he says has built-in Arc support, with no number.
  ComfyUI #14515 (June 2026) fixed a segfault in city96's GGUF Q6_K dequant on XPU.
- **The XPU community stacks are Windows binaries, and none of them carries Panther Lake.** allanmeng's guide
  (version 20261227) rebuilt the Omni set for torch 2.16.0+xpu and ComfyUI 0.50.0 on Python 3.13 in two lines, `bmg`
  and `dg2`: on a B580, Krea 2 GGUF Q4_0 goes from 4.00 to 2.50 s/it with kernel, kitchen provider and OmniXPU. Its
  torch 2.16 notes apply here too: `torch.jit.script` and `interface` are gone, so old custom nodes need `timm ≥ 1.0.32`
  or a shim; `torch._native` looks for a C compiler at the first `aten::bmm` (`TORCH_DISABLE_NATIVE_JIT=1` without
  one); `pyzes` must not be installed. The one `ptl-h` kernel found is in a fork of the SeedVR2 upscaler
  (a86582751): a Windows cp313 wheel for torch 2.12, with the rule that "Panther Lake / Arc B390/B370 style integrated
  GPUs should use `ptl_h`, not `bmg`", `OMNIXPU_NORM=0` because the RMSNorm kernel crashed in Z-Image tests, and
  `torch.compile` slower than eager on that workflow. A forum overview dated 2026-12-25 (lcz.me, compiled with AI
  agents, so a pointer rather than a source) records IPEX end of life, ipex-llm archived on 2026-01-28, DirectML
  removed from ComfyUI 0.46.0, and XPU outside the defaults for async offload and DynamicVRAM, which on Intel needs
  `--enable-dynamic-vram`.
- **OpenVINO GenAI has no image number on the B390, and a warning from its LLM side.** Phoronix (2026-03-03, compute
  runtime 26.05, kernel 6.19, GenAI on GPU) found the B390 behind Lunar Lake on every LLM tested, "a driver/software
  bug or other anomaly", while it led the other OpenVINO and oneAPI tests. GenAI 2026.4's "Xe3 integrated graphics
  optimizations" are for Gemma 4 on long contexts (release notes), and Intel measures its GenAI pull requests on an
  "Arc B390 iGPU" (#5293: 1.02–1.42× there). GenAI's supported-models table gives the new DiTs text-to-image and
  image-to-image, no inpainting, and LoRA for all but Qwen-Image-2.1. openvino #41463 (open, 2026-12-22): on a Windows
  B390 iGPU the driver compresses large buffers, and long LLM sessions corrupt their KV cache unless device memory is
  allocated uncompressed. vla.cpp ran the OpenVINO GPU and NPU plugins on a 62 GiB B390 under Linux in December
  (2026.4.0, oneAPI 2026.1), so the toolchain works on this chip; the same page records ggml-SYCL there on the OpenCL
  adapter (`UR_ADAPTERS_FORCE_LOAD=.../libur_adapter_opencl.so.0`), the Level Zero adapter crashing with compute
  runtime 26.22 and loader 1.16.1.
- **ncnn's cooperative matrix is for convolutions only**, which corrects the native section: all its `_cm` shaders
  are `convolution*` kernels, and `gemm.cpp`, `innerproduct.cpp`, `matmul.cpp` and `packing.cpp` use none. On Arrow
  Lake the banner reads `fp16-cm=8x8x16 int8-cm=8x8x32 bf16-cm=8x8x16 fp8-cm=0` (tocer's AUR comment on Arch,
  2026-02-12); on the Windows iGPU of issue #31, zero. The rest of qwenimage-ncnn-vulkan's issues are allocation
  failures on other GPUs: a 24 GB card that needs weights forced into host memory (#24), an RX 9070 XT (#25), a 2 GB
  MX450 (#23), and an AMD 780M iGPU where the day-0 release never produced a PNG (#4).
- **sd.cpp fixed the iGPU VAE path in December.** Issue #2700 (2026-12-23): on a Vulkan device limited to 4 GiB a
  buffer, im2col above the limit "moves part of the VAE decode to the CPU at 1024x1024"; #2703 (merged 2026-12-23)
  prefers direct convolution and otherwise falls back to strips of output rows; #2717 (merged 2026-12-25) compares
  the direct-convolution probe by NMSE, because without coopmat the probe "refused correct output" and left `auto` at
  `off`. Earlier: #2124 (2026-10-10) for Vulkan iGPUs reporting `free > total`, and #2294 (2026-11-08), which stopped
  the CPU fallback by allocation chunk size. The AUR package's last build is the master of 2026-10-16 (`68285df`, "add
  moss-image support"), so it has `--conv-direct` (the flag dates from June 2026 as `--vae-conv-direct`, #1673) and
  none of the December fixes; a local `makepkg` builds HEAD. omacom's recipes use Q8_0 for the DiT and the text
  encoder, and `--vae-tiling --vae-tile-size 512`, because "on an Arc B390 a whole 1024x1024 image takes 16 s, as its
  buffer can't be pinned, and tiles 6 s". On r/StableDiffusion a PSA that sd.cpp's Z-Image is "up to 2x faster than
  the comfyui implementation on some cards".
- **arcint-imggen:** nothing on an iGPU in its seven issues (B60 and B70 cards). #11 documents a rootless Linux build
  on Ubuntu 26.04 and `xe` with vendored OpenCL headers and `-DGGML_OPENCL_USE_ADRENO_KERNELS=OFF`.
- **LocalMaxxer is a Rust and Vulkan LLM app with an image tab, 17 days old and unmeasured on images.** v0.4.0
  (2026-12-30) says "Intel graphics cards work now, next to NVIDIA, AMD and Apple Silicon"; in the source (`hw/mod.rs`,
  `runtime.rs`, read 2027-01-01) that is `built_in()`, which races the CPU against the integrated GPU when a general
  model first loads and keeps the winner in a `.place` note, while the Turbo models still ask `compute_gpu()`, discrete
  or macOS only. The image tab (`main.rs`) uses `primary_gpu()`, the discrete card or else the first device, so on a
  machine with no other GPU it hands the DiT to the iGPU; `Gpu::new` then refuses every vendor but NVIDIA and AMD ("The
  driver of this graphics card is too old for LocalMaxxer") unless the device can pin a 32-lane subgroup or
  `LMX_STRANGE` is set. PR #41 (RodionD, open since 2026-12-28, 11 comments) would make iGPUs compute devices when they
  have int8 dot or cooperative matrix, 4 GiB usable and 15 GiB of RAM (`LMX_IGPU=0|1`), with a fork build
  `v0.4.0-igpu.4`: on a Radeon 860M Qwen4-35B-A3B goes from 4.6 tok/s on the stock app to 14.6 to 29.3 with the branch,
  a Radeon 610M owner finds it "excruciating", and nobody reports Intel: issue #20, "Support for intel" (2026-12-27),
  has no answer. The DiT matmul is `shaders/mm.comp`, 64 by 64 tiles of FP32 over shared memory with the weights
  decoded from 8-bit; in all 270 engine sources cooperative matrix occurs only as a flag name in `hw/gpu.rs`, none of
  the 186 shaders uses fp16 types, and `coop_matrix_usable()` answers false for any vendor but NVIDIA and AMD, whatever
  the driver reports. Files
  (`app/src/main/downloads.ts`): `unsloth/Qwen-Image-2.1-Turbo-GGUF` at Q4 (4.2 GB, "made for 8 GB graphics cards") or
  Q8 (7.6 GB, "for 12 GB graphics cards"), `unsloth/Qwen3-VL-8B-Instruct-GGUF` at Q4 (5.0 GB) as the prompt reader and
  the VAE of `unsloth/Qwen-Image-2.1-FP8` (676 MB), 1024² in 8 steps; `pics.rs` knows two more layouts by tensor name,
  Z-Image Turbo's (`cap_embedder`, `noise_refiner`; 8 steps) and FLUX.2 klein's (`double_stream_modulation_img`,
  `single_blocks`, no `guidance_in`; 4 steps), both over `Qwen/Qwen3-4B-GGUF` Q4_K_M (2.5 GB). The README, the releases
  and the issues time LLMs only. Linux ships as a 132 MB Electron bundle (`LocalMaxxer-linux-x64.tar.gz`, or
  `install.sh` piped into `sh`, into `~/.local/share`); from source it needs Rust, Node and glslang (`LMX_GLSLANG`); no
  AUR package; a GUI only (headless is issue #105, a CLI is PR #64), so it ignores `engine-running`.
- **AmaFloat saves memory on CUDA and HIP cards, nothing else.** `amafloat-torch` needs "a CUDA build, or a ROCm build
  for AMD GPUs (experimental)" of PyTorch (`docs/diffusion.md`; its page on the ComfyUI registry says "NVIDIA GPUs"),
  and in #45 (open, 17 comments) the maintainer chose "HIP rather than Vulkan here". Its figures are SANA 600M (1124 to
  835 MiB of denoiser weights, +2.2 % a step) and Wan2.1 1.3B in ComfyUI (3370 to 2474 MiB peak, +2.4 %) on an RTX
  3050 4 GB; a community MOSS-Image conversion is 7.00 GB against 10.16 GB. Intel appears once, in the LLM Vulkan
  section: an Intel UHD (Tiger Lake) "runs correctly" at 0.2 tok/s on Gemma 4 E2B, and the Huffman GEMV there runs
  "~10× slower than BF16 due to SIMD32 register spills (333 spills)"; cooperative-matrix GEMM is on its roadmap for
  Vulkan prefill. The author's r/StableDiffusion post "I tried compressing diffusion models without quantization" was
  read as a search snippet.
- **What else the boards suggest:** the browser, since Intel's Web Platform Engineering validated Z-Image Turbo as an
  INT4 `MatMulNBits` model "on Intel Core Ultra Series 3 (Panther Lake) AI PC devices, where the WebGPU backend
  delivers its strongest results" (WebNN blog, 2026-04-16; a demo under `microsoft.github.io/webnn-developer-preview`,
  no figure by device in the post); the NPU for SD 1.5 (smbaker: U-Net on the NPU of a NUC 16 Pro, text encoder and
  VAE on the CPU); mains power (bigfox: on battery it clocks down 8×; a summary of his first post says 5 to 18 minutes
  an image unplugged); more RAM for Wan 2.2 (r/StableDiffusion). Not found in any of them: an OpenVINO GenAI image run
  on a B390, an ncnn timing on Intel, a torch 2.16 image run on a B390 under Linux, a Linux build of any XPU kernel
  for `ptl-h`, or any LocalMaxxer image time, on Intel or anywhere else.

## On this machine (read 2026-12-30 and 2027-01-01)

From `pacman -Q`: `openvino 2026.5.1` with `openvino-intel-gpu-plugin` and `openvino-intel-npu-plugin`,
`python-openvino`, `onednn-sycl-bin 3.15`, oneAPI 2026.3 (`intel-oneapi-dpcpp-cpp`, `-mkl`, `-mkl-sycl`, `-tbb`),
`level-zero-loader 1.34.0`, `intel-compute-runtime 26.44.40734`, `vulkan-intel` and `vulkan-tools` (Mesa 26.3.3),
`ggml-openvino 1.3.0`, `python-pytorch-opt-xpu 2.16.0`. `/opt/intel/oneapi` holds `compiler`, `mkl`, `tbb`, `tcm`,
`umf` and `setvars.sh`. `clinfo` is at `/usr/bin/clinfo`; `sycl-ls` is not on the path outside `setvars.sh`.

From `vulkaninfo --summary`: `deviceName = Intel(R) Arc(tm) B390 (PTL)`, `PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU`,
`driverName = Intel open-source Mesa driver`, `driverInfo = Mesa 26.3.3-arch3.1`, `apiVersion = 1.4.363`.

Also from `vulkaninfo` on 2027-01-01, still a device query with no GPU work: `minSubgroupSize = 16`,
`maxSubgroupSize = 32`, a required subgroup size for three stages, `subgroupSizeControl` and `computeFullSubgroups`
true, one memory heap of 46.68 GiB with a 42.01 GiB budget and `usage` 0. So the 32-lane subgroup pin that LocalMaxxer
looks for exists here, which leaves its vendor refusal unfired, and `integerDotProduct4x8BitPackedSignedAccelerated` is
true (8-bit signed alone false), which is what its PR #41's `int8_dot_accel` reads: the B390 would pass that gate, and
it cannot pass `coop_matrix_usable()`.

Read offline the same day: `python 3.14.10`; `icx` and `icpx` at `/opt/intel/oneapi/compiler/latest/bin/` (`ocloc` is
not there; `/usr/bin/ocloc` comes from `intel-compute-runtime`). `ocloc ids ptl-h` answers `30.0.4`, `bmg` `20.1.0` and
`dg2` `12.55.8`: the strings ComfyUI-GGUF-XPU keys its kernels on, so on this GPU the fork would load its portable
`spir64` build. torch 2.16.0 is the version xpu-fast-ops targets. An engine (`b70-decode`, 34.2 GiB `GPUActive`) was
running throughout, so nothing was read through torch: its own report of the IP version
(`torch.xpu.get_device_properties(0).version`) is still unread.

From `vulkaninfo`, a device query with no GPU work: the features and extensions listed in "A native engine with no
Python". From `pacman -Ql openvino`: 562 headers under `/usr/include/openvino/` and `/usr/lib/libopenvino.so.2026.5.1`,
so the C++ runtime is here. `ocl-icd 2.3.5` is installed, `opencl-headers` is not, and neither is ncnn. In the AUR:
`openvino-genai-bin 2026.3.1.0-1`, older than the installed runtime and so not usable beside it as it stands.

Not installed: `openvino-genai`, Optimum Intel and FastSD CPU; ComfyUI (`aur/comfyui 0.48.0` exists), `triton` or
`triton-xpu`, `python-gguf`, `python-safetensors`; stable-diffusion.cpp. `paru` is at `/usr/bin/paru`. Free on `/home`:
520 GB of 821 GB. No image model is on disk: `~/local/models` holds the LLM packs of `models.md` only.

Read offline on 2027-01-01, file reads only, nothing sent to the GPU: `torch/version.py` says `xpu = '20260300'` and
`xpu_ops_commit = 67fe92aa`, so the Arch torch 2.16.0 was built with oneAPI 2026.3, where Intel's own 2.16 wheel
carries 2026.2 (allanmeng's guide expects `torch.version.xpu` to read 20260200). `libsycl.so.9` resolves to
`/opt/intel/oneapi/compiler/2026.3/lib/`, the runtime of `intel-oneapi-compiler-dpcpp-cpp-runtime-libs 2026.3.0_625`:
the oneAPI of this machine's `icpx`, so a kernel built here meets the runtime torch loads. `torch/xpu/_utils.py` maps
no device ID but Battlemage's (`0xE202` to `0xE223`), and `_inductor/codegen/xpu/xpu_env.py` maps only PVC and BMG for
SYCL-TLA. The device names in `libtorch_xpu.so` (`strings`) are `lnl` 42 times, `bmg` 32, `pvc` 30, `xe2` 25, `mtl`
24, `dg2` 23, `xe3` 20 and `ptl-h` once; `libtorch-xpu-ops-sycltla.so` has `lnl` and `bmg` once each. `pyzes`,
`python-gguf`, `python-safetensors`, `triton`, `timm` and `optimum-intel` are not installed.

## Next steps (none started)

1. **sd.cpp on Vulkan, from master**, the smallest complete run and the baseline: one binary and omacom's 10.42 GiB of
   files (`leejet/Z-Image-Turbo-GGUF` `z_image_turbo-Q8_0.gguf`; `unsloth/Qwen3-4B-Instruct-2507-GGUF` Q8_0 as the text
   encoder; the FLUX VAE `ae.safetensors` of `Comfy-Org/Z-Image-Turbo`), or the same repo's `flux-2-klein-4B-Q8_0.gguf`
   with `Qwen3-4B-Q8_0.gguf` and `flux2-vae.safetensors`. Build `~/local/src/stable-diffusion.cpp` at HEAD with
   `-DSD_VULKAN=ON`, since the AUR package's last build is the master of 2026-10-16 and the VAE fixes are from
   2026-12-23 and 2026-12-25; a local `makepkg` of it builds HEAD too. Run after `gpu-mem-status` and `engine-running`,
   one process at a time, 1024², on mains power, with omacom's arguments
   `--cfg-scale 1.0 --steps 8 --vae-tiling --vae-tile-size 512`; the figures to confirm are its 59.0 s for Z-Image Turbo
   in 8 steps and 23.59 s for FLUX.2 Klein 4B in 4. The weights sit outside the RSS, so record `gpu-mem-status` before,
   during and after. Run it twice: as the recipe, then with `--conv-direct on,vae=on` and no tiling, since the VAE is
   where the B390 runs lose their time. A device lost means a dispatch ran past the job timeout, not that the model is
   wrong.
2. **PyTorch XPU on the system torch 2.16, with the two plugins above**, the path with the best B390 numbers and, by
   bigfox's pair, 1.8× sd.cpp before any plugin, in two halves. First without any native kernel: ComfyUI
   (`aur/comfyui`, or a clone) in a venv made with `--system-site-packages` so that it sees the system torch,
   `xpu-fast-ops` and `ComfyUI-GGUF-XPU` under `custom_nodes`, Qwen-Image-2.1-Turbo as a Q4_K GGUF through city96's
   loader with the int8 text encoder (bigfox's 75 s is the figure to beat, on torch 2.9), MOSS-Image 5B int8_convrot
   through xpu-fast-ops' downloader (`download_moss_weights.py --te int8`, then the Qwen3.5-9B tokenizer and the DMD
   adapter), or a Z-Image Turbo GGUF through the fork's loader. Stay in eager mode, since `get_xpu_arch()` answers
   `Unknown` here; install `timm` at 1.0.32 or later; never `pyzes`; read free memory from `torch.xpu.mem_get_info()`,
   which ComfyUI does not use yet. The bridge then falls back to Triton or eager and the fork to PyTorch, and the run
   tells whether the first `torch.xpu` dispatch aborts on this kernel and runtime, and what the VAE costs here. Then
   the self-builds with oneAPI 2026.3's icpx, the oneAPI this torch was built with: `_krea2_xpu_sycl.so` from
   `sycl/torch_xpu_binding.cpp` (no Linux script exists; `sycl/CMakeLists.txt` builds only a test executable;
   `build_sycl_ext_win.cmd` is the recipe, and its `-Xs "-device ptl-h"` is the older spelling of the flag), the fork's
   `gguf_dequant_xpu.cpp` as the `spir64` variant, renamed to `.pyd` because `dequant.py` hardcodes the names, and
   Triton-XPU 3.9.1 for SageAttention (its cp314 manylinux wheel is on the PyTorch nightly index; PyPI's `triton-xpu`
   stops at 3.3.0b1 and cp312). With the extension, the standalone `generate_moss_xpu.py` and `generate_krea2_b390.py`
   run, and the figure to beat is the author's 7.67 s for MOSS at 1024². The author's GPU allocations were 5.1 GiB for
   MOSS and 8.4–8.8 GiB for Krea 2 on 32 GB, bigfox's peak 31.4 GB against 62 GiB here; record `gpu-mem-status`
   before, during and after.
3. **OpenVINO GenAI, from C++ first**: build `openvino.genai` 2026.5.1 against the installed runtime (the AUR binary is
   2026.3.1), or write the pipeline over `libopenvino.so` with a pre-converted model (the official
   `OpenVINO/FLUX.2-klein-4B-fp16-ov`; Z-Image Turbo and Qwen-Image 2.1 `-ov` int8 and int4 uploads by `Nekodeus`,
   `circulus` and `blaj`), and only if neither works from Python, through `optimum-cli export openvino`. Let the first
   compile finish once before timing anything. It sets Intel's VAE against torch XPU's, on the one native runtime built
   for Xe3; the figure to beat is 1.19 s a step, and no OpenVINO image figure exists for the GPU. Phoronix found
   GenAI's LLMs behind Lunar Lake on a March 2026 runtime; the installed 2026.5.1 is newer, with openvino #41604 (a
   2026.5 regression, `CL_OUT_OF_RESOURCES` in a VLM pipeline) open. The Python route needs `openvino-genai` and
   `optimum-intel`, neither installed.
4. **The ncnn engines, the cheapest native run with no Python, now with lower expectations**, their DiT matmuls being
   shader arithmetic on every vendor: `makepkg` of `zimage-ncnn-vulkan-git` (its last AUR build is at the 20260212
   commit) or the `20260626` Linux zip, with the weights of `nihui-szyl/z-image-ncnn`; `qwenimage-ncnn-vulkan-bin`
   for Qwen-Image 2.1 Turbo, which refused to start on one Lunar Lake. One process at a time after `engine-running`,
   started at 512² because of issue #31; keep its feature banner, whose `fp16-cm` says whether the VAE's convolutions
   get XMX here; time it against step 1; and record `gpu-mem-status` before, during and after. Before or after it,
   `nihui/vkpeak` for this GPU's fp16, int8 and cooperative-matrix peaks: it is a GPU benchmark, so it waits for the
   user's word like any run.
5. **Then** Qwen-Image 2.1 Turbo (136.5 s on a Windows B390 by sd.cpp, about 75 s by ComfyUI there) and the SYCL build
   of sd.cpp (the im2col overflow above, `--conv-direct` in hand, and vla.cpp's OpenCL adapter if Level Zero crashes).
6. **ComfyUI with the Omni stack for `ptl-h`** only if its model list is needed and the two plugins fall short:
   xpu-fast-ops covers INT8 ConvRot for `comfy-kitchen` without Omni, and the fork covers GGUF without Kitchen. It stays
   a Docker build of this machine's oneAPI 2026.3 against Intel's 2026.0 pins, with no published acceptance results to
   compare against.
7. **arcint's OpenCL kernels on this iGPU** only if the native track above disappoints and the XMX numbers matter: a
   B70 and B60 project, with `contrib/sdcpp/build-sdcpp.sh` and the rootless Linux build of its issue #11,
   `opencl-headers` to install, and no word on Panther Lake.
8. **LocalMaxxer, last and only for a look** at what a hand-written Rust DiT does here: unpack
   `LocalMaxxer-linux-x64.tar.gz` (132 MB, Electron) rather than pipe `install.sh` into `sh`, let it download the 9.9 GB
   Q4 set, and make one 1024² image in 8 steps. Its shaders put it in the vector class with the ncnn engines, so nothing
   below sd.cpp's figures is to be expected; it is a GUI that ignores `engine-running`, so nothing else may run
   meanwhile. AmaFloat gets no step: its image path is CUDA or HIP.
9. A launcher for any of these goes in `bin/`, calls `bin/engine-running`, whose list of names must learn the new
   process, and gets its refusal tested with a copy of `sleep` named like it (`AGENTS.md`, "Scripts").

Open questions: what vkpeak gives for fp16, int8 and cooperative matrix on this B390; whether the ncnn engines run at
1024² here without a device lost, what `fp16-cm` they print, and what a step costs without XMX in the DiT; whether
OpenVINO GenAI's DiT kernels reach XMX on Xe3, and whether `openvino.genai` 2026.5.1 builds against the installed
runtime; whether arcint's kernels see a Panther Lake iGPU; whether the two native kernels compile with oneAPI 2026.3's
icpx against the system torch 2.16 on Python 3.14, whether the first `torch.xpu` dispatch aborts here as it did for
davetha on a runtime that did not match his kernel, and whether torch reports the IP version as 30.0.4 too; what the
fork's `spir64` JIT costs on `xe`; whether a `ptl-h` build of `omni_xpu_kernel` works on an iGPU, a Windows wheel for
it existing; what `--conv-direct` is worth against the 512-pixel tiles of omacom's recipe; and whether
LocalMaxxer's image tab runs on the B390 at all, and what its FP32 `mm.comp` costs a step there.

## Sources (read 2026-12-30 and 2027-01-01)

Models and boards:

- <https://gpuwerk.com/blog/local-image-generation-models> (Elo and licences, 2026-12-07)
- <https://iadecider.com/articles/open-weight-image-generation-local> (Elo, 2026-12-13)
- <https://aireiter.com/blog/ming-image-0-2-design-review> and <https://tokenstrom.com/posts/ming-image-0-2-design-the-best-open-image-model-showed-up-without-any/>
- <https://thehype.news/best-local-image-generation-model>, <https://vdf.ai/blog/best-local-image-generation-models>
- <https://teamday.ai/blog/best-local-image-generation-models-2026> (the Mac test), <https://doesitrun.ai/image-models>
- <https://note.com/hirorohi03/n/n2fc8e0f0e68b?hl=en> (the scene map), <https://secourses.substack.com/p/best-local-ai-image-model-2026-6>
- <https://www.reddit.com/r/StableDiffusion/comments/1yswjj9/ideogram_46_dev_passed_580k_downloads_in_two>,
  <https://cosmo-edge.com/ideogram-4-6-dev-comfyui-review>
- <https://insiderllm.com/pdfs/sdxl-vs-sd-1-5-vs-flux.pdf> (3060 and 3090 timings, Civitai counts)
- <https://aimodelscomparison.com/trending?task=text-to-image> (download deltas)
- <https://github.com/circlestone-labs/Anima>, <https://hamutetublog.com/en/anima-turbo-v1-2-8gb-vram-comfyui>,
  <https://moss-image.com/moss-image-vs-flux-qwen-image>

Tools and Intel paths:

- <https://github.com/leejet/stable-diffusion.cpp> and its `docs/guides/backend.md`;
  <https://github.com/Matlan1/localm/blob/master/docs/native-image.md> (which sd.cpp archives exist)
- <https://docs.openvino.ai/releasenotes>, <https://github.com/rupeshs/fastsdcpu/blob/main/docs/openvino.md>
- <https://github.com/vladmandic/sdnext>, <https://github.com/vladmandic/sdnext/wiki/CHANGELOG>
- <https://github.com/intel/AI-Playground> and its `docs/linux-intel-gpu-setup.md`
- <https://github.com/DianNaoTou/sd-webui-forge-neo-zh-TW>,
  <https://huggingface.co/datasets/Xeno443/ForgeClassic-portable>, <https://github.com/FellypeMelo/Arc-Forge>
- <https://github.com/intel/llm-scaler/tree/main/omni>, <https://github.com/xiangyuT/comfy-kitchen-xpu>,
  <https://github.com/allanmeng/ComfyUI-AIMDO-XPU>, <https://github.com/wildersa/ComfyUI-Intel-Arc-XPU>,
  <https://github.com/XL233QAQ/ComfyUI-ARC-BMG-XPU-Turbo>, <https://github.com/Blackwood416/omni-xpu-kernel/releases>
- <https://github.com/LykosAI/StabilityMatrix/blob/419c493cbb3086e8fbd4368a5aab19e7e5e0ba50/docs/advanced/hardware-support.md>
- <https://github.com/chaster987/xpu-fast-ops> (README; `docs/releases.md`, `docs/P1-B390.md`, `docs/convrot_lokr.md`
  and `benchmarks/` for the measurements; `sycl/CMakeLists.txt`, `scripts/build_sycl_ext_win.cmd` and
  `src/xpu_fast_ops/moss/dit.py` for the build; releases v0.1.0 to v0.5.0 and both issues),
  <https://github.com/chaster987/krea2-xe3-esimd>, <https://github.com/Comfy-Org/comfy-kitchen/pull/443>
- <https://github.com/ggg233m/ComfyUI-GGUF-XPU> (README, `dequant.py`, `xpu_dequant/`, `tests/`, and the GitHub compare
  against its parent <https://github.com/xiangyuT/ComfyUI-GGUF-XPU>)
- Triton-XPU: <https://github.com/intel/intel-xpu-backend-for-triton/releases>,
  <https://download.pytorch.org/whl/nightly/rocm10.1/triton-xpu>, <https://pypi.org/project/triton-xpu/>

Native engines and the Vulkan side:

- <https://github.com/nihui/zimage-ncnn-vulkan> (README, releases, issue #31 with ncnn's banner on Intel),
  <https://github.com/nihui/qwenimage-ncnn-vulkan>, <https://github.com/nihui/h3image-ncnn-vulkan>,
  <https://github.com/Edwardssss/moss-ncnn-vulkan>, <https://github.com/SpasaevDonut/fibo2-ncnn-vulkan>,
  <https://github.com/HeiSir2014/flux3-ncnn-vulkan>, <https://github.com/nihui/vkpeak>
- <https://github.com/Tencent/ncnn/blob/master/src/gpu.cpp> (the cooperative-matrix shapes ncnn accepts)
- <https://github.com/leejet/stable-diffusion.cpp/blob/master/docs/guides/backend.md> (`--conv-direct`) and its
  `docs/build.md` (OpenCL for Adreno; SYCL FP32 "recommended")
- <https://github.com/marfrit/arcint> (`docs/imggen.md`, `DESIGN.md`)
- <https://github.com/ling0322/libwaifu>, <https://github.com/qskousen/TensorPencil>, <https://github.com/zml/zml>,
  <https://github.com/briheet/zml_diffusion>, <https://github.com/tracel-ai/burn>,
  <https://github.com/Gadersd/stable-diffusion-burn>
- <https://github.com/synacktic/llama.cpp/blob/qwen4-b390-vulkan/docs/backend/Vulkan-Qwen4-B390.md>,
  <https://github.com/lunaroute/lunatic-local> (its recipe `qwen4-35b-a3b-arc-b390.md`)
- <https://openbenchmarking.org/test/pts/vkpeak> (the B390's 5,080 GFLOPS fp32-vec4, four results),
  <https://www.techpowerup.com/gpu-specs/arc-b390.c4381>, <https://cpu-monkey.com/en/igpu-intel_arc_b390>
- <https://pypi.org/project/ovtool/> (OpenVINO GenAI on a Meteor Lake iGPU: compile and image times),
  <https://intelinside.ai/results/351> (OpenVINO GenAI 2026.4.1 on an Arc B390, a VLM),
  <https://github.com/openvinotoolkit/openvino.genai>
- <https://nb.zol.com.cn/1101/11010903.html> (Z-Image Turbo on an Arc 140V),
  <https://www.reddit.com/r/StableDiffusion/comments/1p9xzhf/zimageturbo_on_intel_arc_a770>,
  <https://doesitrun.ai/can-run/z-image-turbo-on-intel-core-ultra-200v-arc-140v-32gb>
- <https://zimage.run/blog/zi-172-z-image-webgpu-onnx-browser-en-20260731> (the WebNN demo)

Measurements:

- <https://raw.githubusercontent.com/omacom/omarchy-local-ai/master/measurements/z-image-turbo-sdcpp-arc-b390.toml>
- <https://bigfox.me/posts/ai/intel-ultra-x7-qwen-image-21-turbo>
- <https://www.storagesserver.com/cases/dell-pro-5-micro-review-panther-lake-vpro-so-dimms-and-a-4-xe-core-gpu-in-1-17-liters-103513.html>
- <https://raw.githubusercontent.com/fxmartin/local-image-generator/main/docs/bench/xps13.md>
- <https://github.com/mkhomutskyi/comfyui-intel-arc/blob/6aaff9aefb8cc808c583d519f1598737ea17098c/docs/benchmarks/2026-10-18-comfyui-b50.md>
- <https://raw.githubusercontent.com/lygsam75-buddy/intel-arc-local-ai/main/docs/comfyui-image.en.md>
- <https://github.com/horvay/b70-minimax-h3>, <https://huggingface.co/Frosty40/Qwen-Image-2.1-SYCL-Turbo-GGUF>

Trackers, boards and the second read:

- <https://docs.pytorch.org/docs/2.16/notes/get_start_xpu.html> (Panther Lake validated),
  <https://github.com/pytorch/pytorch/pull/206174>, <https://github.com/pytorch/pytorch/pull/211900>
- <https://github.com/YanWenKun/ComfyUI-Docker/issues/189>, <https://github.com/Comfy-Org/ComfyUI/pull/15487>,
  <https://github.com/Comfy-Org/ComfyUI/issues/14515>, <https://github.com/alvasafin-art/ComfyUI-AVS-Intel-XPU-VRAM-Fix>
- <https://github.com/davetha/krea2-intel-arc-b580> (the B580 recipe and its 83.1 TFLOPS matmul)
- <https://juejin.cn/post/7711915184965632027> (bigfox's ComfyUI follow-up), <https://juejin.cn/post/7710920775134691391>,
  <https://post.smzdm.com/p/a6z50g6o> (the battery note)
- <https://allanmeng.github.io/IntelGpu-ComfyUI-Collection/intel-comfyui-guide> (version 20261227),
  <https://github.com/JWLHS/ComfyUI-WINT4-XPU-beta>, <https://github.com/kaiserwilli/ComfyUI-XPU-FP8-Decode>,
  <https://github.com/a86582751/ComfyUI-SeedVR2_VideoUpscaler-intel-xpu> (the `ptl_h` wheel), <https://lcz.me/topic/4175>
- <https://www.phoronix.com/review/intel-b390-openvino-render> (GenAI on the B390, March 2026),
  <https://openvinotoolkit.github.io/openvino.genai/docs/supported-models/> (the image table),
  <https://github.com/openvinotoolkit/openvino.genai/pull/5293>, <https://github.com/openvinotoolkit/openvino/issues/41463>,
  <https://github.com/openvinotoolkit/openvino/issues/41604>,
  <https://github.com/VinRobotics/vla.cpp/blob/main/docs/benchmark/core-ultra-x7-358h.md>
- <https://github.com/Tencent/ncnn/tree/master/src/layer/vulkan/shader> (the `*_cm.comp` kernels),
  <https://aur.archlinux.org/packages/zimage-ncnn-vulkan-git> (tocer's banner on Arrow Lake),
  <https://github.com/nihui/qwenimage-ncnn-vulkan/issues/19> and its issues #4, #23, #24 and #25,
  <https://github.com/fxmartin/local-image-generator/blob/main/docs/bench/xps13.md>
- <https://github.com/leejet/stable-diffusion.cpp/issues/2700>, its pull requests #2124, #2294, #2703 and #2717, its
  issue #1673, and <https://aur.archlinux.org/packages/stable-diffusion.cpp-vulkan-git> (commit `68285df`)
- <https://raw.githubusercontent.com/omacom/omarchy-local-ai/master/recipes/z-image-turbo-sdcpp.toml>,
  `recipes/flux2-klein-4b-sdcpp.toml`, and the measurements `flux2-klein-4b-sdcpp-arc-b390.toml` and
  `realesrgan-x4plus-arc-b390.toml` in the same repository
- <https://huggingface.co/xgirls/MOSS-Image-SFT-HaDeS-Intel-GGUF>, <https://github.com/marfrit/arcint/issues/11>
- <https://webnn.io/en/blog/from-u-net-to-dit-z-image-turbo-runs-in-your-browser> (Intel's WebNN team, 2026-04-16)
- Reddit, through search snippets: r/IntelArc "Anyone gotten text-to-image working on an Intel GPU?";
  r/StableDiffusion "Stable Diffusion and Comfy AI on Panther Lake?" and "Quick PSA, the StableDiffusioncpp
  implementation of z-image", and (a snippet again) "I tried compressing diffusion models without quantization"
- <https://github.com/LocalMaxxer/LocalMaxxer> (README; releases v0.1.0 to v0.4.0; `engine/src/hw/mod.rs`,
  `hw/gpu.rs`, `runtime.rs`, `main.rs`, `gpu.rs`, `image.rs`, `pics.rs`, `shaders/mm.comp`, `install.sh`;
  `app/package.json`, `app/src/main/downloads.ts`), its issue #20, issues #24 and #105, PR #41 and PRs #64 and #85
- <https://huggingface.co/Tongyi-MAI/Z-Image-Turbo> (the `transformer` weight index, for the names `pics.rs` keys on)
- <https://github.com/AmaLS367/AmaFloat> (README, `docs/diffusion.md`, `comfyui/README.md`), its issue #45,
  <https://registry.comfy.org/nodes/comfyui-amafloat>, <https://huggingface.co/anyMODE/MOSS-Image-AmaFloat>
- The AUR RPC, a search by name and description for `amafloat` and `localmaxxer`: no package for either
- On this machine: `torch/version.py`, `torch/xpu/_utils.py`, `torch/_inductor/codegen/xpu/xpu_env.py`, `strings` on
  `torch/lib/libtorch_xpu.so` and `libtorch-xpu-ops-sycltla.so`, `ldd` on `libtorch_python.so`, `pacman -Qo`,
  `pacman -Q`, `vulkaninfo` (subgroup sizes, the memory heap, the int8 dot properties)
