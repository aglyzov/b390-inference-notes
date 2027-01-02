# Memory, GPU pools, and inferzero budgeting

Last updated: 2027-01-02.

> **2026-12-28: inferzero, xpu-serve and XeMaya are removed** (at the user's request). The inferzero budget formula,
> the xpu-serve pack behaviour and the XeMaya figures below are history. Current: "UMA fundamentals", the pool
> sections, the port's rule and B-Line's rule. `gpu-mem-status` still prints an "inferzero budget" line: an estimate
> only. The log files the inferzero sections cite (`scripts/inferzero/logs/`, `scripts/q6/logs/`) were removed with
> their scripts the same day.

> **2027-01-02: the five engines evaluated are removed** at the user's request, their packs with them (`engines.md`;
> `models.md`, "The cleanup of 2027-01-02"). Their rule sections below are history.

## UMA fundamentals

The Arc B390 is an integrated GPU using shared system RAM, not separate VRAM.

Kernel accounting observed on this machine:

- `/proc/meminfo` contains `GPUActive` and `GPUReclaim`.
- `/proc/vmstat` contains `nr_gpu_active` and `nr_gpu_reclaim`.
- `GPUReclaim` is tracked by the `xe` driver's shrinker (`xe_shrinker_scan`). It is **shrinkable
  page-pool memory**, not an unreclaimable leak.
- Linux `MemAvailable` **does not count `GPUReclaim`** as available. Until 2026-12-26 this made inferzero's
  load-time budget pessimistic when stale `GPUReclaim` remained after an engine exited; since its update to
  `bee7e88b` inferzero adds the pool itself (the formula below).
- `GPUActive` is active GPU memory held by the driver (includes engine allocations and other GPU
  clients). Together, `GPUActive + GPUReclaim` is the driver's total visible GPU footprint.

Other observed state:

- `MemTotal` ~62.24 GiB.
- Swap: none when this was checked on 2026-12-24 and on 2026-12-28 (`SwapTotal` 0, no `/dev/zram0`). The 2026-12-23
  notes describe 62 GiB of zram swap (`/dev/zram0`) with `vm.swappiness=150`.
- GPU clients can be listed via `fuser /dev/dri/renderD128` (normal desktop clients such as
  plasmashell, Xwayland, ghostty appear even when no inference engine is running).
- PSI memory pressure is available at `/proc/pressure/memory`.

## Why Q8_0 full context hung

xpu-serve serving a GGUF path:

1. keeps an imported pack in `~/.cache/xpu-serve/` and mmaps it while loading;
2. allocates a separate GPU-visible device weight copy via `sycl::malloc_device`;
3. reserves KV cache for the full `--ctx` at load.

At Q8_0 + 262,144: weights (~29 GB pack + device copy) plus ~8.6 GiB i8 KV cache exceeded this
62 GiB UMA machine's safe capacity. Observed result: kswapd allocation failures, swap thrash, hang.
Q8_0 launcher defaults to `CTX=65536` (~2.2 GiB KV).

At Q4_0 + 262,144: ~16 GB weights plus 8.6 GiB KV fit comfortably (smoke test showed 33.1 GiB GPU
memory left and 33 GiB host available after load).

## mmap behavior in the two engines

- **inferzero** (`~/local/src/inferzero/src/platform.h`):
  - GGUF is mapped read-only with `mmap(PROT_READ, MAP_PRIVATE)`.
  - On Linux `trim_working_set()` is Windows-only/no-op, so mapped pages can remain in process
    RSS for the server lifetime.
  - These are clean file-backed pages (reclaimable cache), not anonymous growth.
  - `release_mapped()` uses `madvise(MADV_DONTNEED)` during specific passes.
- **xpu-serve**:
  - `src/util/mmap_file.cpp` mmaps the imported pack.
  - `src/backend/sycl/sycl_backend.cpp` allocates GPU-visible buffers with `sycl::malloc_device`.
  - No supported flag was found to avoid the pack mapping + device copy duplication.

## inferzero Linux iGPU budget formula

Source: `~/local/src/inferzero/src/igpu_share.h` and
`~/local/src/inferzero/zero/engine_slots.h`.

Let `RAM_total` and `RAM_available` be captured once at model load. `RAM_available` is `MemAvailable` alone in the
build of 2026-12-22 (`146a54a`) and `MemAvailable + GPUReclaim` since the update of 2026-12-26 (`bee7e88b`):
`zero/engine_slots.h`'s `note_ram_available()` reads `plat::ram_available_gpu()` (`src/platform.h`). Both starts that
day had a drained pool (0.0–0.2 GiB), so their start lines could not tell the two apart; the code does.

- `reserve = max(4 GiB, RAM_total / 8)`
- `total_cap = max(RAM_total - reserve, 0)`
- `avail_cap`:
  - if `RAM_available == 0` (unknown): `0` = no available-based cap
  - else: `floor_to_0.5GiB(max(RAM_available - reserve, 0))`, but at least `0.5 GiB`
- On Linux integrated GPU:
  - `share = min(driver_reported_share, total_cap, avail_cap)`
  - Equivalently, the available-RAM cap usually binds:
    **`share ≈ floor_0.5GiB(RAM_available_at_load - max(4 GiB, RAM_total/8))`**
  - Driver-reported share is ignored if it exceeds the RAM cap, so the engine does not consume
    nearly all system RAM just because the `xe` driver reports ~58 GiB available.
- `ARC_GPU_MEM_GB=N` can only **lower** the budget (`min(v, N GiB)`); it never raises it above the
  RAM-available cap.
- `RAM_available` is read once per model load, so unloading/reloading a model captures a fresh value.
- `igpu::cache_room()` additionally limits expert cache allocation against RAM available at
  allocation time and engine buffers.

### Worked example on this machine

With 62.24 GiB total (`RAM/8 = 7.78 GiB` is above the 4 GiB minimum):

- `reserve ≈ 7.78 GiB`
- `total_cap ≈ 54.46 GiB`
- If `MemAvailable = 50.0 GiB`:
  - `avail_cap = floor_0.5(50.0 - 7.78) = 42.0 GiB`
- With earlier stale `GPUReclaim` levels, `MemAvailable` was often ~32–34.5 GiB:
  - budget dropped to ~22–26.5 GiB, which caused Q4_0 full-context weights to spill to host.
- Measured 2026-12-26 after a drain (`scripts/inferzero/logs/before-146a54a.plain.log`): the start line says "the
  integrated GPU's share 58.07 GiB counted as 46.00 GiB: the 54.09 GiB of RAM available at load less 7.78 GiB kept
  for the system". With that share the server keeps the decoded weights resident for the prompt pass ("W8 resident",
  23.25 GiB beside the model's 14.95 GiB), so at `--ctx 8192` it holds 43.6–44.9 GiB of `GPUActive` and leaves the
  host 10.5–11.9 GiB; nothing spilled. The resident copy is a speed choice, not a need: `--budget 0` gives it back.
- Measured 2026-12-28 on build 2026.12.28.01 (`scripts/q6/logs/`): the resident copy needs the file to be about 15
  GiB and no second drafter. With the `UD-Q6_K` file (20.47 GiB) the start line says "--ctx auto: 0 tokens with
  resident weights (46.02 GiB of GPU memory without the context, 46.19 GiB with it, device 46.50 GiB)", so at
  `--ctx 65536` "the weights are decoded just in time" (`w8_resident` 0): 26.3–27.9 GiB held, 27–30 GiB left to the
  host, plain decode 4.0–4.5 tok/s against 6.9 with the copy, the first token of a short prompt 0.9–1.6 s against
  0.3–0.5. The same with the Q4_0 once the DFlash 2 drafter is loaded (44.82 GiB without the context): 23.3 GiB held.
  The prompt pass holds either way (647–710 tok/s on 14,544 tokens).

Why host spill mattered: with a ~24 GiB budget, inferzero placed ~1.35 GiB (MTP run) to ~2.21 GiB
(plain run) of weights in host memory, lowering speed and increasing process RSS.

## GPUReclaim behavior and reset options

Observed stale `GPUReclaim`:

- After xpu-serve/inferzero tests, `GPUReclaim` grew to roughly **25–30 GiB** while `GPUActive`
  fell back near desktop idle levels. This artificially depressed `MemAvailable` and, until inferzero's
  update of 2026-12-26, its budget (a server that kept the decoded weights resident leaves about
  43 GiB behind it).
- `GPUReclaim` is not leaked; the kernel can shrink it.

Reset options, from lightest/least disruptive to heaviest:

1. **Reboot** — definitive reset.
2. **Root-triggered shrinkers:**
   ```bash
   echo 2 | sudo tee /proc/sys/vm/drop_caches
   # or 3 to also drop page cache
   ```
   Not run in this session because sudo is not passwordless. This invokes kernel shrinkers; may
   also drop caches (3 drops more). Expect temporary performance cost from cold caches.
3. **Unprivileged temporary memory pressure (tested many times since):** `~/local/bin/gpu-reclaim-pressure`
   - Steps of 256 MiB of touched anonymous memory, re-reading `MemAvailable`, `GPUReclaim` and
     PSI after each step; it stops at `GPUReclaim` < 512 MiB, `MemAvailable` < 4 GiB, or PSI
     memory-full avg10 > 20%, then frees everything. It is not a loop that can run to OOM.
   - 2026-12-23 first run: `GPUReclaim` **28.66 GiB → 8.75 GiB**; `MemAvailable` rose to ~50 GiB;
     swap stayed ~253 MiB.
   - 2026-12-23 second run (after a XeMaya session, swap off): **30.44 GiB → 0.00 GiB**;
     `MemAvailable` **26.65 → 57.14 GiB**; PSI memory-full stayed ≤ 1.22%; 33 GiB touched in all.
   - This is a heavy workaround; only use when nothing important is running. It matters for
     XeMaya too, not only inferzero: XeMaya sizes an iGPU's resident expert tier from
     `MemAvailable − 6 GiB`, and its default prompt chunk (hence its VRAM footprint, see
     `engines.md`) from what is free at launch.
   - The shrinker is not equally willing every time: on three later passes the helper stopped on
     its PSI guard (full avg10 ~21%) with 9–13 GiB of the pool left and `MemAvailable` at
     44–48 GiB. One more pass a few minutes later drained it to under 0.5 GiB each time. If a
     pass stops early, check `gpu-mem-status` and run it again rather than raising its limits.
   - 2026-12-24: twelve passes after Gemma 4 xpu-serve sessions (pools of 15–30 GiB, the largest
     after a server at the full 262,144 context) each drained to under 0.5 GiB; the timed one
     took 9 s. The first pass also works while nothing else is running.
   - 2026-12-24, 22:50: the floor was 8 GiB until this evening, and that was one step too high. With 27 GiB
     of the pool left by the port's `golden_server_test` and 2 GiB of page cache, three passes changed nothing:
     `GPUReclaim` 14.45 GiB at every step while `MemAvailable` fell from 40.6 to 8.8 GiB, and the launcher
     went on with "27 GiB of the pool would not drain". The same tool at a 2 GiB floor touched on, and at
     `MemAvailable` 7.66 GiB the pool went 14.44 → 9.63 → 1.53 → 0.15 GiB within a second, with PSI memory-full
     at most 0.45%. The kernel's watermarks are small on this machine (the Normal zone's high one is 47 MiB),
     `earlyoom` is off and `systemd-oomd` acts on sustained pressure, so nothing else acts at that level. Why
     earlier passes drained without going so low was not established. The floor is 4 GiB now, and with it a
     fresh pool (21.71 GiB after one `b70-decode`, 2.8 GiB of page cache) drained to 0.00 GiB in 17 s; that
     time the pool began to come back at `MemAvailable` 10 GiB.
4. **`posix_fadvise(POSIX_FADV_DONTNEED)` on the GGUF** drops file cache after process exit, but
   does **not** clear `GPUReclaim`.

Idle observation of 2026-12-23, after the cleanup then (history: inferzero and its GGUF are removed):

- `MemAvailable ≈ 57.7 GiB`, `GPUReclaim ≈ 0.5 GiB`, swap ~0.
- That gave an inferzero budget near **49.5–50 GiB**, enough for Q4_0 262,144 context without the
  previous ~1.35–2.21 GiB host spill.

## What the pool does to a new load, measured (2026-12-24)

A probe that allocates Level Zero device memory, fills it from the GPU and frees it, with `/proc/meminfo` read at
each step (`/tmp/opencode/ze_poolprobe.cc`, 8 GiB each time; GiB):

| step | MemAvailable | GPUReclaim | GPUActive |
|---|---:|---:|---:|
| run 1, before (the pool held 24.9 GiB of an engine run's leftovers) | 29.86 | 24.93 | 2.21 |
| run 1, allocated | 23.74 | 23.00 | 10.25 |
| run 1, freed | 23.73 | 31.05 | 2.22 |
| run 2, the same 8 GiB again, allocated | 23.71 | 23.07 | 10.19 |
| run 2, freed | 23.73 | 31.07 | 2.20 |

1. **Freed GPU memory does not return to the free list; it goes into the pool.** On each free `GPUReclaim` grew by
   the whole 8 GiB and `MemFree` did not move.
2. **A new allocation takes from the pool only what matches it.** With 24.9 GiB of another run's leftovers in the
   pool, the first 8 GiB got 1.9 GiB from it and took 6.1 GiB from free memory. The same allocation again, a minute
   later, was served wholly from the pool. So a run of the *same* engine with the *same* plan largely reuses its own
   last run's memory; a different engine or a different plan does not.
3. **`MemAvailable` does not count the pool.** After one 34–36 GB run of the ported engine 11–25 GiB were in the
   pool with `MemAvailable` at 33–44 GiB; after xpu-serve's Q4_0 bench 36.8 GiB were in it.

Two more measurements of 2026-12-25 (`scripts/b390-port/poolprobe.cc` and `fill.cc`):

- **The kernel's own reclaim request does not reach the pool.** This session's cgroup lets its owner write
  `memory.reclaim` (`echo 20G > /sys/fs/cgroup/<the scope>/memory.reclaim`): it dropped 1.1 GiB of page cache and gave
  up after 0.7 s ("resource temporarily unavailable"); the pool stayed at 10.85 GiB.
- **A probe's 20 GiB of device memory, with 2.6 GiB free, ended in the kernel's OOM killer** (15:50:16: `kswapd0
  invoked oom-killer`; the Normal zone 65 MiB free of a 64 MiB minimum; it killed the 43 GiB filler, and systemd then
  stopped the whole terminal scope, the session with it). Read again against the kernel's source that evening, it is
  not what it first looked like: the probe had obtained 17.09 GiB, which is the whole pool (10.85) and the free memory
  (2.6) and the page cache (3.6). The kernel had handed the pool over; the probe asked for more than existed. **A GPU
  allocation does get the pool**, and that is the ground of the port's eighth commit.
- **What the pool is, from the kernel's source** (`ttm_pool.c`, `xe_shrinker.c`, `vmscan.c`, read 2026-12-25): TTM
  keeps the pages of freed write-combined buffers by order (`drm-ttm_pool`, up to half the RAM: 31.1 GiB here). A new
  GPU buffer takes from it first, page order by page order. Only the kernel's reclaim gives the rest back, through the
  pool's shrinker, 352 blocks of one order at a time. That reclaim runs when free memory is low or too fragmented for
  a request, and never while free memory is plentiful (`wakeup_kswapd` leaves `kswapd` asleep for a node that has free
  2 MiB blocks); memory-cgroup reclaim (`memory.reclaim`) skips that shrinker. So anonymous pressure returns the pool
  only once free memory runs low (the drain tool: 17 GiB in 20 s from 40 GiB available, the stall at most 0.3%, the
  pool beginning to come back with 12.5 GiB free), and not at all beside a server that leaves the free memory
  contiguous: 19.4 GiB of pool stood still through thirteen seconds of pressure, down to 1.9 GiB free.
- An experiment that holds most of the memory belongs in a unit of its own (`systemd-run --user --scope -p
  OOMPolicy=kill`), never in the session's shell: an OOM kill there takes the session.

What follows, for every engine that plans on `MemAvailable` (of those installed, B-Line; the port is the exception,
the second bullet):

- A load-time budget computed from `MemAvailable` is right not to count the pool: memory in it is not there for a
  different allocation, and getting it back means memory pressure. The price is that a start after a big run sees
  much less than the machine has: 12–20 GB for an engine that plans on it, which then refuses to load a 17 GB model.
- Not so for intel-arc-inference-server since the port's eighth commit (2026-12-25): on a B390 it plans on
  `MemAvailable + GPUReclaim`, because its own GPU allocations take those pages first. For it a drain before a start
  is no longer needed. The launcher's drain is out (2026-12-25, after a start over a 21.6 GiB pool without it);
  `gpu-reclaim-pressure` stays for the engines that plan on `MemAvailable`.
- **Drain the pool before every start of a large model on such an engine**, not only before a benchmark:
  `~/local/bin/gpu-reclaim-pressure` took 13–25 s that day (it pressed with 32–48 GiB). No launcher drains now: the
  port's do not need to, and B-Line's say in their headers that the drain is yours to run first.
- Wait for the drain to finish before starting the engine, and start the engine only once the drain's last line is
  printed.
- Read the pool again after a pass: it does not always empty in one (the tool stops on its own guards), and a
  start in between plans against less than the machine has.
- How much a run leaves behind varies: 11 GiB after one server run, 21–25 GiB after another of the same size.
- On battery the same steps take longer: a server start that took 45–60 s on mains took 113 s.

## intel-arc-inference-server's memory rule on a B390 (the port)

The port gives this engine one rule for everything it holds (`engines.md`, "Memory rules on a B390"):

- It plans against `min(the GPU's 58.07 GiB, MemAvailable + GPUReclaim)` since the commit that counts it (`6cb07e76` on
  `d914adc`; `028bc9bc` after the re-cut, `8034cf79` after the review of 2026-12-26, `d5dc858e` after the third rebase,
  onto `87409661`; `MemAvailable` alone before it), read once, at the hardware gate, before it has allocated anything.
  The pool is counted because a GPU buffer
  is served from it first. Nothing is kept back. The startup line shows the figure: `card 0: Intel Arc B390 (0xB080),
  … 57.6 GB, of the host's memory`.
- `--max-vram-gb N` (the launcher's `MAX_VRAM_GB`), or `B70_MAX_VRAM_GB`, caps the total: weights, KV cache, prompt-pass
  buffers and the server's prefix cache, which is sized last within it. `--max-vram-gb 0`, the default, is no limit.
- Since the review of 2026-12-26 the cap holds with the cache on, on Muse models too: their prompt-pass scratch is
  made before the cache is sized, and their weight copies' room is the planner's less the cache. Measured under a
  30 GiB cap with a 4 GiB cache, after one prompt: 33.3 GiB held before, 29.2 after (`port-b390-notes.md`, "The
  review of 2026-12-26").
- Measured with the server idle: **7.8 GiB** left to the host at the launcher's defaults until 2026-12-28 (64k context,
  no limit; the engine's own reserve is 1.25 GB and the prefix cache keeps 8 GiB; 49.9 GiB of `GPUActive` and 7.9 GiB
  left at 23:32 that day, the cache on `auto`), 24.3 GiB with `MAX_VRAM_GB=30`, 19.4 GiB with `MAX_VRAM_GB=40` at a
  16k context.
- Measured 2026-12-28 23:40 on Qwen3.8-27B at the launcher's defaults since that evening (`CTX=150016`,
  `MAX_VRAM_GB=48`, `PREFIX=4`, the DFlash 2 drafter), from the server's own lines in `journalctl --user -u b70-qwen38`
  and `gpu-mem-status`: the plan "model 16.851 GB, kv 9.831 GB, decode state 0.558 GB, prefill scratch 1.202 GB, int8
  0.000 GB, drafter 1.712 GB, total 30.154 GB of 51.540 GB; + reserve 1.250 GB = 31.404 GB"; once its prompt-pass
  buffers were made, "prefill scratch 16.225 GB, int8 0.000 GB, drafter 1.712 GB, total 45.177 GB of 51.540 GB";
  "prefix cache: 4 GiB pinned system RAM (explicit)"; `GPUActive` 48.4 GiB, the host left 9.4 GiB; ready in 89 s.
- **Without a cap the rule can take the machine's whole memory.** 2026-12-25, 01:33: `b70-serve` on the
  Qwen4-35B-A3B export with its defaults (`--parallel 1`) took the longest context that fits (524,288: 10.8 GB of KV
  and 7.6 GB of prompt-pass scratch beside 19 GB of weights), then a prefix cache that filled the rest of the budget.
  The kernel's figures at the kill: `gpu_active` 56.48 GiB of 62.2 GiB, and all programs together 3.5 GiB. The OOM
  killer chose the server, and systemd then stopped the whole terminal scope it ran in, the test runner with it.
  With `B70_MAX_VRAM_GB=44` the same start plans 38.5 GB of the 47.2 GB it may hold and switches the prefix cache off:
  19 GiB left to the host, ready in 48 s, gone 3 s after one SIGTERM.
- **`--max-len auto` grows the context to fill whatever budget it is given**, cap or no cap, so a larger cap never
  makes room for the prefix cache. The same server, started once at each cap:

  | cap | card line | context | plan | left to the host when ready |
  |---|---|---|---:|---:|
  | none | not recorded (the run's log was lost in the reboot) | 1,048,576, to judge by the plan's size | 51.8 GB and a prefix cache | the kill, at 56.48 GiB |
  | 50 GiB | 53.3 GB (the memory available was the smaller figure) | 1,048,576 | 51.8 GB | 5.4 GiB |
  | 49 GiB | 52.6 GB, by the VRAM limit | 524,288 | 38.5 GB | 16.7 GiB |
  | 44 GiB | 47.2 GB, by the VRAM limit | 524,288 | 38.5 GB | 19.1 GiB |

  The prefix cache switches on only with more than 12 GiB spare, and the step from a 524,288 context to a 1,048,576
  one takes 13 GB: no whole-GiB cap leaves it on. `qwen4_moe_served_determinism_one_test`, two of whose cells need a
  prefix cache hit, cannot pass here as registered; under a 44 GiB cap every other cell of it held. A server with no
  cap is safe here only while its weights, context and prefix cache together stay well under the budget, which a
  second model family ended.
- **No kernel limit on GPU memory is in force on this machine** (checked 2026-12-24): nothing on the boot command
  line, no `ttm` or `xe` module option, and `ttm.pages_limit` at its default of half the RAM (31.1 GiB), which the
  engine has gone past (44 GiB held). `MAX_VRAM_GB` is the only cap there is.
- A drain, read every 2 s: the tool touches anonymous memory up to 41 GB, the pool falls from 29.3 to 0 GiB, and the
  moment the tool exits `MemAvailable` is 53.9 GiB and stays at 54. A pass that stops early (its PSI guard) leaves part
  of the pool, and the kernel reclaims the rest in the background some seconds later, so the engine that started in
  between saw less than the machine had. Until that commit the launcher repeated the pass while more than 1 GiB was
  left; since then it does not drain.
- The driver's per-process figures in `/proc/<pid>/fdinfo` are not "what the process holds": right after `zeInit` a
  process shows 45 GiB under `drm-total-gtt`, a fresh 256 MiB device allocation adds 256 GiB to it, and a freed
  allocation does not come off. The port counts the engine's allocations itself instead (`l0::held_memory`).

Measured 2026-12-27 on Qwen4-35B-A3B (`benchmarks.md`, "The port against B-Line on Qwen4-35B-A3B"), on battery,
`MAX_VRAM_GB=36`, `PREFIX=4`, context 262,144, the pool drained before each start. The plan's own lines:

| Server (`b70-serve`) | the plan's line | `GPUActive` while serving | `MemAvailable` then |
|---|---|---:|---:|
| `--spec off` | model 18.943 GB, kv 5.416 GB, decode state 0.081 GB, prefill scratch 6.514 GB, total 30.954 GB of 38.655 GB | 35.9-36.1 GiB | 18.7-19.0 GiB |
| `--spec mtp` | model 19.466 GB, kv 5.958 GB, decode state 0.167 GB, prefill scratch 6.581 GB, total 32.172 GB of 38.655 GB | 37.1 GiB | 17.7 GiB |
| `--spec dflash` | the plain plan and a drafter of 0.742 GB, total 31.761 GB of 38.655 GB | 36.7-36.8 GiB | 18.1 GiB |

- "Of 38.655 GB" is the cap, 36 GiB. Without a cap the same plan read "of 57.441 GB" and took no more (`b70-decode`,
  plain: 25.4 GB either way), and the cap cost nothing in speed (32.33 against 32.47 tok/s).
- On the host besides: the prefix cache, 4 GiB pinned ("4.3 GB (pinned)"; the engine notes that it can be swapped
  out, as the memlock limit is 8 MiB), and the n-gram table's scales (0.5 GB) and the embedding (1.0 GB), both pinned.
- `b70-decode --ids --max-len 40960 --max-vram-gb 36`: model 18.887 GB, kv 0.846 GB, decode state 0.081 GB, prefill
  scratch 5.608 GB, total 25.422 GB; resident bf16 mixer slabs 2.559 GB and hyper-connection slabs 1.342 GB.
- After a stop 30-36 GiB sit in `GPUReclaim`.
- `--spec dflash` on B-Line's DBlaze-V4 (BF16, int8 at load; the copy for the port): drafter 0.868-0.870 GB, total
  31.887-31.888 GB of 38.655 GB; `GPUActive` 37.0-37.1 GiB, the host left 17.8-18.0 GiB.
- On Qwen3.8-27B (2026-12-27/28, on mains; the same cap, prefix cache and port, context 40,960): the plan's line
  plain "model 16.823 GB, kv 2.684 GB, decode state 0.231 GB, prefill scratch 0.926 GB, total 20.664 GB of
  38.655 GB; + reserve 1.250 GB = 21.914 GB", the drafter 1.656 GB with DFlash 2 and 2.396 GB with DSpine; at work
  "prefill scratch 16.054 GB, total 35.792 GB" (37.1 GB with a drafter). `GPUActive` 39.9 GiB plain and
  41.1-41.4 with a drafter, the host left 14.5-15.7 GiB: about 4 GiB over the plan's line, the pinned prefix cache
  ("prefix cache 4.3 GB (pinned)"). `b70-decode` without the cap plans the same 21.914 GB.
- **The vision tower (2026-12-29, `--vision on` in every launcher):** the checkpoint's tower goes on card 0 out of what
  the cap leaves beside the context, and every explicit context still fits. Read after each image check
  (`MemAvailable`): Qwen3.8-27B 1.25 GB, the host left 7.4-7.6 GiB (9.4 before the tower); Qwen4-35B-A3B 1.20 GB, the
  card line 38.7 GB (the cap), the host left 14.0 GiB; Muse Glimmer 1.5 2.08 GB, 16.8 GiB; Inkling 2 Mini 0.81 GB,
  14.8 GiB (`engines.md`, "Images" under the port).

## B-Line's memory rule on a B390

B-Line plans on what the host has available at the moment it looks, never above what the device has less what it
already holds, less a margin; it says so once, early in its log:

```
l0: integrated GPU Intel(R) Arc(TM) B390 GPU: shared system memory; budgets from MemAvailable 44.25 GiB (Level Zero total 58.07 GiB, this process holds 4.53 GiB) less a 4.00 GiB margin (XEN_IGPU_MARGIN_GIB): 40.25 GiB free now
```

- The rule is `src/rt/l0.cpp`'s `igpu_vram_state`: free = `MemAvailable`, at most the device's total less the bytes
  the device already has in use, less the margin. The margin is `XEN_IGPU_MARGIN_GIB`, 4 GiB by default; raise it to
  keep more for the desktop.
- **The driver's pool is not counted** (`GPUReclaim` appears nowhere in the engine), so a pool left by an earlier
  engine shrinks the plan: the drain comes first, as for every engine here.
- Since v1.5.13 (2026-12-29) the server also watches free VRAM and host RAM itself, its never-OOM governor, and trims
  or pauses under pressure; at the launchers' defaults it reads GREEN (`engines.md`, B-Line, "v1.5.13").
- The card is "not in the card table": its memory and core count are read from the device.

Measured 2026-12-27/28 on mains, the pool drained before each start (`scripts/b390-bline/logs/`, `compare/`):

| Server | `GPUActive` while serving | `MemAvailable` then | from the server's own lines |
|---|---:|---:|---|
| Qwen4-35B-A3B, plain, context 40,960 | 31.4 GiB | 23.2-23.4 GiB | host RSS 0.8 GiB; KV pool 0.33 GiB; "hot experts 10240 of 10240 (whole on the card)" |
| the same, MTP depth 2 | 32.3-32.8 GiB | 21.9-22.3 GiB | host RSS 1.0 GiB; KV pool 0.37 GiB; the drafter 69 MiB of a 292 MiB step |
| Muse-Glimmer-1.5-30B, plain | 17.2-17.7 GiB | 37.2-37.9 GiB | host RSS 0.6 GiB |
| the same, DBlaze-P8 drafter | 19.3 GiB | 35.6 GiB | host RSS 0.7 GiB |
| Qwen3.8-27B, plain, context 40,960 | 28.4 GiB | 26.9 GiB | host RSS 0.6 GiB; KV pool 1.27 GiB; "this process holds 13.82 GiB" in its budget line |
| the same, MTP depth 3 | 29.5-29.6 GiB | 25.8 GiB | KV pool 1.35 GiB |
| the same, z-lab's DFlash 2 drafter | 31.9-32.0 GiB | 23.2-23.3 GiB | host RSS 0.7 GiB |
| the same, Tencent's DSpine b16 drafter | 31.8 GiB | 23.5-23.6 GiB | host RSS 0.7 GiB |

- On battery, the evening of 2026-12-27: `GPUActive` 31.3 GiB plain and 32.1-32.8 with MTP, the host left 23.6 GiB,
  the same as on mains.
- With B-Line's DBlaze-V4 drafter, on mains (the quick suite): `GPUActive` 32.5 GiB, the host left 22.2-22.6 GiB;
  MTP depth 2 in the same session: 32.5 and 22.5.
- **Qwen3.8-27B (2026-12-27/28):** the four rows above, at the comparison's context of 40,960 (the launchers' default
  until 2026-12-28; since 2026-12-29 it is the trained length, Qwen4 1,048,576, Qwen3.8 262,144 and Muse 1,048,576,
  whose pools at the rates above are 8.25, 8.1 and 6.5 GiB, about 40, 39 and 25 GiB held in all: computed, not
  measured).
  The whole 18 GiB pack is on the GPU: the server says
  "this process holds 13.8-16.9 GiB" in its budget line and "VRAM free 21.8-22.9 GiB" after its warm-up, of the
  32-33 it had. Its prefix cache is "7.9 GiB of pinned host memory", as little of it taken at load as Qwen4's. The
  pool after one of its stops was not read on its own; every start that followed drained it first.
- **Muse-Glimmer-1.5-30B (2026-12-28, on mains; the port at `MAX_VRAM_GB=36`, `PREFIX=4`, context 40,960):** the
  port's server plain 21.0 GiB on short prompts (the host left 33.6-34.1 GiB) and 36.9 GiB after the two long prompts
  (18.2 GiB left): the prompt pass's buffers, taken up to the cap; with its drafter 22.5-22.9 GiB on short prompts and
  37.0 GiB during the correctness suite (17.9 left). B-Line as on 2026-12-27: 17.2-17.8 GiB plain and 19.3 with
  DBlaze-P8, whether or not a long prompt has been read (37.4-38.0 and 35.2-35.7 GiB left). With the trained context
  and no cap (`run-b70-muse`'s defaults until 2026-12-28) the port held 45.7 GiB and left the host 9 GiB; since
  2026-12-29 the launcher caps at 36 GiB with `PREFIX=4`, which is computed to hold at that context (about 27 GiB
  idle) and is not measured there.
- **Inkling-2-Mini (2026-12-28, on battery; the port at `MAX_VRAM_GB=36`, `PREFIX=4`, context 40,960; B-Line at
  131,072):** the port's server plain 26.4-26.9 GiB (the host left 27.6-28.2 GiB), with DFlash 2 27.1-27.5 GiB
  (27.1-27.5 left); B-Line plain 20.8 GiB (33.8-33.9 left), with a drafter 21.3 GiB (33.2-33.3 left), plain at 40,960
  19.4 GiB (35.2 left). By default, at the trained context: B-Line (`run-bline-inkling`, int8 KV: 16.3 GiB of it) holds
  35.5 GiB and leaves the host 19 GiB, ready in 127 s; the port's default (`run-b70-inkling`: the int8 KV cache, a
  cap of 40 GiB and, since 2026-12-29, `PREFIX=4`) is not measured; by the 40,960 figures and 8 GiB of K/V it should
  hold about 35 GiB.
- **2026-12-28 12:07: the machine ran out of memory, by an uncapped start of the port.** A test script started
  `run-b70-inkling` as first written: the trained context, the int8 KV cache, the prefix cache on `auto`, no cap, the
  pool drained, `MemAvailable` 52.8 GiB of 62.2. The engine's own lines: "card 0: Intel Arc B390 ... 56.4 GB, of the
  host's memory" and "prefix cache: 31 GiB pinned system RAM (auto: 62 GiB RAM, 53 GiB available)": it pins its prefix
  cache first and counts on taking the pool and the rest after; with 18 GB of weights and 17 GiB of KV still to come
  that is more than the machine has. The kernel's OOM killer (kswapd0 invoked it, 12:07:14-12:07:18) took, in order,
  three Firefox content processes, Firefox, plasmashell, two `opencode` processes, and only then `b70-serve` (and the
  rest of its unit, `memory.oom.group` being set): an engine's memory is device memory, which the killer's ranking
  does not see, and `OOMPolicy=kill` acts only after a first victim has been taken. Firefox's and Plasma's sessions
  were lost; nothing of the comparison was (its chain had ended at 12:00).
  - Since then every launcher and every script that starts an engine (`run-b70-*`, `run-bline*`, `compare_port.sh`,
    `bench_quick.sh`, `ties_bline.sh`) raises its own `oom_score_adj` to 1000 before the engine starts: unprivileged,
    kept across `exec`, so the kernel takes the engine first. `systemd-run --scope` has no such property; it is done in
    the process.
  - Every port launcher starts with a cap and `PREFIX=4`: `run-b70-qwen38` (`MAX_VRAM_GB=48` since the evening of
    2026-12-28, 40 since 2026-12-30), and since 2026-12-29 `run-b70-inkling` with 40, `run-b70-qwen4` and
    `run-b70-muse` with 36. Until
    2026-12-28 only `run-b70-inkling` had one (D6: the others none) and `run-b70-muse` left the host 9 GiB that way:
    the raised score is what stood between them and a repeat, and the engine's `auto` sizing of the prefix cache is
    not to be trusted uncapped on a machine with a desktop on it.
- **2026-12-29 00:19: the machine ran out of memory, by a system upgrade beside a capped engine.** `arch-update` was
  building in a terminal (`paru`, `makepkg`, a 2.7 GiB `blood` build process and its compilers) while the port served
  Qwen3.8-27B at `run-b70-qwen38`'s defaults: 48.4 GiB of `GPUActive`, the host left 8.9-9.4 GiB. The kernel's OOM
  killer took `b70-serve` (`oom_score_adj` 1000: the designed victim), systemd marked `b70-qwen38.service` failed, and
  the desktop stayed. A `run-bline` started as a refusal test two minutes before was still inside `engine-running`
  (one pass forks a `readlink` a process: 1.2 s at load 3.7 with 578 processes, minutes under that build), found no
  engine once the port was gone, and started B-Line into the freed memory; it was stopped by one SIGTERM and the port
  restarted in its unit. Two rules stand the firmer for it: the refusal test is made with a copy of `sleep` named
  like an engine, never with a real one; and no package upgrade or other build beside an engine, whose prompt pass
  ran at 142 tok/s against 560 while that build held the CPU.
- **2026-12-29 01:30: the driver reset the card's compute engine under a request: the fourth GPU fault on record,
  the first of the port's own: the wide projection read past its tap staging (fixed 11:12; `port-b390-notes.md`,
  "The wide projection read past the tap staging").** The port served
  Qwen3.8-27B in `b70-qwen38.service` (cap 48, `PREFIX=4`, context
  150,016) and had answered two cold prompts; then a request of 8,554 ids restored 4,096 rows from the host prefix
  cache (`kv_bytes 268435456`, 12.6 ms: a 499-id side request just before had given the slot's pages back) and
  prefilled the remaining 4,458. 8.3 s in, about where that pass ends, `b70-serve` logged `FATAL:
  ZE_RESULT_ERROR_DEVICE_LOST in zeCommandListHostSynchronize` (the unit's journal). The kernel journal at
  01:30:14.64: 134 fault records over 64 distinct pages, every one `VM_NOT_IN_FAULT_MODE`, ASID 49, `ccs`, a read:
  the first and the last 4 KiB page of every even row, rows 0-62, rows 51,200 B apart from `0x0000d5613e000000`
  (the dump under `/tmp/opencode/`, 2026-12-29 02:26, gave the same count), then "Engine reset: engine_class=ccs",
  "Timedout job ... in b70-serve", and a coredump at `/sys/class/drm/card1/device/devcoredump/data` (root only;
  still there at 02:04).
  A row of 51,200 B is the DFlash tap staging's (`5 taps x 5120 x bf16`, `df_taps`), and the address was its end:
  the heap is a bump allocator, and the staging, 200 MiB, sits at `0xd56131800000` in every start (a preload that logs
  the Level Zero memory calls, `l0memlog.so`, said so at 10:47). `prefill_runs` stages a pass's rows at the pass's own
  row and the wide projection reads them through `gemm_l0`, whose rows are padded to 256: a whole 4,096-row chunk
  whose projected rows end at the chunk's last row and are not a multiple of 256 reads up to 255 rows past the
  staging, into unallocated addresses. The writes stop at row 4096, so no write fault was ever seen. Narrow: the
  pass must end within the drafter's 2,048 ids past the whole chunk and off the 256 boundaries; days of 32k-id
  prompts never met it. It needed no restore: 11:06, on purpose, a cold 12,960-id prompt reset the card the same
  way (128 pages from the same address). `TapVerifyDims::prefill_taps_bytes` gives the staging 255 rows more since
  the build of 11:12 (the TP and Qwen4 stagings had them all along); that prompt and the restore shape answer on
  it with no fault line. The card came back without a reboot each time.
  `scripts/b390-port/restore_tail_repro.sh` makes the three requests on purpose.
- **2027-01-02 01:53: three engines started at once, by a refusal test typed by hand.** The test of a new launcher
  was one command line: a copy of `sleep` named `lunatic-local` was started, an edit that was to teach
  `engine-running` its name failed its own check, and the line went on regardless. The lock listed nothing, and the
  loop that was to show every launcher refusing ran `run-lunatic`, `run-strata` and `run-sglang` for real, each with
  its output cut after one line, and stopped only when the SGLang server came up in the lock and the last two
  launchers refused. lunatic-local died at once on its closed output; Strata loaded (25.5 GiB on the GPU) beside
  SGLang's start and was stopped by its rule, gone 2 s after one signal; the SGLang server was signalled 1 s into its
  load and went. No kernel fault line, the desktop untouched, `GPUActive` back to 1.6 GiB within the minute: luck, not
  design. The rule of 2026-12-29 stands and now has a tool: `bin/refusal-test` runs no launcher unless the lock lists
  its fake, and never kills one that fails to refuse.
- **2027-01-02 00:16: a test copy of `sleep` overwrote Strata's private Python.** For a refusal test a copy of `sleep`
  named like the engine was made at a path where a link of that name to the Terminal's Python stood from an earlier try,
  and `cp` followed the link: the Terminal's `python3.12` became `sleep` (59 KB). Nothing of the GPU's; found by its
  symptom at 00:17 and cured by its installer, which unpacks the archive anew. Refusal tests are made by
  `bin/refusal-test`, in a directory of its own.
- **2027-01-02 01:33–01:41: a file fetcher beside a running engine.** The first form of
  `scripts/models-store/fetch_files.py` (under `/tmp` then) read each fetched file whole to hash it, and while Strata's
  round ran it held 19.6 GiB of the host's: `MemAvailable` 10.7 GiB beside Strata's 22.4 on the GPU. No harm came, by
  the same luck as at 01:53; it was stopped as soon as seen, and the script hashes in 8 MiB steps now. The rule of
  2026-12-29 00:19 covers it: nothing heavy beside an engine.
- **Qwen4's 42 GB pack is not all on the GPU.** The experts (16.7 GB, int4) and the trunk (6.7 GB) are, with the
  step's buffers and the recorded graphs; the 21.1 GB engram table stays on disk (`XEN_PLE_RESIDENT=0`, the
  launcher's default) and is read per step through the page cache. `XEN_PLE_RESIDENT=1` would copy it into host RAM,
  and its load is then refused below the table plus 8 GiB available.
- **The prefix cache** is described as "up to 129 snapshots of 63.4 MiB in 7.98 GiB of pinned host memory", yet the
  host lost only what `GPUActive` gained (30.1 against 29.8 GiB in the first start): it is not taken at load.
- **After a stop** the server's memory sits in `GPUReclaim`: 30-33 GiB after a Qwen4 start, 17-21 GiB after Muse.
  Drain before the next large load.
- The engine's page on `MemAvailable`: "drops as pages are touched, not when Level Zero allocates them, so an
  allocation not yet written (a fresh KV pool) is not in a later reading; the margin covers that."
- **The vision tower (2026-12-29, `--vision 1` in every launcher):** loaded after the model, in the margin's reach like
  the rest: Qwen4-35B-A3B 1.012 GiB a card at B-Line's own 1,048,576 pixels (measured before the launchers took
  `--vision-max-pixels 4194304`), Qwen3.8-27B 1.949 GiB at the launcher's 4,194,304, Muse Glimmer 1.5 1.939 GiB (0.000
  on the host), Inkling 2 Mini 0.34 GiB. The host was left 15.0, 17.8, 27.9 and 21.6 GiB after each image check
  (`MemAvailable`; `engines.md`, "Images" under B-Line). With the GPU tower the server says it disables its SYCL
  step/draft graphs; on Qwen3.8-27B the same prose prompt decoded at 10.8 tok/s with the tower off and 10.3-10.9 on.

## SGLang's, in Sybil's recipe (`run-sglang`)

Read on 2027-01-01 (`engines.md`, "Sybil Solutions' SGLang XPU recipe"). The server plans by nothing on this machine:
its accounting on XPU is the device's total by torch's count (58.05 GB) less what torch allocated, and the driver's
allocations, nearly all of the footprint, are outside it ("avail mem=42.45 GB" with the recipe's pool in, while 12 GiB
were available). What sizes
a start is `--max-total-tokens`, the launcher's `MAX_TOKENS` (262,144; the recipe's own 1,052,672), and the footprint
is the kernel's to read:

| KV pool | resident on the GPU | GPUActive | MemAvailable |
|---|---|---|---|
| 262,144 tokens, with the draft | 24.31 GiB | 25.90 GiB | 20.3 GiB, from 49.7 (23:13, 23:16, 23:26) |
| 262,144, without the draft | 23.22 GiB | 24.80 GiB | 21.6 GiB, from 50.0 (23:29) |
| 1,052,672, as pinned | not read | 34.2 GiB at ready, 34.8 after a round | 11.3 GiB (23:22–23:25) |

"Resident" is the kernel's figure per DRM client (`drm-resident-gtt`), summed over the server and its workers from
`/proc/<pid>/fdinfo` (`scripts/measured-round/host.sh`, `gtt`). Sybil's watchdog counted wider, GTT plus anonymous
memory, and found 37.1–38.1 GiB at the last row on their machine. The pool the engine leaves behind at a stop (8.3–17.3
GiB of `GPUReclaim`) this engine takes itself at its next start: three passes of `gpu-reclaim-pressure` left 8.64 GiB in
place and the start went through (23:13). So no drain before this one. The recipe's rule for a stop, requests finished
first, is in `engines.md`.

## Strata's (`run-strata`)

Read on 2027-01-02 (`engines.md`, "Niko1221/Strata"). The engine sizes an integrated GPU's room as `MemAvailable` plus
`GPUReclaim` less `STRATA_UMA_HEADROOM_GIB` (6 by default; the launcher sets 10), and its own lines give the plan: on
Inkling-2-Mini SQ-20 at a 131,072 context, `KV=4256.0 MiB ... DevAlloc=22.53 GiB` on the default path (fp16 KV) and
`KV=2240.0 MiB ... DevAlloc=19.49 GiB` on its fast set (fp8 KV), 0.9 GiB more with the drafter; by the kernel's figure
for the engine's processes, 22.64, 19.61 and 20.51 GiB resident, MemAvailable 26.8–29.8 GiB from about 49.8. No cap
below the headroom. Its setup, asked for Qwen4-35B-A3B UD-Q4_K_XL, warned on its own: "needs about 47 GiB of memory in
all ... this PC has less". The pool it leaves at a stop (19.7–23.6 GiB) it took back at its next start, drain or no
drain, as SGLang does. Its stop is the server's: one SIGTERM, then a drain of up to 30 s for a request in flight.

## lunatic-local's (`run-lunatic`)

Read on 2027-01-02 (`engines.md`, "lunaroute/lunatic-local"). No cap and no flag of the `--max-vram-gb` kind. Its
`probe` plans an Intel iGPU against the Vulkan heap ("effective GPU budget 46.7 GiB"; `ttm.pages_limit`, 31.12 GiB here,
applied to AMD cards only) and `info` gives the plan: for Qwen4-35B-A3B UD-IQ4_XS at 131,072 tokens, one slot, "weights
19.72 GiB, kv 1.46, state 0.18, fixed 0.29; total 21.65 GiB / card"; at a start it prints "non-pool 32125 MiB, safe
budget 40869 MiB" with one slot and 28982 MiB with four, both wider than the kernel's figure. By the kernel
(`drm-resident-gtt` of its one process): 20.86 GiB resident with no drafter, 21.44 with DFlash-2, 26.95 with four slots;
MemAvailable 28.4, 27.6 and 22.2 GiB from about 49.8. A start takes 32–48 s. Its first load writes a re-laid-out copy of
the weights beside the model (20.5 GB more on disk). The pool it leaves at a stop (21–27 GiB) it takes back at its next
start, as SGLang and Strata do. Its stop is one SIGTERM, by its code after the engine lock, so a generation in flight
finishes first.

## OpenVINO GenAI's (`run-openvino`)

Read on 2027-01-02 (`engines.md`, "OpenVINO GenAI 2027.0 on its own"). No rule and no cap: the pipeline takes what the
folder and the context need, and the device's whole memory is what OpenVINO reports for it (62,350,426,112 B). By the
kernel (`drm-resident-gtt` of its one process): 19.8–21.5 GiB resident at idle, 26.3 GiB after a 32K prompt without the
draft model, 32.9–34.6 GiB with it (MemAvailable 8.3 GiB then, the least the host was left all night). A
continuous-batching pipeline allocates its cache up front (`SchedulerConfig.cache_size`, 6 GB tried) and on this model
fails on concurrent requests anyway. Its stop is one SIGTERM; the first form of the server had to be killed with the GPU
still, one idle connection holding its exit.

## cascadia's (`run-cascadia`)

Read on 2027-01-02 (`engines.md`, "labscommunity/cascadia"). On Linux it reads no budget and caps nothing, as the first
reading found. On Intel's Qwen3.8-27B int4 IR (15.97 GB): by the kernel 15.4–15.9 GiB resident at idle and 18.1 GiB
after a 32K prompt, MemAvailable 33–34 GiB from 49; ready in 7–24 s. Its stop is one SIGTERM, a graceful close.

## Monitoring tool: `~/local/bin/gpu-mem-status`

Read-only script; safe to run any time.

It reports:

- RAM: used/free/available/cached/anonymous, swap usage/backend, PSI memory pressure.
- GPU: `GPUActive`, `GPUReclaim`, combined GPU total, DRI clients by RSS.
- Inferzero estimate (history, kept by the tool: inferzero is removed and neither engine left plans by it):
  - system reserve (`max(4 GiB, RAM/8)`)
  - total cap (`RAM - reserve`)
  - **budget now** using current `MemAvailable`
  - **budget after reclaim** assuming `GPUReclaim` were fully freed
- Warnings when `GPUReclaim > 1 GiB` or swap is elevated.
- Top processes by RSS.

Idle output of 2026-12-28 at 20:33, after a reboot and with no engine running:

```text
System memory (62.24 GiB total)
  available        58.75 GiB
  swap used         0.00 / 0.00 GiB
GPU memory — UMA, shared with system RAM
  GPUActive         0.70 GiB
  GPUReclaim        0.39 GiB
  GPU total         1.09 GiB
Inferzero Linux-iGPU budget estimate
  system reserve     7.78 GiB
  total cap         54.46 GiB
  budget now        50.50 GiB
  budget after reclaim    51.00 GiB
```

## Pre-run checklist

```bash
~/local/bin/gpu-mem-status
~/local/bin/engine-running   # the engines running, with their pids; nothing if none
```

1. Ensure no other engine is running: one engine at a time on this shared-memory iGPU. Every launcher refuses while
   one runs (`engine-running` is the check, since 2026-12-28; `pool_gpu.sh` uses it too): stop the one that runs, by
   its own rule (item 5), and wait for it to be gone.
2. Check `MemAvailable`, `GPUReclaim` and swap; keep memory for the desktop and the driver.
3. Before every start of B-Line, drain the pool with `~/local/bin/gpu-reclaim-pressure`, not only when the budget
   looks low, and wait for its last line: B-Line plans on `MemAvailable`, which leaves the pool out. If a pass
   stops early, run it again. The port needs no drain: its engine counts the pool. Nor does SGLang (`run-sglang`):
   it took the pool left in it at its start, drain or no drain (2027-01-01, its section above). Nor does Strata
   (`run-strata`, 2027-01-02, its section below), nor lunatic-local, OpenVINO GenAI or cascadia (`run-lunatic`,
   `run-openvino`, `run-cascadia`: each took the pool back at its start, 2027-01-02).
4. Give the port's server a cap (`MAX_VRAM_GB`) wherever the model is large or the context long. Every port launcher
   has one by default since 2026-12-29 (`PREFIX=4` too); an uncapped start, with the context or the prefix cache left
   to `auto`, has twice run this machine out of memory (`memory.md`, the two OOMs). On 2.0.0 the planner spends what
   the cap leaves on prefill scratch: `MAX_VRAM_GB=48` held 51.5 GB and left the host 5.30 GiB with the server idle
   (2026-12-30 17:31, `scripts/b390-port/ctest/v2/launcher_check.out`); the launcher's default is 40 since that
   day: 42.9 GB held and 9.31 GiB left idle (18:10, `launcher_check_40.out`; `engines.md`, the port's "On 2.0.0"); on
   2.1.0 the same plan and 8.28 GiB left idle (2027-01-01 15:12, `ctest/v3/launcher_check.out`). On 2.2.0 the same
   plan and 5.74 GiB left available, with 21 GiB of the driver's pool still held from the tests before (2027-01-01
   17:37, `ctest/v4/launcher_check.out`).
5. Stop an engine by its own rule (`engines.md`, "Stopping it"): one SIGTERM when idle, never a kill while its GPU
   work is in flight.
6. After stopping tests, rerun `gpu-mem-status` to observe residual `GPUActive`/`GPUReclaim`.
7. No package upgrade or other build beside an engine: `arch-update`'s build took the host's last 9 GiB on 2026-12-29
   and the engine died for it (above, 00:19). And test a launcher's refusal with a copy of `sleep` named like an
   engine, never against a real one: the guard reads the machine as it is when its pass ends.
8. A `b70-serve` built before 2026-12-29 11:12 reads past its tap staging on a whole 4,096-row chunk followed by a
   pass end within 2,048 ids off the 256 boundaries, cold or restored, and the card resets (the 01:30 entry). The
   staging is 255 rows longer since; `scripts/b390-port/restore_tail_repro.sh` is the check of that shape.
