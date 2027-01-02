# Models and storage on this machine

Last updated: 2027-01-02.

> **2026-12-28: the GGUFs are gone.** xpu-serve, inferzero and XeMaya were removed at the user's request with every
> model only they read (`Qwen3.8-27B-GGUF/`, `Qwen4-35B-A3B-GGUF/`, `gemma-4-26B-A4B-it-qat-GGUF/`,
> `Qwen3.8-27B-DFlash2-q4/`), their pack cache (`~/.cache/xpu-serve`, 106 GiB) and `~/.inferzero` (18 GiB). What
> remains is what the port and B-Line read. The GGUF sections and the pack cache section below are history, and the
> scripts they name went too; `~/local/models` was about 248G until 2026-12-30 16:40, when every model moved to the
> store (next section): it is 212 KB of links and the cache layout now.

> **2027-01-02 12:33: the packs of the engines evaluated are gone**, removed at the user's request with only the two
> champion engines in mind: the six of "The store" below (`Ornith-1.5-35B-A3B-EXL3-4bpw`, the two
> `Qwen4-35B-A3B-GGUF-UD-*`, `Inkling-2-Mini-Strata-SQ-20` and the two `*-int4-ov`), Strata's packs under
> `~/local/packs/` and cascadia's import cache. Those paragraphs are history; their revisions and hashes stay, so the
> two fetch scripts bring each back. The whole account, the engines' binaries, the caches and the temporary files
> included, is "The cleanup of 2027-01-02" at the end of the store section. The store holds what the port and B-Line
> read: 23 directories, 239 GB.

## The store `/opt/ml-models` (every model since 2026-12-30 16:40)

Every model both engines read is in `/opt/ml-models/` (`smart:ml-models`, `2775`; the group holds `smart` and `senya`,
and the files there are world-readable): the eight B-Line packs since 12:15 ("B-Line's packs") and, since 16:40, the
fifteen directories of the port: `Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ` (20.05 GB) with its DFlash 2 and DSpine
exports, `Qwen4-35B-A3B-W4A16-g64-AutoRound-GPTQ` (43.27 GB) with its two drafters and the `for-b70-serve` copy,
`Muse-Glimmer-1.5-30B-INT4` (16.05 GB) with its assistant, `Inkling-2-Mini` (20.19 GB) with both DFlash 2 drafters,
`d1-2B`, `d1-Omni-2B` and `tokenizer-only`: 115.9 GB, 303 files. `/home` and `/opt` are two subvolumes of one btrfs,
where a rename is refused (`Invalid cross-device link`), so each directory went by reflink (`cp -a --reflink=always
--no-preserve=ownership`: the same data, no second copy; 32 s in all), every file verified by sha256 against an
inventory taken before anything moved (`scripts/models-store/inventory-20261230-before.tsv`), the original removed and
a link left at its path. `~/local/models/<name>` is a link to `/opt/ml-models/<name>` for every one of them, so the
launchers, the chains and the 240 places that name the old paths find their files unchanged; the HF cache layout's
fifteen `snapshots/<revision>` links point at the store (the z-lab DFlash 2 one had been dangling since the 12:15 move,
and four of the day's tests aborted on it, "snapshot incomplete (no config.json)").

**For an engine evaluated, 2027-01-01:** `Ornith-1.5-35B-A3B-EXL3-4bpw` in the store (19.83 GB, 19 files;
`ultimatechris/Ornith-1.5-35B-A3B-EXL3-4bpw` at `6507c778b466b78eaaad0d7d552f98625bd97881`, fetched by
`scripts/b390-bline/fetch_pack.sh` from 22:14 to 22:44, every file by the Hub's own hash;
`~/local/models/Ornith-1.5-35B-A3B-EXL3-4bpw` links to it): Qwen4-35B-A3B's family (`qwen3_5_moe`: 40 layers, 256
experts with 8 active, full attention every fourth layer, a vocabulary of 248,320) and its tokenizer, another
fine-tune in EXL3 at 4 bits with a 6-bit head and a one-layer MTP. Neither engine kept here reads it; SGLang does,
through trellis-serve's exl3xpu (`engines.md`, "Sybil Solutions' SGLang XPU recipe"; `benchmarks.md`, its section).

**The same night, for the engines evaluated after Strata** (2027-01-01 23:35 to 2027-01-02 02:57), each with its link
in `~/local/models/`:

- `Qwen4-35B-A3B-GGUF-UD-Q4_K_XL`: `unsloth/Qwen4-35B-A3B-GGUF` at `e1bd2361e113c6445bcacb4f1f9c8b99e46a2dda`, its
  root's files (the three vision projectors and the imatrix, 3.7 GB) and `UD-Q4_K_XL/` (two shards, 25.1 and 11.5 GB;
  34.10 GiB), by `scripts/b390-bline/fetch_pack.sh`, 23:35–00:12, 9 of 9 by the Hub's hashes. Strata's engine for this
  card does not read it (`engines.md`, "Niko1221/Strata").
- `Qwen4-35B-A3B-GGUF-UD-IQ4_XS`: the same repository and revision; `UD-IQ4_XS/` (the model, 20.5 GB, and the PLE
  table in its second shard, 11.5 GB) and `MTP/dflash-Qwen4-35B-A3B-Q4_K_M.gguf` (0.24 GB), three named files by
  `scripts/models-store/fetch_files.py` (which takes a list where the other script would take a whole root), each by
  the Hub's hash, 00:52–01:46. lunatic-local's first load wrote a re-laid-out copy of the weights beside the shard
  (`…-00001-of-00002.qsc`, 20.5 GB) and one of the drafter (229 MB): the same weights in another layout, so the disk
  holds them twice. For lunatic-local (`engines.md`, its section).
- `Inkling-2-Mini-Strata-SQ-20`: Strata's own pack (`strata-engine/Inkling-2-Mini-Strata` at `5623ceb47d7a…`:
  `Inkling-2-Mini-SQv2-20.strata`, 19.37 GB, "bit-exact lossless native SF4+MX8", and `Inkling-2-Mini-Vision-v2.strata`,
  0.64 GB) with `dflash2.safetensors` (0.55 GB; `strata-engine/Inkling-2-Mini-DFlash2` at `04ecd36faef7…`), each by
  the size and the SHA-256 that Strata pins (`strata_control/inkling_family.py`), 00:26–00:43. Not the release's pack
  as the port and B-Line serve it.

- `Qwen4-35B-A3B-int4-ov`: Intel's `OpenVINO/Qwen4-35B-A3B-int4-ov` at `229407d7251ede6aee358a1bc2930b81673905eb`
  (modified 2026-12-18), 29 files, 31.7 GB: the language model 19.69 GB, the n-gram embeddings 10.56, the text
  embeddings 0.51, an MTP draft model 0.47, the vision tower and merger 0.44; by `scripts/b390-bline/fetch_pack.sh`,
  02:19–02:42, 29 of 29 by the Hub's hashes. For OpenVINO GenAI 2027.0 on its own (`engines.md`, its section).
- `Qwen3.8-27B-int4-ov`: Intel's `OpenVINO/Qwen3.8-27B-int4-ov` at `52254644d633bf2b9feb93d4468f59ecb615b466`
  (modified 2026-12-21), 26 files, 15.97 GB; the same script, 02:44–02:57, 26 of 26 by the Hub's hashes. For cascadia's
  default engine (`engines.md`, its section).

**Nothing is stored twice** (`model_dedupe.py` over the inventory; `inventory-20261230-after.tsv` is the proof: no file
of 1 MB or more shares its bytes with another path except as one inode). Fifteen paths whose bytes were in more than
one directory are one inode by hard link, 10.76 GB fewer: the tokenizers too (Qwen3.8's, 20 MB, at three paths;
Muse's, 28 MB, at three; Inkling's, 26 MB, and its `tiktoken`; Qwen4's `tokenizer-compat`, 13 MB, at three), each kept
where the pack that had it was:

| the file | kept in | linked from |
|---|---|---|
| Qwen3.8-27B `model-00007-of-00007.safetensors`, 2,543 MB | the uncensored pack | the stock pack, the port's export |
| Qwen3.8-27B `model-00006-of-00007.safetensors`, 2,543 MB | the stock pack | the port's export |
| Qwen3.8-27B `model_extra_tensors.safetensors`, 849 MB | the stock pack | the port's export |
| Qwen3.8-27B `model-00005-of-00007.safetensors`, 699 MB | the uncensored pack | the stock pack |
| Qwen4-35B-A3B DBlaze-V4 `model.safetensors`, 790 MB | `Qwen4-35B-A3B-B-Line-DBlaze-V4` | the `for-b70-serve` copy |
| Inkling-2-Mini's MTP head, 636 MB | B-Line's Inkling pack, as `mtp/dflare.safetensors` | the port's release |

Files under 1 MB are left as files: a config edited in one model must not change another. What stays in more than one
form is not the same bytes: Qwen3.8-27B as the port's GPTQ export (the tests' snapshot: 85 family tests and the golden
ids), B-Line's stock pack (`run-bline-qwen38`'s `MODEL=` for Qwen's own weights) and the uncensored pack (served);
Inkling's and Qwen4's DFlash 2 as the BF16 releases and as the W4A16 exports, both named by tests.

`scripts/b390_test_models_dl.sh` downloads into the store since then and makes the `~/local/models/<name>` link. The
store lies in the root subvolume, which snapper snapshots (`/.snapshots`, the `root` config, an hourly cleanup timer),
until 2026-12-31 01:32-01:36, when it became a subvolume of its own (`scripts/models-store/make_subvolume.sh`, run
by the user: the tree copied by reflink with the hard links kept, every file, mode, group and link group verified
against a fresh inventory before the swap, 624 of 624, and the 46 links that name the store after; a dry run and the
copy-and-verify half had been exercised the day before), so from the next snapshot on, snapshots of `/` leave the
store out. That run lost the root's setgid bit (inode 256, `smart:ml-models`, but `775`: `cp -a` re-applies the
source root's mode as the copying user, and the kernel silently drops setgid for a caller outside the file's group):
You restored it at 01:39 (`sudo chmod 2775`; read at 01:5x: `2775`, and a file dropped in by a session outside the
group gets `smart:ml-models` again), and the script sets the mode after its copy since. Before the
subvolume, `df` gained about 5 GiB when the links were made, the four replaced copies that had been the port's,
while the six store originals they point at (6.68 GB) did not come back at once: a snapshot taken before the links
holds them until the cleanup drops it (not looked into: listing the snapshots wants root). `/home` has no snapper
config, so the port's old copies are gone. `scripts/models-store/` holds the four tools: the inventory, the duplicates
report, the move, the dedupe.

## The cleanup of 2027-01-02

At the user's request, 12:33–12:39, in two steps: first the temporary files, the build caches, the clones and the packs
that only the engines evaluated read, then those engines' images and binaries. The port and B-Line were left as they
were, no engine ran, and each path was checked for what it was and who owned it before it went. What went:

- **The six packs only the engines evaluated read**, from the store, with their six links in `~/local/models/`: 172 GB
  by `du` (`Ornith-1.5-35B-A3B-EXL3-4bpw` 19G, `Qwen4-35B-A3B-GGUF-UD-Q4_K_XL` 38G, `Qwen4-35B-A3B-GGUF-UD-IQ4_XS` 50G
  with its `.qsc` copy, `Inkling-2-Mini-Strata-SQ-20` 20G, `Qwen4-35B-A3B-int4-ov` 30G, `Qwen3.8-27B-int4-ov` 15G). No
  file of them shared an inode or a link with a kept one (read before: none with a second link, no link out of the six,
  none into them). The store went from 408G to 239G: the 23 directories the port and B-Line read, each named by a
  launcher, by the port's sources or by B-Line's links.
- **Strata's two converted packs** under `~/local/packs/` (459 MB: `qwen4-35b-a3b-ud-q4_k_xl`, `inkling-2-mini-sq-20`;
  the directory went with them) and its profile under `~/local/models/qwen4-35b-a3b/`.
- **The five engines' images and installs:** in Kiri, `ornith-b390-recipe` (10.3 GB by its count) on SGLang's
  `lmsysorg/sglang@sha256:e4e10d66…` (10.2 GB), and `kiri-buildtest` on `alpine:3.21` (10 MB, test images of the same
  builder session); `~/.local/share/strata` (1.3 GB, with the links `~/.local/bin/strata` and `~/.cache/strata-serve`),
  `~/.local/share/openvino-notes` (543 MB, the nightly's private Python), `~/.local/share/cascadia` (322 MB) and
  `~/.local/share/lunatic-local` (184 MB). Kiri's own count, which lags its deletions, read 26.6 GB for twenty minutes
  after, then 261.7 MB at 13:00: its builder, the `moby/buildkit` image, a 1.7 MB state volume and a stopped container.
  `kiri storage reclaim` has nothing to do on Linux, where Kiri writes to the host filesystem directly (its words).
- **Caches:** cascadia's import cache `~/.cache/cascadia/` (15 GB, a second copy of its weights) and its build
  directory `~/.cache/cascadia-target` (499 MB); SGLang's kernel cache `~/.cache/sglang-xpu` (1.3 GB); Kiri's build
  cache for the recipe image (12.56 GB of records by `buildctl du`, pruned in Kiri's builder, whose state volume went
  from 20.96 GB to 1.7 MB).
- **Temporary files and clones:** everything under `/tmp/opencode` (5.0 GB on the tmpfs: the clones of every engine
  evaluated, their builds, and such of the logs and clones as the Evidence lines of `engines.md`, `xmx.md`,
  `arc-ecosystem.md` and `port-b390-notes.md` name; the directory stays, as
  `bin/refusal-test` makes its own there), and 226 entries that test runs had left in `/tmp`, the port's for the most
  part. Before it went, the one source of the port's that had no copy in this repository, `l0memlog.c`, was copied to
  `scripts/b390-port/`.

`/` had 299 GB free before and 504 GB after (`df`: 521G to 315G used); `/tmp` went from 5.2G to 36M. Left in place on
purpose: Kiri and its builder (the machine's `docker build`: the `moby/buildkit` image, its container and state
volume); the OpenVINO packages of the system, installed explicitly on 2026-12-21, before these notes, and
`onednn-sycl-bin`, which B-Line links (`libdnnl.so.3`); the port's cache `~/.cache/b70-ocloc` (2.0G); the OpenVINO
compiler cache `~/.cache/neo_compiler_cache` (426M, with entries from 2026-12-24 on, before any of the five ran); the
package caches of the system (`~/.cache/paru` 4.9G, `pip` 205M, `zig` 61M); and the worktree of the port's closed pull
request #46 (`~/local/src/intel-arc-inference-server-pr`, read closed on 2027-01-02). The two paragraphs above that
name the six packs are history: their revisions and hashes stay, so `scripts/b390-bline/fetch_pack.sh` and
`scripts/models-store/fetch_files.py` bring each back. The launchers of the five (`bin/run-sglang`, `run-strata`,
`run-lunatic`, `run-openvino`, `run-cascadia`) and their scripts under `scripts/` stay as the record of how each was
built and run, and run nothing: the engines they named are gone (`engines.md`).

## Qwen3.8-27B

The GGUFs of this model (the first three subsections) were removed on 2026-12-28 with the engines that read them;
the export in the last subsection is what the port reads, and B-Line's pack of the model is under "B-Line's packs".

Source repository of the GGUFs: `unsloth/Qwen3.8-27B-GGUF`.

| Quant | GGUF path | File size | SHA-256 |
|---|---|---:|---|
| `Q8_0` | `~/local/models/Qwen3.8-27B-GGUF/Q8_0/Qwen3.8-27B-Q8_0.gguf` | 29,047,086,048 bytes (~29.05 GB) | `a680f44a06920e5d689774823782006aa3acc8db95750323373b24139b67e348` |
| `Q4_0` | `~/local/models/Qwen3.8-27B-GGUF/Q4_0/Qwen3.8-27B-Q4_0.gguf` | 16,056,478,688 bytes (~16.06 GB) | `ede16c7b36e578ca87a8c70e011e4b4633a32c831c0ce76d0f474582384e671d` |
| `UD-Q6_K` | `~/local/models/Qwen3.8-27B-GGUF/UD-Q6_K/Qwen3.8-27B-UD-Q6_K.gguf` | 21,980,441,504 bytes (~21.98 GB) | `6cac55f876015d6d4b94b1656d23f79f424ac9b583652aedf0633dba116576a8` |

Both hashes are recorded in `~/local/models/Qwen3.8-27B-GGUF/SHA256SUMS`; the `UD-Q6_K` one (the Hub's LFS oid, checked by
`scripts/q6/q6_dl.sh` at revision `4af51b35` of the repository, 2026-12-28) is not in that file.

### Model properties observed with `gguf_dump`

- Architecture: `qwen35`, 65 blocks (`block_count=65`)
- Context length: **262,144** tokens
- Embedding length: 5,120; feed-forward length: 17,408
- Attention: 24 query heads, 4 KV heads; key/value length 256
- MTP: `nextn_predict_layers=1`; MTP tensor names include `blk.64.nextn.*`
- **Both Q8_0 and Q4_0 embed the MTP head**, so xpu-serve/inferzero need no separate draft file.
- **What each file holds, read from the GGUF headers (2026-12-28):** `Q8_0` is pure Q8_0 (506 tensors, 100 % of the
  values; 360 small F32). `Q4_0` is a mixed quant: Q4_0 86.9 % of the values (352 tensors), Q5_K 5.5 % (48), Q4_1
  2.6 % (8), one Q6_K tensor 4.7 %, one Q8_0, 456 F32. `UD-Q6_K`: Q6_K 61.5 %, Q5_K 29.3 %, Q8_0 9.2 % (866 tensors).
- KV cache at f16 is about 64 KiB/token (16 attention layers × 4 KV heads × K/V 256).
  - With `--kv-dtype i8`, full 262,144 context reserves about **8.6 GiB** of KV cache.
  - At `CTX=65536`, i8 KV is about **2.2 GiB**.

### Practical quant choice

- **Q4_0** leaves enough RAM for xpu-serve's pack mapping/copy plus 8.6 GiB KV at full 262,144 context
  on this 62 GiB UMA machine.
- **Q8_0** is nearly twice the weight size. At `CTX=262144`, xpu-serve could not fit the pack copy,
  device weights, and KV cache; testing ended in kswapd allocation stalls/hang. Default launcher uses
  `CTX=65536` (~2.2 GiB KV) for Q8_0.
- **UD-Q6_K** (21.98 GB): read by xpu-serve and inferzero, not by the port or B-Line (neither reads a GGUF, and the
  port has nothing between int4 and int8). Measured 2026-12-28: 19-22 % below the Q4_0 on xpu-serve and 35-42 % on
  inferzero, which loses its resident copy with it; every row 14-56 % under the champions (`benchmarks.md`, "Q6_K
  against the Q4_0"). Not a choice for this machine.

### The same model as intel-arc-inference-server's export (installed 2026-12-24)

- Repository `urakozz/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ`, revision
  `84575a18f209992ef96d819b31f924b489e3d55d`: 19 files, 20.05 GB, in
  `~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/`. GPTQ int4, groups of 64, symmetric;
  `model_type` `qwen3_5`, 64 layers (48 GDN, 16 full attention), 2,399 tensors in 8 shards. The model's
  MTP head is in the checkpoint (15 tensors, 0.85 GB), so `--spec mtp` needs nothing else; 333 visual tensors
  are skipped by the text server.
- Downloaded with `~/local/inference/scripts/b390_qwen38_dl.sh` (resumable, `--dry-run`): a file is accepted
  only when its byte size and SHA-256 match (Hugging Face's LFS oids; the smaller files hashed from the
  revision). `SHA256SUMS` in the directory lists all 19. The repository's superseded 4-shard set
  (`*-of-00004.safetensors`) is left out.
- Only intel-arc-inference-server reads it. It is not a GGUF, so xpu-serve, inferzero and XeMaya could not, and the
  port cannot read a GGUF: while both were on disk the model was there twice (43 GiB as GGUF, 19 GiB as GPTQ); since
  2026-12-28 it is there once, as GPTQ.
- Hugging Face cache layout, 8 KB: `~/local/models/hf-cache/hub/models--urakozz--Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/`
  holds `refs/main` (the revision) and `snapshots/<revision>`, a symlink to the directory. With
  `HF_HOME=~/local/models/hf-cache` a repo id, the tokenizer and a drafter resolve without anything in
  `~/.cache/huggingface`.
- Its DFlash 2 drafter (installed 2026-12-24): `urakozz/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound`, revision
  `8b58c1308b0781e860872bf44e1a7ff413be3e1d`, 5 files, 1.22 GB, in `~/local/models/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/`
  (`~/local/inference/scripts/b390_qwen38_dflash_dl.sh`, `SHA256SUMS` in the directory). A 5-layer
  `DFlash2DraftModel` that lets the engine draft up to 7 instead of 3. It has the same cache layout under
  `~/local/models/hf-cache/`, so the server's `--spec auto` takes it by itself.

## Qwen4-35B-A3B (other installed model)

The GGUF below was read by `run-inferzero`, `run-xpu-serve` and `run-xemaya`, all removed with it on 2026-12-28
(history):

- `~/local/models/Qwen4-35B-A3B-GGUF/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf`
  (20,516,282,464 bytes)
- `~/local/models/Qwen4-35B-A3B-GGUF/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf`
  (11,520,258,240 bytes)
- Hashes in `~/local/models/Qwen4-35B-A3B-GGUF/UD-IQ4_XS/SHA256SUMS`

The detailed tuning notes in this directory primarily concern Qwen3.8-27B.

**It was verified working under XeMaya 0.3.1 on the B390** (2026-12-23) and under xpu-serve 0.4.0.
On the same text xpu-serve was faster (prefill ~750–790 vs ~325–350 tok/s; drafted decode
~43.5–44 vs ~34–36 tok/s; XeMaya's figures are with the engine's large default prompt chunk,
its launcher's then default being a 4K one), so `run-xpu-serve` was the speed choice and `run-xemaya`
the alternative (see `benchmarks.md`). Since 2026-12-27 the port serves it fastest (`~/local/bin/run-b70-qwen4`, on
the W4A16 GPTQ export, kept), B-Line second, on its own 42 GB int4 pack (`~/local/bin/run-bline`):
"B-Line's packs" below, and `benchmarks.md`.

## B-Line's packs (installed 2026-12-27/28)

B-Line reads its own safetensors packs, not GGUF (`engines.md`, "B-Line"). All were fetched with
`~/local/inference/scripts/b390-bline/fetch_pack.sh` (curl alone, four files at a time; since 2026-12-30 it and
`verify_pack.py` take `REPO_ID@REVISION`, a commit hash for a pack these notes record) and checked file by file
against the Hub's own hashes (`verify_pack.py`: the sha256 of each large file, the git blob id of each small one):
65 of 65, 138 of 138, 18 of 18 and 5 of 5 match.

**Where they live since 2026-12-30 12:15:** the eight folders in the store `/opt/ml-models/` (`smart:ml-models`,
`2775`; the group `ml-models`, GID 945, holds `smart` and `senya`), moved from `~/local/models/b-line/` and
`~/local/models/Qwen3.8-27B-DFlash2` in 143 GB, instantly (a reflink: `/home` and `/opt` are two subvolumes, which a
rename cannot cross; "The store", above); the paths below are links there since
(`~/local/models/b-line/<name>`, DFlash 2 under `b-line/` as well, where `bench_quick.sh` expects it), so
every launcher, chain and the fetch recipe find their files unchanged. The package's service reaches them through its
own links, `/var/lib/xenithium/<name>` (`engines.md`, "The service in the package").

- `~/local/models/b-line/Qwen4-35B-A3B-B-Line-int4/` (`nxtlvltech/Qwen4-35B-A3B-B-Line-int4`: 42 GB, 65 files).
  The routed experts int4 g128 round-to-nearest (`experts-L00..39`, 16.7 GB); the engram table int8
  (`ple-int8-00..07`, 21.1 GB), which stays on disk; the rest BF16 on disk and int8 per row in the engine
  (`trunk-00/01`, 6.7 GB); the model's own MTP drafter (`runtime/mtp-int4-vhead`, 0.5 GB); a tokenizer under
  `tokenizer-compat/`. The pack's own `SHA256SUMS` fails on one file, `README.md`: the readme was edited after the
  sums were written, and its blob is the Hub's current one.
- `~/local/models/b-line/Muse-Glimmer-1.5-30B-B-Line/` (`nxtlvltech/Muse-Glimmer-1.5-30B-B-Line`: three of its
  folders, 34 GB, 138 files). `W4-g32` (15.0 GiB, the standalone 4-bit pack), `QAT-g256` (13.4 GiB, Meta's INT4 QAT
  g256 overlay, which the server finds beside the model folder), `DBlaze-P8` (5.2 GiB, a BF16 drafter the engine
  quantises at load). This pack ships no `SHA256SUMS`.
- `~/local/inference/scripts/b390-bline/prompts/muse/` (2026-12-28; made here, nothing downloaded): the port's golden
  Muse prompts (`tests/golden/prompts/muse_prose`, `muse_code`, `muse_cjk`, `muse_long` of its clone) under the
  comparison's names `prose`, `code`, `cjk`, `long` (3,240 ids), their text by the port's `/detokenize` (it
  tokenizes back to the same ids), and `long32k.ids`: the Qwen3.8 comparison's 32K text under Muse's tokenizer
  (29,946 ids). The profile `muse` reads them (`compare_port.sh`).
- `~/local/inference/scripts/b390-bline/prompts/inkling/` (2026-12-28; made here): the same five texts as
  `prompts/muse` under Inkling's tokenizer, by the port's server (`/tokenize`; they round-trip): prose 50 ids, code 76,
  cjk 46, long 3,940, long32k 33,862. The profile `inkling` reads them.
- `~/local/models/b-line/B-Line-Mini-Inkling-2-Mini/` (`nxtlvltech/B-Line-Mini-Inkling-2-Mini` at `4cf2f582`,
  Apache-2.0; 2026-12-28): two of its subfolders, 53 files, 19,328,688,189 bytes (18.00 GiB), all matching the Hub's
  hashes. `B70-B60-NVFP4-MXFP8-Q8/` (49 files, 17.41 GiB): B-Line's pack of Inkling-2-Mini for 24-32 GB cards, the
  release's NVFP4 and MXFP8 expert codes (20 and 4 layers) in a Q8_0 trunk, with `mtp/dflare.safetensors` (the
  release's own head, bit-exact) and `vision.safetensors`; `DBlaze-FT-V4/` (4 files, 0.59 GiB): B-Line's fine-tune of
  that head (`mtp.safetensors`, the same 54 tensors, no config). Each folder's `SHA256SUMS` matches on every file but
  its readme.
- `~/local/models/b-line/Qwen4-35B-A3B-B-Line-DBlaze-V4/` (`nxtlvltech/Qwen4-35B-A3B-B-Line-DBlaze-V4` at
  `99772ed0`, Apache-2.0: 754 MB, 6 of its files, all matching the Hub's hashes; `model.safetensors` sha256
  `9cc406cf0844…` as its page says). B-Line's retrain of RadixArk's DFlash 2 drafter for Qwen4-35B-A3B (5 layers,
  395M parameters, BF16), its default drafter for the model from v1.5.11 on. Its two GGUF copies were not taken:
  neither engine reads GGUF drafters. `~/local/models/Qwen4-35B-A3B-B-Line-DBlaze-V4-for-b70-serve/` is the same
  weights (a hard link) with a `config.json` without `"quantization_config": null`, which the port's loader refuses
  (`WHY-THIS-COPY.txt` beside them).
- `~/local/models/b-line/Qwen3.8-27B-W4A16-AutoRound/` (`dbirks/Qwen3.8-27B-W4A16-AutoRound` at `1f05c441`,
  Apache-2.0: 18 files, 18.14 GiB; 18 of 18 match; installed 2026-12-27 for `run-bline-qwen38`). Intel AutoRound's
  W4A16 quantisation of `Qwen/Qwen3.8-27B` in the compressed-tensors layout (`pack-quantized`): int4, groups of 128,
  symmetric; `lm_head`, the `in_proj_a` / `in_proj_b` matrices and the vision tower unquantised; the model's own MTP
  layer in the checkpoint (`mtp.*`), which B-Line serves as its MTP drafter. The engine refuses the port's export of
  the same model (above): for this model it takes groups of 128 only, and that one has 64.
- `~/local/models/b-line/Qwen3.8-27B-Uncensored-W4A16-AutoRound/`
  (`noon-at-cgn/Qwen3.8-27B-Uncensored-W4A16-AutoRound` at `5ad55247`, Apache-2.0: 19 files, 18.12 GiB of shards,
  19G by `du`; 19 of 19 match; installed 2026-12-29). The pack above's scheme (its `model.safetensors.index.json` is
  byte-identical to dbirks': the same 1,999 tensors in the same shards), quantised from
  `orcarouter/Qwen3.8-27B-Uncensored` instead of Qwen's weights: a build that removes one refusal direction (Arditi)
  from the base model's 131 residual writers, MTP head included, and the independent audit's pick for this model
  (abliterlitics.dev/models/qwen38-27b, 2026-09-06). Read from the shards' headers against the dbirks pack
  (2026-12-29): the 333 `model.visual.*` tensors are BF16 and byte-identical to the stock pack's; the 15 `mtp.*`
  tensors are BF16, and only `mtp.layers.0.self_attn.o_proj.weight` and `mtp.layers.0.mlp.down_proj.weight` differ
  from stock; `embed_tokens.weight` differs; all 400 packed projections (`weight_packed` I32, `weight_scale` F16) were
  quantised anew, so their codes differ from stock's everywhere, the edited `o_proj`, `linear_attn.out_proj` and
  `mlp.down_proj` included. `chat_template.jinja` and `processor_config.json` are byte-identical to dbirks'; the folder
  also carries `preprocessor_config.json`, which dbirks' lacks. `run-bline-qwen38`'s default pack since 2026-12-29
  (the stock one by `MODEL=`); loaded that day on B-Line with both drafters, its vision check passed and three probes
  put to it (`benchmarks.md`, "The uncensored pack on B-Line"); `download.log` in it is `fetch_pack.sh`'s output.
  `~/local/inference/scripts/b390-bline/fetch_uncensored_qwen38.sh` fetches this pack and the drafter below at the
  revisions recorded here into the launcher's two folders (run 2026-12-30 against the files in place: 19 of 19 and
  5 of 5 match again, nothing fetched).
  `run-b70-qwen38`'s default since the same day: the port reads the pack as it is, its loader converting it exactly to
  the engine's GPTQ layout at load (400 linears), the stock g64 export by `MODEL=` (`benchmarks.md`, "The uncensored
  pack on the port").
- `~/local/models/b-line/Qwen3.8-27B-DSpine-b16/` (`tencent/Qwen3.8-27B-DSpine-b16` at `1167cb08`, Apache-2.0: 5
  files, 3.77 GiB; 5 of 5 match). Tencent's DSpine block drafter for the model (5 layers, 16-token blocks, BF16,
  which the engine quantises to int4 at load), the drafter B-Line's own settings name for it ("the fastest setup we
  know", `docs/qwen38-27b/recommended-settings.md`) and the best here: against z-lab's DFlash 2 on the stock pack
  15.8 / 37.8 / 11.8 against 16.4 / 30.2 / 9.2 tok/s on prose / code / cjk (`benchmarks.md`, "Decode"), ahead on
  code and cjk, 4 % behind on prose. The port runs its W4A16
  g64 export, `~/local/models/Qwen3.8-27B-DSpine-b16-W4A16-g64-AutoRound/` (2026-12-25).
- `~/local/models/b-line/B-Line-Mini-Inkling-2-Mini/Vision-Q8/` (the Inkling repository at `4cf2f582`: 5 files,
  317 MB; 12 of 12 of the root's and its files match; installed 2026-12-29 for `--vision 1`): B-Line's shared Q8-g128
  vision tower (`vision.safetensors`, 331,507,896 B, and `vision_config.json`), found beside the pack folder. The tier's
  own `vision.safetensors` (636,563,584 B, BF16) has no `vision_config.json` and is not the one B-Line loads.
- `~/local/models/b-line/Muse-Glimmer-1.5-30B-B-Line/Vision-Q8/` (`nxtlvltech/Muse-Glimmer-1.5-30B-B-Line` at
  `df489fe2`, its fourth folder: 3 files, 2.0 GB; 11 of 11 match; installed 2026-12-29 for `--vision 1`): the Q8-g128
  vision tower (`muse_vision_q8g128.safetensors`, 2,054,033,408 B, and `vision_config.json`), found beside the model
  folder (`~/local/inference/engines.md`, "Images" under B-Line).
- 137 GB in all by `du` (119 GB before the uncensored Qwen3.8-27B pack of 2026-12-29, 117 GB before the two `Vision-Q8`
  folders, 77 GB before Qwen3.8-27B's and Inkling's); 519 GB were free on `/home` on 2026-12-29 after that install,
  537 GB on 2026-12-28 evening, after the GGUFs were removed. Qwen3.8-27B has no pack of B-Line's own and is not on the
  engine's B390 page; it runs here on the AutoRound packs above.

## Gemma 4 26B-A4B IT QAT (installed 2026-12-24, removed 2026-12-28: history)

Source repository: `unsloth/gemma-4-26B-A4B-it-qat-GGUF` (Unsloth's QAT export: the weights are
pure Q4_0, the norms and routers F32). Downloaded with a resumable script that checks size and
SHA-256 against the repository's LFS records; both hashes are in
`~/local/models/gemma-4-26B-A4B-it-qat-GGUF/SHA256SUMS` and the run log in `download.log` there.

| File | Path | Size | SHA-256 |
|---|---|---:|---|
| Model `UD-Q4_K_XL` | `~/local/models/gemma-4-26B-A4B-it-qat-GGUF/UD-Q4_K_XL/gemma-4-26B-A4B-it-qat-UD-Q4_K_XL.gguf` | 14,249,047,104 bytes (~14.25 GB, 13.27 GiB) | `a7c5bc715f5ff8e99a3e8901ce7d2b42b402c669bf24f7c5250747633d0f5891` |
| Drafter (assistant) | `~/local/models/gemma-4-26B-A4B-it-qat-GGUF/mtp/mtp-gemma-4-26B-A4B-it.gguf` | 251,939,328 bytes (~0.25 GB) | `7272d97595f0d4c74bd7b623492b7dbdaafd8b7c72f329a8270ba4eca68f768a` |

The model's hash is the one Xenolith pins for its own measurements. The repository also has
vision towers (`mmproj-F16.gguf`, 1.19 GB, and BF16/F32 variants); not downloaded.

### Properties read from the GGUF headers

- Architecture `gemma4`; 30 blocks; context length **262,144**; hidden size 2,816; vocabulary
  262,144.
- Attention: 16 query heads. Twenty-five layers slide over a **1,024-token window** (8 KV heads,
  head size 256, RoPE base 10,000). Every sixth layer (5, 11, 17, 23, 29) attends to the whole
  context (2 KV heads, head size 512, RoPE base 1,000,000) and has no `attn_v`: it reads its keys
  as values.
- Feed-forward: a dense MLP of 2,112 beside 128 experts of 704 with 8 active; logit softcap 30.
- 658 tensors: 266 Q4_0 (the weights) and 392 F32 (norms, the routers and their scales); tied
  embeddings.
- Drafter: `gemma4-assistant`, 4 layers, 49 tensors (23 Q4_0, 26 F32), `nextn.pre_projection`
  and `nextn.post_projection`; the centroid head is not in the file. xpu-serve uses it with
  `--spec mtp --spec-k 2`; Xenolith does not use it.

### Running it here

- `~/local/bin/run-gemma4` (xpu-serve, native context, `--kv-dtype i8`, assistant drafter).
  **Stop that server with `~/local/bin/stop-xpu-serve`**, see `engines.md`.
- What xpu-serve reports at load: 627 weights, 13,552 MiB on the GPU, and the drafter's 48
  weights, 225 MiB; "KV cache of 10320 bytes a token in 5 slots and 25 that keep their sliding
  window alone"; at 262,144 tokens the KV cache is 2.7 GiB and a step's memory 1.9 GiB. Ready
  21–36 s after launch.
- Memory while serving at full context: `GPUActive` about 20.9 GiB including the desktop's
  ~1.5 GiB; process RSS 14.2–14.5 GiB, of which 14.0 GiB is the mapped pack in page cache;
  `MemAvailable` about 37.4 GiB.

## Models the engine's tests name (installed 2026-12-25)

intel-arc-inference-server's tests name their models by a pinned snapshot directory or by repo id, and this
machine lacked fifteen repositories. Twelve are here now and two more by their `tokenizer.json` alone (14 directories,
250 files, 97.7 GB; the twelfth, upstream's packed Inkling drafter, came on 2026-12-28), downloaded with
`~/local/inference/scripts/b390_test_models_dl.sh` from the rows of
`b390_test_models.tsv` beside it (resumable, `--dry-run`, optional directory names): a file is accepted only when
its byte size and hash equal the Hub's listing of that revision (SHA-256 for an LFS file, the git blob id for any
other). `SHA256SUMS` and `download.log` are in each directory; the cache layout under `~/local/models/hf-cache/`
is the one above.

| Directory under `~/local/models/` | Repository at revision | Files | Size | Tests that name it |
|---|---|---:|---:|---|
| `d1-2B/` | `LiquidAI/d1-2B` at `8d1a2371` | 42 | 3,854,767,394 bytes (3.85 GB) | 2; `d1_decide_test_d1-2B` is a host test |
| `d1-Omni-2B/` | `LiquidAI/d1-Omni-2B` at `a0b7ef8e` | 47 | 4,352,466,758 bytes (4.35 GB) | 5; `d1_decide_test_d1-Omni-2B` is a host test |
| `Qwen3.8-27B-DFlash2/` | `z-lab/Qwen3.8-27B-DFlash2` at `50307d4c` | 5 | 3,849,113,002 bytes (3.85 GB) | 15; the first DFlash 2 drafter release |
| `Qwen3.8-27B-DSpine-b16-W4A16-g64-AutoRound/` | the same name under `urakozz/`, at `45de92f4` | 7 | 1,777,444,295 bytes (1.78 GB) | 12; the DSpine drafter |
| `Qwen4-35B-A3B-W4A16-g64-AutoRound-GPTQ/` | the same name under `urakozz/`, at `75250730` | 87 | 43,268,686,171 bytes (43.27 GB) | 52; the export: 20.37 GiB of shards and 19.37 GiB under `ple-int8/` |
| `Qwen4-35B-A3B-Dflash2/` | `RadixArk/Qwen4-35B-A3B-Dflash2` at `162f0a55` | 5 | 790,345,432 bytes (0.79 GB) | its bf16 DFlash 2 drafter, loaded as int8 |
| `Qwen4-35B-A3B-DFlash2-W4A16-g64-AutoRound/` | the same name under `urakozz/`, at `05fc7491` | 5 | 398,945,109 bytes (0.40 GB) | its packed int4 DFlash 2 drafter |
| `tokenizer-only/Kolibri-1-BF16/` | `Aleph-Alpha/Kolibri-1-BF16` at `8c8b3489` | 1 | 9,454,692 bytes (9.5 MB) | 3 tokenizer tests; the model itself is 145.5 GiB |
| `tokenizer-only/Qwen4-35B-A3B/` | `Qwen/Qwen4-35B-A3B` at `c06f0c19` | 1 | 13,305,274 bytes (13.3 MB) | 2, through `tokenizer-compat/tokenizer.json`; the model itself is 105.9 GiB |
| `Muse-Glimmer-1.5-30B-INT4/` | `meta-models/Muse-Glimmer-1.5-30B-INT4` at `a40eef96` | 17 | 16,048,785,913 bytes (16.05 GB) | 17; `muse15_tokenizer_test` is a host test |
| `Muse-Glimmer-1.5-30B-INT4-assistant/` | the same name with `-assistant`, at `1966a87a` | 8 | 1,750,465,110 bytes (1.75 GB) | 3; Muse's assistant, its DFlash drafter |
| `Inkling-2-Mini/` | `thinkingmachines/Inkling-2-Mini` at `b85c3cfa` | 14 | 20,191,643,333 bytes (20.19 GB) | 3 tokenizer tests, and the 89 `inkling2_*` tests the configure adds |
| `Inkling-2-Mini-DFlash2/` | `incoai/Inkling-2-Mini-DFlash2` at `4f9088ea` | 6 | 990,278,829 bytes (0.99 GB) | Inkling's DFlash 2 drafter, the same `inkling2_*` tests |
| `Inkling-2-Mini-DFlash2-W4A16-g64-AutoRound/` | `urakozz/Inkling-2-Mini-DFlash2-W4A16-g64-AutoRound` at `8844a79c` | 5 | 417,400,484 bytes (0.42 GB) | upstream's packed int4 export of the drafter above: the port's default on Inkling 2 Mini since 2026-12-28 (`run-b70-inkling`) |

- Two drafters are a directory apart by name only: the packed one of 2026-12-24 is
  `Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/`, the z-lab release `Qwen3.8-27B-DFlash2/`.
- The Qwen4 export's tests are switched on by the build's `B70_QWEN4_MOE_SNAPSHOT`, empty by default. The main
  build was reconfigured with the export's snapshot directory on 2026-12-25: the command of 52 tests changed, no
  test was added or removed, nothing was recompiled. `cmake-build-ci/` stays as upstream's CI builds it.
- Three came only through the tunnel: from this machine's own line the Hub answers 403, "This model is not
  available in your region", for the two Muse Glimmer repositories and `thinkingmachines/Inkling-2-Mini` (the
  repositories are public). Since 2026-12-25 they arrive through the tunnel the user set up (mihomo, a TUN device
  named `Meta`: no proxy setting is needed, and the tunnel stalls at times).
- Not here, and why:
  - The Hub answers 401 for `urakozz/Kolibri-1-W4A16-g64-AutoRound-GPTQ`.
  - `urakozz/Ornith-1.5-35B-A3B-W4A16-AutoRound-GPTQ` must stay absent: two host tests check that it is refused.
  - `urakozz/Qwen3.8-Flash-Next-int3-experts-g64-GPTQ` is 104 GiB, past this machine's 62 GiB, and so is the use
    of its drafter, `urakozz/Qwen3.8-Flash-Next-DFlash2-W4A16-g64-AutoRound`.
- What they changed, and what ran on them: host tests 318 of 318 on `5941441` (348 of 348 on `87409661` since
  2026-12-27); on the GPU 28 tests, 24 passed, one skips as expected, one cannot pass here as registered, and two
  failed on `d914adc` for a defect in Muse's own kernels on this die, both passing since upstream `5941441`
  (`port-b390-notes.md`, "The models the tests name").

## xpu-serve pack cache (history)

When xpu-serve served a GGUF path, it imported the model once into a pack under
`~/.cache/xpu-serve/packs/local/` (overridable with `XS_CACHE_DIR`). Each pack contains
`model.safetensors`, `config.json`, tokenizer files, `xpu_pack.json`, and a `.source` record.

| Model | Pack directory | Approx. size |
|---|---|---:|
| Qwen3.8-27B Q4_0 | `~/.cache/xpu-serve/packs/local/3edb30416545/Qwen3.8-27B-Q4_0/` | ~15 GiB |
| Qwen3.8-27B Q8_0 | `~/.cache/xpu-serve/packs/local/fcbd91d5d7b2/Qwen3.8-27B-Q8_0/` | ~27 GiB |
| Qwen3.8-27B UD-Q6_K (imported 2026-12-28) | `~/.cache/xpu-serve/packs/local/beaaa2a99e46/Qwen3.8-27B-UD-Q6_K/` | ~21 GiB |
| Qwen4-35B-A3B UD-IQ4_XS | `~/.cache/xpu-serve/packs/local/77e9294e5b55/Qwen4-35B-A3B-UD-IQ4_XS/` | ~30 GiB |
| Gemma 4 26B-A4B QAT UD-Q4_K_XL | `~/.cache/xpu-serve/packs/local/460b0b55bb10/gemma-4-26B-A4B-it-qat-UD-Q4_K_XL/` | ~13.3 GiB |
| Gemma 4 assistant drafter | `~/.cache/xpu-serve/packs/local/8e47b1b4bdbc/mtp-gemma-4-26B-A4B-it/` | ~226 MiB |

A pack `convert` wrote is served from where it was written, not from the cache: `~/local/models/Qwen3.8-27B-DFlash2-q4`
(z-lab's DFlash 2 at q4, 1.26 GB, made 2026-12-28 by `scripts/q6/q6_dflash_pack.sh` from
`/opt/ml-models/Qwen3.8-27B-DFlash2`, linked as `~/local/models/b-line/Qwen3.8-27B-DFlash2` since 2026-12-30).

Storage duplication mattered, before the removal:

- `~/local/models` was about **335G** on 2026-12-28 before the GGUFs went (228G after): 109G of GGUFs (87G and the
  21.98 GB `UD-Q6_K`), 20G for the Qwen3.8-27B export and its drafters, 100G of B-Line's packs (above), and 90G more
  since 2026-12-25 for the models the tests name.
- `~/.cache/xpu-serve` is about **106 GiB** (86 before the `UD-Q6_K` import of 2026-12-28).
- Keep the source GGUFs: launchers point to them, and xpu-serve re-imports if the source size/mtime changes.
- The pack import preserves the GGUF quantization exactly; no extra re-quantization happens.
- Import is one-time per source file; first server/bench start may spend time importing/compiling.

## Pack vs GPU copy (xpu-serve, history)

xpu-serve's pack was **not** the in-GPU weight copy. At load it mmapped the pack and
copies/allocates the weights into GPU-visible SYCL device memory (see `engines.md` and `memory.md`).
That is why Q8_0 at long context overcommitted this 62 GiB shared-memory machine.
