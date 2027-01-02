# intel-arc-inference-server on the B390: port notes

Started 2026-12-24. The summary for the knowledge base is in `engines.md`, section
"intel-arc-inference-server (B390 port, 2026-12-24)"; the numbers are in `benchmarks.md`, the memory rules in
`memory.md`.

## Where

- Source: `~/local/src/intel-arc-inference-server`, branch `b390-port`, three commits on upstream `87409661` (the
  `main` of 2026-12-27, the release commit 1.15.0): `6bb6a44b` the VRAM limit, `d07639ab` the hardware gate,
  `d5dc858e` the pool, see "The re-cut" and "The third rebase" below; before the third rebase they stood on
  `5941441` (the release commit 1.14.0). On the fork
  `aglyzov/intel-arc-inference-server` as `b390-port` since 2026-12-26, the clone's remote `fork`, not on upstream:
  `git log --oneline origin/main..b390-port`, whole patch `git diff origin/main..b390-port` (30 files, +679/−85).
  The eight they replace were kept as local branches, `b390-port-eight` (`0daac92d`) on `5941441` and
  `b390-port-before-rebase2` (`6cb07e76`) on `d914adc`, and so were the tips before each rewrite:
  `b390-port-before-rebase` (`4f1b61df`, before the rebase onto `d914adc`), `b390-port-unfolded` (`69f90512`, the
  fourteen before the fold), `b390-port-before-email` (`e110350e`), `b390-port-before-review` (`028bc9bc`) and
  `b390-port-before-rebase3` (`8034cf79`). All seven were removed on 2026-12-28 on your word, and with them the
  reflog entries and objects that carried the old address: the clone holds `b390-port` and `main` only. The
  sections below name those branches in the present tense of their day; the hashes are the record.
- On 2.0.0 since 2026-12-30, and on 2.1.0 from 13:56 on 2027-01-01: the clone was on `b390-port-2.0`, the three
  commits, the golden test's line and, since 15:52 on 2027-01-01, the page's figures, on upstream `bce73ee4` (2.1.0 and
  three more) as `518d23bc`, `2711c22b`, `27e8a717`, `b0e9a8a3`, `df2cfec5` ("The fourth rebase" and "The fifth
  rebase", below), all on the fork as `b390-port-2.1` (the first four since 14:37, the fifth since 15:55) on your word.
  The tips before are kept as local branches, `b390-port-2.0-7b112044` (`8f19d221`, not on the fork) and
  `b390-port-2.0-cdf51dee` (`65eeef9a`, also the fork's `b390-port-2.0` since 18:35 on 2026-12-30 on your word;
  `b390-port` keeps 1.15.0's there). `build/` held `b0e9a8a3`'s binary from 14:03 on 2027-01-01, built as below, and
  the GPU half of the fifth rebase ran on it.
- On 2.2.0 since 16:54 on 2027-01-01: the clone is on `b390-port-2.0`, the three commits and the golden test's line,
  the page's figures folded into the gate commit, on upstream `5772282f` (2.2.0) as `d6c1bac1`, `4730687b`,
  `c20ae667`, `271e5a26` ("The sixth rebase", below), on the fork as `b390-port-2.2` since 17:39 on your word, a new
  branch, where `b390-port-2.1` keeps the 2.1.0 series. The tip before is kept as the local branch
  `b390-port-2.0-bce73ee4` (`df2cfec5`). `build/` holds `271e5a26`'s binary since 16:57 on 2027-01-01, built as
  below; a quick subset of its GPU half ran on it (below), not the speeds. The sections above and below
  name their series in the present tense of their day; the hashes are the record.
- Build: `cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DB70_OCLOC_DEVICE=ptl-h`
  (the tree wants `/usr/local/bin/g++-16.2` unless a compiler is named), then `ninja -C build -k 0`. Keep
  `HF_HOME=$HOME/local/models/hf-cache` in the environment for `ninja` too: it re-runs CMake by itself when a
  `CMakeLists.txt` changes, and the configure resolves snapshot directories ("The sixth rebase", the slip).
  Re-run the `cmake` line with `HF_HOME=$HOME/local/models/hf-cache` in the environment once the model is there: the
  tests resolve the checkpoint's directory at configure time.
- Needs Rust for the tokenizer (one crate, `tokenizers` 0.22.2): Arch's `rust` 1.100.1. The first build fetched
  712 crate archives (666 MB under `~/.cargo/registry`); `build/` is 2.2 GB, the compile cache `~/.cache/b70-ocloc` 0.9 GB.
- Programs: `build/src/cli/b70-decode` (greedy from token ids, benchmarks) and `build/src/cli/b70-serve` (OpenAI- and
  Anthropic-compatible server). Launcher: `~/local/bin/run-b70-qwen38`.
- Models, both in the project's own exports and each checked against a SHA-256 file by file:
  - `~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/` (20.06 GB, 19 files;
    `~/local/inference/scripts/b390_qwen38_dl.sh`). Its MTP head is in the checkpoint.
  - `~/local/models/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound/` (1.22 GB, 5 files;
    `~/local/inference/scripts/b390_qwen38_dflash_dl.sh`), the DFlash 2 drafter.
  - A Hugging Face cache layout of 8 KB per repository at `~/local/models/hf-cache/` points at them (`refs/main`
    names the revision, `snapshots/<revision>` is a symlink). `HF_HOME=~/local/models/hf-cache` is what the launcher
    and the tests use; nothing is in `~/.cache`. With the drafter there `--spec auto` takes it.
  - Since 2026-12-30 16:40 every model is in the store `/opt/ml-models`, and each `~/local/models/<name>` above is a
    link to it; the cache layout's fifteen snapshot links point at the store (`models.md`, "The store"). Nothing is
    stored twice: fifteen paths whose bytes were in two directories are one inode, 10.76 GB fewer. The z-lab DFlash 2
    link had been dangling since the store's first move that morning, and `family_start_qwen38_1_1_test`,
    `family_copy_drafts_qwen38_1_1_test` and both `family_copy_points_qwen38_1_*_test` aborted on it at 16:0x
    ("snapshot incomplete (no config.json)") until it was repointed.
- Tools written for the port, in `/tmp/opencode` (tmpfs; copies, as they were, in
  `~/local/inference/scripts/b390-port/`, whose paths still point at `/tmp/opencode`): `ze_probe.cc` (Level Zero device facts),
  `ze_load.cc`, `ze_census.cc` (load every binary, print kernel properties), `ze_allocprobe.cc`, `ze_poolprobe.cc`
  (allocate device memory and watch `/proc/meminfo`), `ze_fdinfo2.cc` (the driver's per-process counters, step by
  step), `b390_ctest_run.sh` + `b390_groups.json` (model-free GPU tests), `b390_tests_one_by_one.sh` (any list, one
  test at a time, with the pool drained and the battery guard), `b390_serve.sh`, `b390_launcher_check.sh` (start and
  stop the server for a check), `same_text.sh` (the same two prompts through whichever server is on a port).
  Also saved there since the evening: `pressure_test.c`, the source of `~/local/bin/gpu-reclaim-pressure` (until then it
  was in tmpfs alone), and `ctest/`, the log of every test run (three `.results` files and a summary a run).

## The rebase onto upstream `d914adc`

Done 2026-12-24 on the user's word ("rebase our branch on top of the latest"). Upstream's default branch is `main`
(there is no `master`). The hashes in "The commits" below are those of the rebased commits.

- The fetch (`git fetch origin`) brought more than the eleven commits `main` had gained: git follows release tags,
  so the history below them (3,064 commits) and 27 tags came too (`.git` is 41 MB). The clone stays cut at
  `93ad36e`: the few commits between the `v1.12.0` tag and it are not on disk, so for git the old base has no
  parents. `git log` through it stops there; nothing else depends on it. A `git fetch --unshallow` would close it.
- `git rebase origin/main`: twelve commits went on untouched, two stopped on conflicts. Each side had added lines
  where the other adds some; both were kept.
  - Commit 4, `b70_serve.cc`: upstream's check that `--vision-sidecar` needs `--vision on` and our
    `apply_memory_limit` both come right after `cli::refuse_dropped_model(path)`. Upstream's first (it asks no
    card), ours after it.
  - Commit 4, `tests/CMakeLists.txt`: in the host-test list upstream had put its Muse tests on the line that
    takes our test's name.
  - Commit 14, `tests/CMakeLists.txt`: the rename takes the name off that line again, so the line is upstream's
    once more, and puts `vram_limit_test` beside `vram_bars_test`, where upstream had added three vision tests.
- Checked right after: `git range-diff` finds twelve of the fourteen patches identical to before the rebase and
  the two above changed; the whole patch's 684 added and removed lines are the old ones but for that one line of
  the list; 27 files, +596/−88, as before; no whitespace error; no old cap name in the tree.
- Rebuilt after the rebase (`ninja -C build`, 275 s on battery): 482 C++ compiles, 450 links and 644 kernels for
  `ptl-h` (125 of them new since `93ad36e`), 8,856 binaries in all; the three programs and upstream's new
  `b70-visiond`. Host tests: 318 (22 more than before the rebase), 315 passed, 3 skipped (`d1_decide_test_*` as
  before, and `muse15_tokenizer_test`, which wants a file that is not here), none failed, in 26 s. The same 318 as
  upstream's CI builds them (kernels off, no `HF_HOME`, in `cmake-build-ci/`: 173 s to build, no warning): the same
  result. The kernel compiler's one spill warning on this die is in `pgv_a8_M1_K2048_N4608_S2`, upstream's own
  code. The 50 other warnings are pragmas for Intel extensions this compiler does not know (it ignores them).
  Not run since the rebase: anything on the GPU.
- No git identity was configured in the clone; the rebase ran with the OpenCode identity the fourteen commits were
  made with, so authors and committers were as before. Since the fold the clone's own identity (`git config --local`)
  was `Aleksandr Glyzov` under another address, and it is on all seven; since the night of 2026-12-25 it is
  `Aleksandr Glyzov <bonoba@gmail.com>` ("The re-cut").
- Resolution memory (`rerere`) was on without auto-staging: a repeat of a conflict comes pre-filled and is still
  looked at and staged by hand. The step used is `scripts/b390-port/rebase_step.sh`.

## The rebase onto upstream `5941441`

Done 2026-12-25, on the user's word ("fetch the upstream again and rebase if necessary"). The fetch (`git fetch
origin main`) brought one commit, the release 1.14.0 (190 files, +30155/−2746: Muse Glimmer 1.5, a faster int8
prompt pass, four files under `tests/golden`). Seven of the branch's 27 files were touched upstream too. The tip
before it is the branch `b390-port-before-rebase2` (`6cb07e76`), and the hashes in "The commits" below stay those of
that base.

- On `5941441` the eight are `6d5a7be5`, `4b17f3db`, `02749b2c`, `767ebed9`, `81a41188`, `afb37616`, `cee7b83b`,
  `0daac92d`. `git range-diff`: five patches identical (commits 1, 2, 3, 7, 8); commits 4 and 5 differ in one
  context row; commit 6 in the card sentence of the two usage texts. The whole patch is 27 files, +650/−90. All
  eight authored and committed `Aleksandr Glyzov`; no marker in the tree, no whitespace error.
- Three stops, each on a row or a sentence that both sides had changed; both sides were kept.
  - Commits 4 and 5, `docs/17-running-models.md`: our `--max-vram-gb` row comes right after the `--max-len` row,
    which upstream lengthened (Qwen4-35B-A3B and Muse Glimmer 1.5 pick a shorter context). Upstream's row, then ours.
  - Commit 6, the card sentence of the usage texts in `b70_decode.cc` and `b70_serve.cc`: upstream added "the Intel
    D270 (Crescent Island) has experimental support", we "or one Arc B390". One sentence with both, three lines each.
- The first attempt was aborted. A resolution script for commit 5 failed its check; the step script ran anyway,
  staged the file with its markers, and the rebase went on to commit 6 with them in it. The branch had not moved (a
  rebase moves it at its end), so `git rebase --abort` undid all of it, and no rerere record held a marker. Since
  then `rebase_step.sh` refuses a file with markers, a resolution is chained to it with `&&`, rerere is off, and
  the step script commits as the clone's own identity (it still had the OpenCode one in it).
- After it, 2026-12-25. The build (`scripts/b390-port/pool_build.sh`, on battery): the main build is whole (379 s);
  the kernels-off build 167 s; 323 host tests in either build, all passed. On the GPU (`pool_gpu.sh`, each test in a
  unit of its own): `plannable_memory_test` passes (29.7 GB available and 22.8 GB in the pool: plans against
  52.5 GB); `golden_server_test` passes in 108 s on battery, from a 21 GiB pool; `b70-decode --max-vram-gb 22` on
  `prose.ids` gives `3113 7810 279 1118` and "by the VRAM limit" (on mains, 23 s); and the launcher once over a
  21.6 GiB pool (`b390_launcher_check.sh`): ready in 11 s, one request, a clean stop in 2 s, no kernel GPU fault
  line. The launcher's drain is out since then. Both on battery; again on mains at 21:32–21:34, on the user's word:
  the host tests 323 of 323 in either build, and the golden test in 82 s.
- T6 (18:57–19:13, on mains, `pool_gpu.sh`): the 124 model-free tests in 948 s, 119 passed and 5 skipped (the same
  five as after commit 7), none failed; no kernel GPU fault line, no OOM; the memory stall never above 0.
- The two Muse tests that failed at 8 verify rows on `d914adc` ("The models the tests name") pass here (19:14, on
  mains): `muse_verify_rows_bitwise_test` in 921 s, all eleven cases, lists of 2, 4, 8, 16 and part-filled, and
  `muse_dflash_test` in 96 s. The release's Muse kernels (`muse_attn.cl` changed, `muse_prep.cl` gone) are right on
  this die where the old ones were not, so Muse with its drafter needs no `--spec off` or `--spec-max 3` on this
  base.
- The speeds, twice on mains (`scripts/b390-port/t20_speeds.sh`, logs in `ctest/pool/t20/`): by `--ids`, 128 ids at
  6.88 and 6.78 tokens/s; the bf16 prompt pass 199 and 224 tokens/s at 512 tokens, 394 and 408 at 2,048, 672 at
  4,096; the int8 pass 216 and 212, 1,077 and 1,071, 1,080. The hardware page's figures (230, 422, 650; 1,079 and
  1,038) stand: the shortest prompt moves 12% between runs, the rest under 4%. In the bench's prompt-pass row the
  milliseconds come first and the tokens/s second.
- T21 (20:35–20:58, on mains, `pool_gpu.sh`, `BUDGET=3600`): the newer models' tests, 25 of the 28, in 1,401 s:
  24 passed, `d1_pass_packed_w8a8_test` skipped as expected, none failed; no kernel GPU fault line, no OOM. Left
  out: the two Muse tests, which had run at 19:14, and `qwen4_moe_served_determinism_one_test`, which cannot pass
  here as registered. On the old base this set took 56 min with the Muse tests failing early and the determinism
  one running its 25 minutes.
- The drafter speeds on mains (21:34–21:48, `scripts/b390-port/t19_drafter_speeds.sh`, twice): by `b70-decode
  --ids` over prose, code and cjk, 128 ids each: plain 6.77–6.91 tokens/s; `--spec mtp` 10.7, 18.1 and 9.3;
  `--spec dflash` (K 7) 16.6, 38.8 and 9.1; the greedy ids with a drafter the plain run's each time. The
  hardware page's "10–18 with a drafter" came from the servers on battery; the plan's T19 has the sentence that
  replaces it.
- The same on `87409661` (2026-12-27, on mains, by `scripts/b390-bline/compare_port.sh`, profile `qwen38`, its step
  `port`): plain 6.5–7.2 tokens/s; `--spec mtp` 11.4, 19.2 and 9.9; `--spec dflash` (K 7) 17.5, 41.2 and 8.6; and
  `--spec dflash --draft-model` on urakozz's W4A16 export of the DSpine b16 drafter (K 15) 14.5, 49.6 and 12.0; the
  ids with a drafter the plain run's, twelve comparisons. The prompt passes by `--bench`: bf16 430, 679 and 604
  tokens/s at 2,000, 8,000 and 32,000 tokens, int8 1,012, 1,065 and 981: within a few per cent of `5941441`'s.
  Against B-Line on this model: `benchmarks.md`, "The port against B-Line on Qwen3.8-27B".

## The re-cut: three commits in two series (2026-12-25)

On the user's word (D8 in `plan-upstream-pr.md`): "fold the commits as much as reasonably possible. Just keep the B390
changes separate from the VRAM limits work in case the upstream would want those as separate PRs." The eight are kept
as the branch `b390-port-eight` (`0daac92d`), and "The commits" below is their record. The three that replace them, on
the same upstream:

1. `1369c58f` A limit on what the engine may hold: `--max-vram-gb`, `B70_MAX_VRAM_GB`. Written again on upstream's
   code by `scripts/b390-port/recut_limit.py` (an exact replacement a line; any miss stops it before a file is
   written): in the eight this stood on the B390's planning, and its help text and two doc rows named the B390. Here
   it does not: 14 files, +147/−7, `memory_bytes()` the lesser of the device's memory and of the limit.
2. `a5bc457c` Hardware gate: the Arc B390 passes, runs the ptl-h build and plans against the host's memory. The old
   1, 2, 3, 5, 6 and 7 in one: the verified tree with the pool commit's six files as they were before it, and T19's
   sentence in the hardware page (`recut_t19.py`). 23 files, +471/−100. `golden_server_test` skips on a B390 here,
   saying why.
3. `028bc9bc` l0: on a B390, the driver's pool counts toward what the host has available: the old 8 as it was. 6
   files, +78/−27.

- The proof that nothing else changed: `git diff b390-port-eight b390-port` is T19's sentence and nothing more (4 lines
  out, 6 in, `docs/01-hardware.md`). Every GPU run on `0daac92d` therefore holds for `028bc9bc`.
- Each commit on its own (`scripts/b390-port/recut_verify.sh`, in a worktree of its own; logs in
  `scripts/b390-port/ctest/recut/`): built with the kernels for this die (322 s, then 170 and 167); 323 host tests
  pass at each; as CI builds it (kernels off, no `HF_HOME`), 320 pass and 3 skip; on the GPU at 2
  `plannable_memory_test` passes and `golden_server_test` skips, at 3 both pass (the golden test in 120 s). At 1 the
  kernel compiler still reports `pf_colmax_rot` spilling on this die, the spill 2 takes away.
- Two slips, both put right at once. The first version of the limit commit took the worktree's `build-ci/` with it
  (`git add -A`; the clone's rules cover `build/` and `cmake-build-*/` only): amended to its 14 files before anything
  stood on it, `build-ci/` is in `.git/info/exclude` since, and only named paths are staged in that worktree. The
  authoring script's own helper took two arguments where three were due: it stopped before writing anything.
- Hygiene of the three: no whitespace error, no conflict marker, no path of this machine, no TODO; four code lines
  over 120 characters, the same four as in the eight (usage strings and the scratch test), where upstream's lines
  reach 135 and more.
- At the new tip in the main clone: no recompilation, the sources being `0daac92d`'s; and the gate's test and
  `golden_server_test` pass there (22:27, on mains, from a 28 GiB pool: 93 s).
- The author's address, the same night, on your word ("change the email to bonoba@gmail.com"): the three commits were
  rewritten by `git filter-branch --env-filter`, `5868e73a` → `1369c58f`, `677f6441` → `a5bc457c`,
  `e110350e` → `028bc9bc`, each checked against the one it replaces (tree, message, author and committer dates the
  same). The tip before it is the branch `b390-port-before-email` (`e110350e`). The clone's own identity is
  `Aleksandr Glyzov <bonoba@gmail.com>` since; the branches that carried the old address stayed local until they
  were removed (2026-12-28).

## The review of 2026-12-26: eight findings, fixed and folded in

A review of the three commits, as a senior developer would give it before a pull request, and then your word "fix
all findings". Each fix is in the commit it belongs to, so the two series stand: the limit `1369c58f` → `f48f2d54` (14
files, +176/−14), the B390 `a5bc457c` → `72fa60b0` (26 files, +530/−117), the pool `028bc9bc` → `8034cf79` (7 files,
+84/−26). The tip before it is `b390-port-before-review` (`028bc9bc`). On your word "push" the three are on the fork
since 2026-12-26 01:40 MSK: `git push --force-with-lease fork b390-port`, a forced update of `028bc9bc`. The
messages were written again for what each commit carries since, which moved the hashes once more.

What was found, and where each fix went:

1. The cap broke at the first long prompt on a Muse model (the B390 commit). The prefix cache was sized from
   `l0::held_memory()` at startup, and Muse Glimmer 1.5 took its prompt-pass scratch and its bf16 weight copies at
   the first prompt, with a room computed without the cache; its vision tower loaded after the cache too. Measured
   with the binary before the fix (`scripts/b390-port/cache_cap_check.sh`, logs in `ctest/review/`): `b70-serve` on
   Muse Glimmer 1.5 at `--max-vram-gb 30 --prefix-cache-gb 4 --max-len 8192` held 33.3 GiB after one prompt of 1,194
   ids (GPUActive 1.72 → 34.99 GiB). Now `MuseEngine::prepare_prefill()` makes the scratch at load, as every other
   engine's does, the tower loads before the cache, and on a B390 the copies' room is the planner's less the cache:
   the same start holds 29.2 GiB (1.75 → 30.96). Before this run every recorded server start on this machine had the
   cache off: the branch of `make_prefix_alloc` had never run with it on.
2. The B390 page did not say that a start with no cap can be killed (the B390 commit): `docs/01-hardware.md` says it
   now, with the 56.5 GiB of `memory.md`'s record.
3. `golden_server_test` was red, not skipped, on a 32 GB B390 host (the pool commit): its caps there are 12 and 10
   GiB, under the 18.8 GiB the decoder held. It returns 77 when either cap comes under 19 GiB, and the CMake comment
   says what the test does.
4. The KV page pool's objects (`zePhysicalMemCreate`, under several requests) were not in `held_memory()` (the B390
   commit): `l0::ZeVm::create` and `destroy` count them. Measured, Qwen4-35B-A3B at eight requests under
   `--max-vram-gb 30`: "3.7 GiB left of the limit" became 1.2, the pool's 2.7 GB.
5. The "does not fit" message blamed the host under a cap of the user's own: `cli::one_card_too_small(hw, limit)`
   names the limit when it is the card's figure (the limit commit for the rule, the B390 commit for its branch).
6. A comment named `zeDeviceGetMemoryProperties` for `card_bytes` (the limit commit, the B390 commit).
7. The limit is a card's and no text said so (the limit commit): the help of both programs and three doc rows.
8. Four test lines over 120 characters (the B390 commit).

What ran after it: both builds clean, no warning in the touched files; 323 host tests at each of the three commits
on its own and at the tip, in the kernels-off build (`ctest/review/fold_c*_*.log`, `final_*.log`); on the GPU at
the tip, on battery (77–78 %), `plannable_memory_test` in 4 s with a new check (a `ZeVm` object is held and
released) and `golden_server_test` in 128 s. The committed tree is the one tested, checked before the branch was
moved. Not run on the GPU at the first and the second commit on their own; their kernels are the tip's.

One slip, put right at once: the second commit's cherry-pick conflicted in two doc pages besides the four files
expected, and `git add -u` staged them with the markers inside. The pages were taken from the tested tree and the
commit amended; the tree has no marker.

## The commits

The eight, history since the re-cut: they are the branch `b390-port-eight` (`0daac92d`) on `5941441`. The hashes
below are those of the same eight on `d914adc`, the branch `b390-port-before-rebase2` (`6cb07e76`); on `5941441`
they are `6d5a7be5`, `4b17f3db`, `02749b2c`, `767ebed9`, `81a41188`, `afb37616`, `cee7b83b`, `0daac92d` in order.

Seven since the fold of 2026-12-25 (D2 in `plan-upstream-pr.md`), and an eighth added that evening. Until the fold
there were fourteen; they are the branch `b390-port-unfolded` (`69f90512`). The seven's tip tree is theirs but for one
line of a test (below): 27 files, +597/−88 against `d914adc`; the eighth adds 51 lines in six of those files. All
eight are
authored and committed `Aleksandr Glyzov` under the old address (D3 as it was first decided; the three that
replace them carry `bonoba@gmail.com`, "The re-cut"), with the author dates of the day their content was made.
"The old n" below is a commit of the fourteen.

1. `0518c19f` Hardware gate: the Arc B390 passes and runs the `ptl-h` build only. `0xB080` is in the card table as
   experimental; `l0::runs_build` lets a B390 run the `ptl-h` build and no other, and `Module::load` checks the kernel
   directory's stamp for every card (it did for the D270 alone). The check has to be explicit: the runtime never
   rejects a build for another die, it silently recompiles it from the IR each binary carries.

2. `299f971f` `scratch_reserve_test`: a kernel with scratch by construction (`tests/kernels/scratch_spill.cl`: 2,048 B
   of private memory a hardware thread), the process's memory read from `drm-total-gtt` where there is no
   `drm-total-vram`, and a growth limit of 4 MiB.

3. `a7da3303` Hardware gate: a B390 plans against what the host has available. `l0::Context::memory_bytes()`, which
   every plan asks, is on a B390 the lesser of the GPU's 58 GiB and of `MemAvailable`, read once when the hardware
   gate first asks, and the same figure as the gate's. Nothing is kept back. A model that does not fit one card says
   the figure is what the host had available instead of offering a second card. `plannable_memory_test` fails without
   it on a B390: with 8 GiB of the host's memory taken the plan is still the GPU's 62 GB, and read at each question
   the figure rises with what the host gets back. Folded in: `l0::meminfo_kib`, one reader of `/proc/meminfo` for this
   figure and for the one that decides on 2 MiB pages for locked host memory, checked by the test against a reading of
   its own (the old 9); the test's skip, 77, on a host with under 12 GiB to spare, since it takes 8 GiB (the old 13);
   and `golden_server_test`'s skip on a B390, 77: the server takes all the host has available, and what a decoder
   frees stays in the driver's pool, which `MemAvailable` leaves out (the old 12; "The long test groups"). The test
   file includes `l0/memory.h` from this commit on: the old 5 brought that include, for `l0::held_memory`.

4. `83c44940` A limit on what the engine may hold: `--max-vram-gb N` on both programs, or `B70_MAX_VRAM_GB` (a whole
   number of GiB, 1..1024). The flag wins and `0` on it is no limit. `memory_bytes()` is then the lesser of the card's
   figure and of the limit, for the gate and for every plan, and the card line says "by the VRAM limit" when the limit
   is what the figure is, whichever of the flag and the variable gave it (the old 11). `vram_limit_test` (host) covers
   the parsing and the precedence and the call into the engine. Both programs apply it before anything asks a card.
   The names are the old 14's: the cap is of video memory, and the engine holds memory on the host that it does not
   touch. At this commit the help and `docs/17`'s row name weights, the KV cache and the prompt-pass buffers: the
   prefix cache comes under the cap on a B390 with the next commit.

5. `bd3a1b0f` b70-serve: on a B390 the prefix cache fits the VRAM limit. The cache is pinned host memory, the same RAM
   the plan comes out of on this GPU, so the limit covers it: `cli::prefix_cache_may` says what it may take, what the
   host has available and under a limit no more than the limit leaves beside what the process holds
   (`l0::held_memory`: every allocation through `l0::Mem`, counted where it is made and freed). The server and its
   test both call that one function (the old 10); `auto` is sized on it and says so; a size given explicitly beyond
   that is pinned as asked, with a warning that names the limit (the old 11), and `docs/17`'s two rows say so, each in
   its cell (the old 8). The driver's own per-process figures (/proc/<pid>/fdinfo) are not what the process holds: a
   fresh 256 MiB allocation adds 256 GiB to them, and a freed allocation does not come off.

6. `5386d68f` Docs: the card's section in `docs/01-hardware.md`, the card lists in the README and the two usage texts.
   The example of the card line names the limit, not the flag (the old 11).

7. `7b770340` `pf_colmax_rot`: no scratch on `ptl-h`. The kernel keeps 64 floats a thread; on this die the compiler
   gives it 128 registers and it spills 64 B, in `pf_requant_rot_L0` and `_L1`. The project holds every prompt-pass
   kernel to no scratch at all (`prefill_scratch_test`): a prompt pass after a decode list with a larger scratch once
   took the card. The two binaries are built with `-cl-intel-256-GRF-per-thread` on this die: no spill, the same
   arithmetic. The B70 build is clean without the option. The test fails without the change on a B390 build.

8. `6cb07e76` `l0`: on a B390, the driver's pool counts toward what the host has available. The gate reads
   `MemAvailable + GPUReclaim` (Linux 7.4's line for TTM's pool of freed write-combined pages): TTM serves a new GPU
   buffer from that pool first, page order by page order, and the kernel's reclaim hands over the rest once free
   memory runs low, so the pool is the host's to give although `MemAvailable` leaves it out. `golden_server_test` no
   longer skips on a B390: there it caps the server (two fifths of the RAM, its flag) and each decoder (a third, the
   variable), and passes. `plannable_memory_test` makes a pool with a child that takes 4 GiB of device memory and
   exits, and finds it in the figure. Built at the tip: 318 of 318 host tests on both builds; on the GPU the golden
   test passes twice (17:53 from a 28 GiB pool, 17:56 from a 9 GiB one) and the gate's test with it.
   - What was tried first and does not work (D7): the engine pressing the pool out at its gate with anonymous
     memory. Three golden runs failed at the second or the third decoder: with the server resident and 11 GiB free,
     the pool (19.4 GiB) did not move through thirteen seconds of pressure, down to 1.9 GiB free. The kernel's source
     says why: `wakeup_kswapd` leaves `kswapd` asleep while the node still has free 2 MiB blocks, and TTM's pool is
     freed only by reclaim. Pressing on to exhaustion is where the 15:50 kill came from (`memory.md`). That code is
     gone from the tree.

How the fold was made (2026-12-25). Each commit's tree is its old commit's tree, the review patches that belong to it
applied by 3-way merge, and the old 14's rename applied by content (`scripts/b390-port/fold_rename.py`: the rename in
56 blocks, each looked for by its lines and never by its line number; a block that is not in a tree, because a later
commit wrote its lines, is left alone). Five things no patch carries, written by `scripts/b390-port/handfix.py`: the
reason `golden_server_test` prints when it skips, in every commit from the third on (it said the server and
`b70-decode` cannot be resident together, which the run by hand disproves: "The long test groups"); at 3,
one block of the rename would put `vram_limit_test` into the host-test list, where it is the fourth commit's, so the
line is upstream's there; and the test's include of `l0/memory.h`. At 4, the help and `docs/17`'s row, which under the
old order described the fifth commit's behaviour; and two declarations in `context.h`, whose block carried a comment
of the fifth commit. The old 5 added an include to `context.cc` that the old 9 took out again: it is in none of the
seven.

Each of the seven was built on its own, whole, with the kernels for this die (`scripts/b390-port/fold_verify.sh`, its
logs in `scripts/b390-port/ctest/fold/`), in a worktree of its own. The first attempt built the third commit without the
include named above and stopped on `meminfo_kib` not being a member of `l0`; with it:

- Host tests, as upstream's CI runs them (no `HF_HOME`): 314 passed and 3 skipped at 1–3, 315 and 3 at 4–7, none failed.
- On the GPU, the test each commit stands on: `scratch_reserve_test` fails at 1 and passes at 2; `plannable_memory_test`
  passes at 3 and `golden_server_test` skips there, 77; `prefill_scratch_test` fails at 6 and passes at 7.
- No kernel GPU fault line in 16 minutes. Once the skip's reason was corrected, the third and the seventh commit were
  built and tested again, with the same result. In the main build at the new tip the host tests are 318 of 318.

Not in git, from the same review: the launcher's header no longer says the int8 pass gives the same ids (it does on one
prompt, not on another), and the drain tool's floor went from 8 GiB to 4 GiB (`memory.md`).

The history was rebuilt three times. The first version of commits 3–5 kept 16 GiB back for the host
(`min(device, MemAvailable − 16 GiB)`); that is not what was wanted on this machine, and the three commits were replaced
from commit 2 upward, each built and tested as it was recreated. A commit of the first session ("configure without the
tokenizer") was dropped once Rust was there: `b70-decode` could not link without it anyway. Then the rebase onto
`d914adc` (above), then the fold.

## What commits 3–5 decide, measured

- Before commit 3 the card line showed one figure and the plan said "of 62.350 GB": the planner used the GPU's claimed
  memory.
- With commit 3, after a drain: `card 0: … 57.3–57.6 GB, of the host's memory`, and every plan is "of" the same.
- With the launcher's defaults at the time (64k context, no limit; since 2026-12-28 `CTX=150016`, `MAX_VRAM_GB=48`,
  `PREFIX=4`, `memory.md`) the server holds about 45 GiB and leaves the host **7.8 GiB** with it idle. That is what
  "whatever is available" means here: the engine's own reserve is 1.25 GB, and the prefix
  cache keeps 8 GiB for the server and the OS.
- With `--max-vram-gb 30` (64k context): 30.7 GB held, prompt-pass buffers shrunk to 7.3 GB, no prefix cache
  ("1.4 GiB left of the 30 GiB limit"), host left 24.3 GiB. With `--max-vram-gb 40` at 16k: 36.1 GB held. An explicit
  `--prefix-cache-gb 8` under the 30 GiB limit: "warning: … of the 30 GiB VRAM limit, 28.6 GiB are on the
  card", pinned as asked, host left 16.3 GiB.
- 2026-12-24 22:46, `MAX_VRAM_GB=40` at 16k with the DFlash 2 drafter, after the commits above and with 27 GiB of the pool
  not drained: the figure was 28.55 GB, under the limit, so the card line did not name it; the server held 27.09 GB of
  it (the prompt-pass buffers had grown to 7.0 GB) and gave the prefix cache 6 GiB ("15 GiB available, 14.8 GiB left
  of the 40 GiB limit"). The host had 10.0 GiB while it served. Two greedy requests gave the same text, and it
  stopped cleanly on one SIGTERM.
- **No kernel limit on GPU memory is in force on this machine** (checked 2026-12-24): nothing on the boot command
  line, no module option, and `ttm.pages_limit` at its default of half the RAM (31.1 GiB), which the engine has
  already gone past. So the limit switch is the only cap there is.

## Verified on this machine

- Device: `0xB080`, IP version 120.0.4; 12 Xe cores (2 slices × 6), 96 EUs, 10 threads an EU, SIMD16; one copy engine;
  one memory region "DDR", 58.07 GiB, the system's RAM; compute-runtime build 40734, IGC 2.44, GuC interface 1.46.0.
- Kernels: all 8,731 binaries of the `ptl-h` build load natively (16,415 kernel functions), none recompiled by the
  runtime; no required work-group above 1024; at most 129,024 B of shared local memory a work-group (limit 131,072);
  nothing in the 6,187 engine kernels above the 16,384 B scratch reserve; 196 engine binaries spill registers on this
  die (worst `attn_v2_M16_T32`, 11,328 B a thread).
- Scratch reserve: 0 KiB of growth with it, 7,684 KiB without (`scratch_reserve_test --no-reserve` is meant to fail).
- Tests that need no model: 296 host tests pass (`vram_limit_test` is new; 2 d1 decision tests skip: no d1 model).
  After commits 8–13 (before the fold), 2026-12-24 22:41, and again after commit 14 (23:03, 27 s) with every test
  program rebuilt:
  294 passed and the same 2 skipped;
  the Level Zero group with both scratch tests and `plannable_memory_test`, 9 of 9; zero kernel GPU fault lines.
  The tests that load the model were not run again that evening, but for the golden test (it skips) and one
  `b70-decode --max-vram-gb 22` run: 8 ids, its card line "23.6 GB, of the host's memory, by the VRAM limit"
  (run again at 23:10 after commit 14, before the fold: the same first four ids).
  GPU, model-free: 124 tests, 119 passed and 5 skipped after commit 7 (`tp_kernels_test`, `qwen4exp_tp_mail_test`
  and three `qwen4exp_pf_glue_*_against_test`: two cards or reference data). The groups: Level Zero 9 of 9
  (`plannable_memory_test` is new), decode kernels 30 of 30, prompt pass 26 of 26, engine 34 passed and 4
  skipped of 39, large GEMM and MoE 19 passed and 1 skipped of 20. The one that failed before commit 7 was
  `prefill_scratch_test`. Zero kernel GPU fault lines all day.
- Tests on the checkpoint's tokenizer (Rust build): `tokenizer_smoke_test`, `parity_test`, `template_test`,
  `streamer_test`, `prompt_order_test`, `tokenizer_extend_test`, `tokenizer_pieces_test` pass.
- The model: all 64 layers load in 26 s on mains (13.2 GB read from disk at 4.15 GB/s); plain greedy decoding at
  6.6–6.9 tok/s (14.27 GB read a token); with the model's MTP head the same 128 greedy ids as the plain run's.
- Both drafters: with the MTP head (at most 3 drafts) and with DFlash 2 (at most 7) the server's answer to a prompt
  begins with the same words, and the same request twice gives the same text.
- The int8 prompt pass (`--prefill-backend l0-int8`), first run on this GPU after commit 7: it runs, turns the int8
  KV cache on, and needs about 24 GB more for its int8 copy of the prompt linears. On the suite's 42-id prompt its
  128 greedy ids are the bf16 pass's; on the 43-id prose prompt in the server the answer diverges from the bf16
  pass's after about ten tokens (it is a lossy pass). Speed in `benchmarks.md`: about 1,050–1,080 tok/s from 2,048
  tokens on, against 420–650 for the bf16 pass.
- The sequence commit 7 protects, run on the model: a prompt pass after DFlash decoding, with the int8 pass, two
  requests: no fault, in order to the end.
- The tests on the checkpoint: see the end of this file.

## Not done yet

- `golden_server_test` passes on a B390 since the eighth commit (2026-12-25, 17:53 and 17:56). Its skip, and the run
  by hand that stood in for it, are history: "The long test groups".
- 44 tests on this checkpoint need what is not here: reference data (21), two cards (16), a 32k/128k run (4), the
  vision tower (3). The 42 that need the DFlash 2 drafter can run since it was downloaded; they are not in the first
  checkpoint list.
- What the prompt-pass buffers are worth: the engine gives the budget's free part to the buffers first (about
  16 GB), which leaves the prefix cache what is left of the host's memory above 8 GiB.
- `~/local/inference` is not under version control. The port's tools have copies in `~/local/inference/scripts/b390-port/`
  (the drain tool's source and the test logs since the evening); their paths still point at `/tmp/opencode`, which
  the reboot of 2026-12-28 emptied again.
- Not made, on purpose until the maintainer answers #38: the one-line fix of the drafter loader for
  `"quantization_config": null` and its test ("B-Line's DBlaze-V4 drafter in the port"); whether it joins the pull
  request is the user's to say.
- Still open towards the pull request (`plan-upstream-pr.md`): the maintainer's answer on #38 (T2), where the B390's
  speeds belong (T9), the "what ran" section (T11), and the user's steps T14–T16. To tell the maintainer besides:
  `dflash_buffers_test`, `wait_rounds_test` and the Inkling `--spec mtp` server start, three regressions of
  upstream's own at 1.15.0.
- Not measured on the port: Qwen4-35B-A3B on mains; the defaults of `run-b70-inkling` (the trained context, int8 KV,
  the cap of 40 GiB, `PREFIX=4`) and of `run-b70-muse` at the trained context (the cap of 36 GiB, `PREFIX=4`).
- Pull request #46, the tap staging's padding ("The wide projection read past the tap staging"): check its state
  once in a while, `gh pr view 46 --repo urakozz/intel-arc-inference-server`: CI's host tests, a review, a merge or a
  request for changes. Once it is merged: cherry-pick `db951f14` onto `b390-port` (or rebase onto the new `main`),
  then `git worktree remove ../intel-arc-inference-server-pr`. First check, 2026-12-29 12:39: open, mergeable, CI
  queued, no review yet.

## Things that went wrong, and were put right

- The first version of commit 3 reached only the card line; the planner kept the GPU's 62 GB (found on the first
  server run).
- A check of mine piped starting engines' output to a reader that left after the first line; the engine's next write
  then ends it, so eight starts were cut short a few seconds into loading. No fault line appeared and 8 GPU tests
  passed right after; such checks now write to a log that is read after the engine is up.
- One throwaway script sent SIGTERM to a loading server through a readiness loop that gave up before the process
  existed; another reported a server as gone while it was still draining the pool. No fault line appeared (13 GPU
  tests passed right after the first). The helpers wait on a known pid now.
- A reader of the driver's per-process figures (`/proc/self/fdinfo`) was written for "what the process holds" and
  thrown away: a fresh 256 MiB allocation adds 256 GiB to them and a freed one does not come off. The count kept by
  the engine's own allocation class is used instead.
- A check of mine reported "8,731 kernels changed" after a rebuild: it compared every binary with the stamp's
  timestamp instead of the build's start. One binary had been rebuilt, the test fixture of commit 2.
- The drain tool stopped at an 8 GiB floor on `MemAvailable`. With little page cache that is just above where the
  kernel returns the pool (7.6 GiB): three passes left 27 GiB of it in place after the 22:22 run, and the launcher
  went on with "27 GiB of the pool would not drain". At a 4 GiB floor the same kind of pool came back within a step
  (`memory.md`). The floor is 4 GiB now.
- The review proposed capping the server at half of the host's memory to let `golden_server_test` run. Built and run,
  that let one decoder through, not two: the first one fills its whole budget, and its memory is in the pool when the
  second starts. So the test skipped on a B390 until the eighth commit; since then the figure counts the pool, and
  the test runs under caps.

## The long test groups

- Model-free GPU tests, 2026-12-24 15:29–15:46, on battery, one at a time with the pool drained: 87 run, 81 passed,
  5 skipped (`tp_kernels_test`, `qwen4exp_tp_mail_test`, and three `qwen4exp_pf_glue_*_against_test`: two cards or
  reference data), 1 failed: `prefill_scratch_test`, which is commit 7. After commit 7 it passes, and so do the seven
  kernel-level tests of the int8 prompt pass against the rebuilt binaries.
- The tests on the checkpoint that can run here are 94 (the model alone, with either drafter, on one card). 36 ran
  on 2026-12-24, 33 passed, 2 skipped, 1 not passed; the run was stopped at 19:28 at the user's request, on
  battery at 23%. Not run: 49 more that are allowed an hour or less, and the 9 allowed 90 minutes to two hours
  (`dflash_gpu_test`, `dflash_gpu_kv8_test`, `dflash_lookup_gpu_test`, `mtp_lookup_gpu_test`,
  `dflash_engine_test`, `dflash_engine_kv8_test`, `dflash_verify_kv8_test`, `flash_long_kv8_test`,
  `mtp_gpu_kv8_test`). The lists are in `~/local/inference/scripts/b390-port/`.
- What the 36 cover: loading the checkpoint; the engine with and without the int8 KV cache; the prompt pass
  consistent with itself and repeatable, with the int8 KV cache and at the 4,096 chunk cap; decoding repeatable
  with the int8 head and the int8 KV cache; the int8 prompt pass on the model, and the prefix cache with it;
  snapshot restore; the KV pool; MTP drafting verified over long outputs (`mtp_gpu_test` 81 minutes,
  `mtp_verify_deep_test` 19); the DFlash 2 drafter loaded and repacked; the memory plans with and without MTP
  and the int8 KV cache; the two CLI checks of the int8 pass's startup notice.
- The 2 skips, `dflash_profile_test` and `dflash_load_checkpoint_test`, name the z-lab release of the drafter
  (`z-lab/Qwen3.8-27B-DFlash2`, 3.85 GB), which was not on disk (it is since 2026-12-25, and both pass: "The models
  the tests name"); the other 27 DFlash tests in the list name
  the packed int4 export that is, and one of them ran (`dflash_load_packed_test`). (The skip reason was not
  read from their output, only the command lines.)
- `golden_server_test`, 19:0x: its server half works (it came up at the full 262,144 context holding 50.7 GB and
  answered); it then runs `b70-decode` three times beside the server, once a prompt, and with no cap the
  server has taken what the host had: the decoder saw 6.9 GB and was refused. Its other mode
  (`B70_SERVE_DECODE_AFTER=1`) stops the server first, and then the server's memory sits in the reclaimable pool,
  which is not counted as available.
- The same test at 22:22 with a cap on the server, `--max-vram-gb 27` (half of what the host had): the server came up
  at a 135,424 context within 28.99 GB (its card line named the cap; prefix cache off,
  "1.2 GiB left of the 27 GiB limit"),
  and the first decoder ran beside it: prose, prompt ids identical, 32 of 32 generated ids identical to the server's.
  The second decoder saw 0.8 GB and was refused. The first, planned at 16k (19.0 GB), had taken about 26 GiB: the
  free part of its budget is the engine's (the prompt-pass buffers), and once it exited that memory was in the pool.
  Three decoders one after another do not fit on this host for this model, so the test skips on a B390 (the old commit
  12, the third since the fold).
  Two things it showed stay: an engine beside another needs a cap of its own, or it fills what is left; and the
  server's greedy ids are the decoder's on the prose prompt.
- 2026-12-25, 15:09, by hand on all three prompts (`scripts/b390-port/golden_by_hand.sh 24 20`, on battery at 71%):
  the pool drained first; the server under `B70_MAX_VRAM_GB=24` (ready in 46 s; `25.8 GB, of the host's memory, by
  the VRAM limit`; a context of 87,808; prefix cache off); and for each prompt one `b70-decode` beside it under
  `B70_MAX_VRAM_GB=20`, the pool drained between them (19 GiB came back each time). **Prose, code and cjk: the
  prompt ids are the golden `.ids` (42, 61 and 38), and all 32 generated ids are `b70-decode`'s.** `MemAvailable`
  at its least 11.77 GiB and `GPUActive` at its most 44.94 GiB; the server exited 0 on one SIGTERM. So what the
  test checks holds on this die. What the test cannot do is run its three decoders in turn, because it does not
  drain the pool. The reason it prints said the server and `b70-decode` "cannot be resident together", which this
  run disproves; since the same day it says what does keep the later decoders from running (the third commit).
- 2026-12-25, 17:53 and 17:56: the test itself, in a unit of its own (`scripts/b390-port/pool_gpu.sh`), passes twice
  on this B390: prose, code and cjk, every prompt id and all 32 generated ids `b70-decode`'s. The test caps the server
  at two fifths of the RAM (24 GiB) and each decoder at a third (20 GiB); with the pool counted, a server starting over
  a 28 GiB pool took 23.5 GiB of its 24 from it, and each decoder the 19 GiB the one before it left, `MemAvailable`
  staying at 12 GiB. The memory stall never passed 0.6%. Three runs of the pressing drain that came before it failed at
  the second or the third decoder (D7).

## The models the tests name (2026-12-25)

On the user's word ("download missing models required by the tests"). What is on disk, at which revisions and how each
file was checked: `models.md`, "Models the engine's tests name (installed 2026-12-25)" (13 directories on 2026-12-25,
the fourteenth since 2026-12-28; the script is
`scripts/b390_test_models_dl.sh`, its rows `scripts/b390_test_models.tsv`).

- **Host tests: 318 of 318, none skipped** (main build). The three that skipped for a model on 2026-12-24
  (`d1_decide_test_d1-2B`, `d1_decide_test_d1-Omni-2B`, `muse15_tokenizer_test`) pass, and so do the tokenizer tests
  that take the Kolibri, Qwen4 and Inkling tokenizers. The kernels-off build, configured without `HF_HOME` as
  upstream's CI does, keeps its three skips (315 passed).
- **Two configure-time switches are on** (build-directory settings; the tree was unchanged at `69f90512`, before the fold).
  `B70_QWEN4_MOE_SNAPSHOT` was set by hand to the Qwen4 export's snapshot: the command of 52 tests changed. The Inkling
  pair was found by the configure itself once the model and incoai's drafter were in the cache: 89 tests added, 23 of
  them on one card without reference data, 64 with reference data, 2 on two cards. 883 tests are registered. Nothing
  was recompiled either time: the 17 programs behind the 89 were in the first build.
- **GPU checks, one test at a time** (`scripts/b390-port/ctest/one_by_one/`, lists `b390_list_dl_{a,b,c,d}.txt`).
  - The first four models: `dspine_draft_test`, `dflash_load_checkpoint_test`, `dflash_profile_test`,
    `d1_pass_packed_bf16_test`, `d1_audio_server_test` pass; `d1_pass_packed_w8a8_test` skips (no W8A8 export here).
  - The 13 Qwen4 engine tests on one card pass: `qwen4_moe_dflash_test` and its `seqs`, `kv8`, `int4` and `full_pool`
    forms, the three `qwen4exp_verify_rows_bitwise_*`, `qwen4exp_media_test`.
  - The two that start the server ran with `B70_MAX_VRAM_GB=44`. `qwen4_moe_served_stop_vision_test` passes (40 s).
    `qwen4_moe_served_determinism_one_test` cannot pass here (`memory.md`, the table under the port's rule): with no
    cap the kernel kills the server, with a cap the prefix cache is off and two of its cells need one. Every other
    cell of it held.
  - Inkling 2 Mini (3 of its 23 run): `expert_fp_release_test`, `inkling2_dflash_loader_test`,
    `inkling2_snapshot_test` pass.
  - Muse Glimmer (5 of its 10 run): `muse_load_readback_test`, `muse_replay_determinism_test` pass; two fail,
    `muse_dflash_test` and `muse_verify_rows_bitwise_test` (both pass on `5941441`: "The rebase onto upstream
    `5941441`").
- **Muse's verify rows are wrong at 8 on this die.** `muse_verify_rows_bitwise_test` holds the multi-row verify lists'
  logits against the one-row step's, bit for bit. At 2 and at 4 rows they are equal over 256 positions of the prose
  prompt. At 8 rows, position 14, 193,687 of 202,048 logits differ, the most by 2.35. The test stops at its first
  failure: 16 rows and the other two prompts were not reached. `muse_dflash_test` shows what it means for a request:
  at K 3 the speculative ids are the plain greedy run's on all three prompts, 64 tokens each; at K 7 they part at the
  32nd token of the first (341 against 1936), at the same token on a second run. Qwen4's verify rows pass their
  bitwise test on this die today, so it is in Muse's own kernels for 8 rows, not in the multi-row path as such. Not
  looked for: the release `1.14.0` replaced those kernels, and on `5941441` both tests pass.
- **A server with no cap took the machine's whole memory once**, at 01:33: `memory.md`, "Without a cap the rule can
  take the machine's whole memory", and decision D6 in the plan.

## Qwen4-35B-A3B measured on the port (2026-12-27)

The first speed figures of the port on Qwen4-35B-A3B, against B-Line v1.5.11, in one battery period: the launcher
`run-b70-qwen4` (native context 262,144, `--parallel 1`), `b70-decode --ids` for the plain run, and B-Line's own
suite of correctness scenarios against both servers. The figures and the method: `benchmarks.md`, "The port against
B-Line on Qwen4-35B-A3B"; the memory: `memory.md`. In short: the port is ahead at everything measured (plain 34-36
against 26-28 tok/s, its MTP head 39 / 168 / 68 against B-Line's 37 / 51 / 40 on prose / code / cjk, the prompt pass
about level in bf16 and ahead with `l0-int8`), and both engines pass the same suite in full.

- `b70-decode` runs this model plain only: for Qwen4-35B-A3B it refuses `--spec mtp` ("served by b70-serve --spec mtp
  and measured by qwen4exp_mtp_test") and `--spec dflash`.
- The golden `.ids` files hold one token less than the `.txt` prompts: the texts end in a newline the files lack, so a
  server reading the text answers a slightly different prompt from `b70-decode --ids`.
- `run-b70-qwen4` defaulted to port 8080, as `run-b70-qwen38` did (both to `8093` since 2026-12-28); another
  program held 8080 that day, and both launchers failed to bind until `PORT=` named a free one.
- Stopped through a launcher, `systemd-inhibit` ends first (exit 143) and the engine follows within seconds; the
  launcher of the next start refuses meanwhile.
- Not done: these figures on mains; the long Qwen4 checkpoint tests (D4 stands).

## The third rebase, onto 1.15.0 (2026-12-27)

Your word "update and rebase our fork". Upstream's `main` had moved by three commits since `5941441`: 1.14.1, a
README commit, and 1.15.0 (300 files, +26,802/-7,445: 16 requests at once on two cards for every chat model). The
branch is `6bb6a44b`, `d07639ab`, `d5dc858e` on `87409661`; the tip before it is `b390-port-before-rebase3`
(`8034cf79`), local. Pushed to the fork on your word "push the port" (23:00 MSK): `git push --force-with-lease fork
b390-port`, a forced update of `8034cf79`; GitHub shows the tip under `aglyzov`. The plan's record:
`plan-upstream-pr.md`, its state block, T4, T13 and T22.

What the rebase changed in the patch, beyond context:

- **Commit 1 lost `cli::one_card_too_small` and its test.** Upstream's 1.15.0 decides `--parallel auto` by model,
  card count and request count (`cli::resolve_parallel` in `cli/parallel_auto.h`), with no fit check in the CLI: the
  error it reworded has no path left, and a plan too large is the planner's refusal now.
- **Commit 2's `MuseEngine::prepare_prefill()` is a call into upstream's.** Upstream lifted the Muse engine's
  prompt-pass scratch into the private `ensure_prefill_scratch(rows)` as our commit lifted it into the public
  `prepare_prefill()`; ours is now `ensure_prefill_scratch(0)`: the scratch and its tables, no prompt weight copies
  (those the first `prefill()` makes, as before). Muse's construction in `b70-serve` is upstream's pool-based one
  (`runtime::muse::served_pool`) with our call after it.
- **The prefix-cache warning's VRAM-limit case moved into upstream's `cli::prefix_cache_warning()`**, which 1.15.0
  introduced for the host's case: two defaulted parameters (`limit`, `held`), the limit's warning when the limit
  leaves less than the host has and the cache goes beyond it, the text as before; two checks in
  `tests/cli/prefix_cache_size_test.cc`.
- The rows of `docs/17-running-models.md` and `docs/18-development.md`: upstream's wording with our B390 sentence.

On `87409661`, on mains: the main build (366 s) and the kernels-off build (170 s); 348 host tests in either, all
passed; the model-free GPU suite 117 passed, 5 skipped (two cards), 2 failed (upstream's, the next section); T7's
two starts with the cap as before (`3113 7810 279 1118`; the launcher ready in 14 s over a 21.6 GiB pool).

The nine parts of `dflash_sampled_slots_test` (its successor names since 1.15.0) all passed. Each commit on its own
in the recut worktree (`recut_verify.sh`): `6bb6a44b` builds (323 s) and passes 348 host tests (as CI builds it:
345 passed, 3 skipped); `d07639ab` builds (181 s), 348 (345 and 3), the gate's test passes and `golden_server_test`
skips, as that commit says; `d5dc858e` builds (187 s), 348, the gate's test and `golden_server_test` pass (86 s);
in the CI build `prefix_server_test` failed once there, in a case that paces a mock engine by the clock
(`prefix_server_test.cc:269`, `again.cached != 12u`), 1 of 12 runs, the suite passing again as a whole: upstream's,
untouched by the branch.

## The fourth rebase, onto 2.0.0 (2026-12-30)

Your word "the intel-arc-inference-server upstream had a huge update. inspect the changes, see if B390 is supported now
and if not figure out how to add support, rebuild our binary". Upstream's `main` had moved by two commits since the
port's base: `eec43643`, the tag `v2.0.0` (03:04 +0100; 2,352 files, +168,260/-244,775), and `cdf51dee` (04:18, the
host tests). One engine now (`src/mqb`, "Modular Query Blocks"): a model is a plug-in under `src/model/` (qwen38, qwen4,
muse15, inkling2, flash_next, mistral5, d1, qwen_vision), and serving, scheduling, prompts, drafts, the KV page pool and
the cards are shared; several requests at once share KV pages (`--max-num-seqs`); the prefix cache gives pieces back
under host pressure (`PrefixCache::ease`) and is sized after the load for every model; `mlock` and the HostLocked kind
are gone from `l0::Mem`; `--layers` and `--spec-fixed-k` are gone, and `b70-decode`'s `--prefill` (the prompt pass is
its only path). The binaries are still `b70-serve`, `b70-decode`, `b70-visiond` and `b70-lookup`, the variables `B70_*`.

- **The B390 is still refused** (read at `cdf51dee`): `kCardModels` has no `0xB080`, `runs_build` checks the D270
  alone, and `Context::memory_bytes()` is `device_memory(dev_)`.
- **The branch is `b390-port-2.0`**, the same three commits on `cdf51dee`: `99fd2ef4` the limit, `bf356b6f` the gate,
  `f691637b` the pool (30 files, +634/-68). `b390-port` stays at `d5dc858e` on `87409661`, on the fork as it was. The
  rebase ran in a scratch worktree with rerere off per command and every conflict resolved by a script
  (`rebase2_resolve1.py`, `rebase2_resolve2.py` in `/tmp/opencode`): 33 blocks in 14 files, and three files the base
  had and 2.0.0 deleted. Three slips of the resolver, each caught by reading the patch back or by the configure (a
  comment's duplicated half-line, a test block left twice, a first character eaten from every side taken), were put
  right inside the commits they belonged to.
- **Kept as they were:** the card table and the usage sentences, `runs_build` for the `ptl-h` build and
  `Module::load`'s check for every card, `plannable_memory` against `MemAvailable` and the pool, the limit, the
  hardware tests.
- **Re-homed, where 2.0.0 moved the code:** the prefix cache's fitting under the limit (`cli::serve::prefix_cache` in
  `cli/serve_memory.cc`, 2.0.0's one place for every model; was `make_prefix_alloc` in `b70_serve.cc`); the help texts
  (`cli/serve_flags.h`, `cli/decode_flags.h`: the `Flags` structs left the two programs); the `ptl-h` GRF rule for the
  requant binary (`kernels/linear/CMakeLists.txt`, the renamed `linear_prompt_int8_requant_L${L}`; was
  `kernels/prefill/CMakeLists.txt`); `scratch_reserve_test`'s "large" kernel, renamed `linear_prompt_int8`.
- **Superseded by 2.0.0, and dropped from the patch:** `l0::held_memory()` (`Context::held_bytes()` counts `Mem` of
  kind Device and `ZeVm`'s objects since 2.0.0; `plannable_memory_test` asks it); `meminfo_kib` keeps one user, the
  plan's reader; `mlock`, `lock_host_memory` and the HostLocked kind (gone upstream); `MuseEngine::prepare_prefill`
  (the file is gone; `MqbServed::warm()` runs the prompt pass once at load, before the cache is sized).
- **The tap staging is upstream's design now:** `TappedPrompts::Facts::past` (src/mqb/speculation/tapped_rows.h)
  sizes every staging with rows behind the last: 255 for Qwen3.8 (`kProjectPad`, "a wide projection reads its rows
  padded to 256"), 256 for Qwen4, `kRows - 1` for Inkling, 0 for Muse. PR #46 (`db951f14`) has nothing left to carry
  and conflicts with the new tree; you closed it as obsolete the same day. The 1.15.0 form, uncommitted on
  `b390-port` until then, is parked as the branch `b390-port-tap-staging` (`b71c7143`, local): five files, ten lines.
- **The build** (`cmake` into the old `build/`, then `ninja -C build -k 0`, on mains, 15:11-15:20): 9,896 steps, exit
  0, 522 s; 8,468 kernels for `ptl-h` in `build/kernel_manifest.txt`. The compiler's log has a spill line in 519 kernel
  builds (a line per attempt, retries included; not the census of loaded binaries); `prefill_scratch_test` passes on
  this build, so no prompt-pass kernel's final binary has scratch, the requant binary with the GRF rule among them.
- **Host tests:** 406 of 406, 15 skipped (Mistral 5's, tekken, Flash-Next's and Mistral's plans, the
  `family_kernels_short` of models not here), 187 s.
- **Model-free GPU tests** (`ctest/v2/model-free.txt`: every test not labelled host whose command names no snapshot,
  the port's six first; `OUT=scripts/b390-port/ctest/v2 bash pool_gpu.sh`, 15:43-16:00, on mains,
  `ctest/v2/free-suite.out`): 212 passed, 9 failed, none skipped, no kernel fault line; in the rerun that followed the
  lowest `MemAvailable` was 6.83 GiB (a family copy with its drafter takes 38.9 GB on the card), the memory stall never
  above 0. The nine: seven Mistral 5 tests naming `mistralai/NemoChonk-Nano-95B-A7B-Preview`, which is not here
  (0.00 s each); `wait_rounds_test`, as at 1.15.0; and `prompt_order_test`, upstream's: 2.0.0 changed
  `tests/golden/edit-copy/rename-64k.json` (`scheduler.cc` became `mqb_scheduler.cc`) and not `rename-64k.ids`
  (2026-12-23), so "edit-copy/rename-64k: 65551 ids, the set's 65518; first difference at id 955" on every run
  (three); a mock server and the tokenizer, no card.
- **Qwen3.8-27B's own tests on one card** (2.0.0's `family_*` suite, 18 tests, and `golden_server_test`;
  `ctest/v2/qwen38-one-card.txt`; `qwen38-suite.out` 16:00-16:26, then `qwen38-rerun.out` 16:46-16:59): 18 of 19 pass.
  `golden_server_test` passes with the port's caps (the server `25.8 GB, of the host's memory, by the VRAM limit`,
  `max_len: auto -> 88064`; the decoder 21.5 GB; prose and code with prompt ids identical and 32/32 generated ids
  identical), once its decoder line lost `--prefill`, which 2.0.0's `b70-decode` refuses: upstream's slip, in
  `tests/server/golden_server_test.cc` on their tip (on this branch as `65eeef9a`, so the test runs). Four had aborted
on the dangling
  z-lab link ("Where", above). The one failure is `family_copy_drafts_qwen38_2_1_test` (urakozz's DFlash 2 W4A16
  export, the launcher's default drafter), the same on three runs and with `--tied-drafts`: "G: request 0's 7 drafts
  at position 78, alone: 6 of 8 ids; id 6: 469 and 1118". The 127 generated ids are the same in every run (drafting is
  lossless); what differs is the drafter's own draft tree at one place between its one-request list and its lists among
  others, and the alone id is not a branch of the tree offered among others. All three drafters keep 1.2-1.6 of 7 drafts
  a round on that test's text. New in 2.0.0; whether a B70 passes it is not known here.
- **The speeds:** `benchmarks.md`, "The port on 2.0.0 on this B390". Two facts of 2.0.0 on this die beyond them: the
  planner spends what the limit leaves on prefill scratch (16.35 GB under `MAX_VRAM_GB=48`, and the host had 5.30 GiB
  with the server idle, `ctest/v2/launcher_check.out`); and "draft trees are on in the model's settings, but this build
  has no kernels that verify them here": `rows_tree_names` (src/model/qwen38/tp_names.cc) names four `_TREE` kernels
  that no CMake rule of 2.0.0 builds (none in the manifest, on any die), so Qwen3.8's drafts are verified as one chain.
- **The launcher:** 2.0.0's loader refuses compressed-tensors checkpoints by name (docs/02-formats.md: "refused by
  name at load"; 1.15.0's converted them in memory), so `run-b70-qwen38`'s default, the uncensored pack, does not load
  on this branch ("an llm-compressor (compressed-tensors) checkpoint, which the engine does not load"). With `MODEL=`
  the GPTQ export the launcher passes its check (ready in 66 s, one request, one SIGTERM in 3 s) and the fault shape
  holds (`restore_tail_served.sh`, new: A of 9,240 ids in 17 s, A2 of 8,940 ids with "restore restart 4096 of 8940" in
  12 s, no fault line). Not built: a converter from compressed-tensors to the GPTQ g64 layout.
- **Your decisions that day:** the launcher's default is the GPTQ export from now on ("let's use the default GPTQ
  quant for now"; the pack by `MODEL=` on 1.15.0), its cap 40 ("let's lower the limit"), PR #46 closed as obsolete,
  and the store to be a subvolume of its own (`scripts/models-store/make_subvolume.sh`; `models.md`, "The store").
  The launcher with its new defaults, 18:10 (`ctest/v2/launcher_check_40.out`): ready in 15 s, 42.9 GB held by the
  limit (11.63 GB of it prefill scratch), the host left 9.31 GiB idle against 5.30 at 48, one request, one SIGTERM
  in 4 s, no fault line. Its refusal path again with a copy of `sleep` named `b70-serve`: exit 1 at once.

## The rebase onto `7b112044`, and the pull request's preparation (2026-12-31 and 2027-01-01)

Your word "are we confident enough in our port to open a pull request upstream?", then on the answer ("the code is close
to ready; the opening is not"): "let's do N2 first, then N1". N2 is this section: the branch on upstream's `main` of the
day, proven there as CI proves a branch, its texts true to 2.0.0. N1 is the comment on #38, at the end.

- **What the answer rested on** (read 01:5x from the clone and GitHub's API): the port's own lines, +636/-69 in 30
  files with their tests, every change to shared code behind `is_b390` or behind "no limit given" but the build check
  `Module::load`, which `runs_build` makes a no-op outside the D270 and the B390 (`hardware_pair_test`'s pairs); issue
  #38 open since 2026-12-25 19:45 UTC with no comment and never updated, while between 12-30 and 12-31 the maintainer
  merged five PRs (#40, #44, #45, #50, #58) and closed two (#49; #52, +6147 lines, as going "in a different direction
  than the project"); `CONTRIBUTING.md`: an issue first for anything larger than a small fix; `CLA.md`: a grant of
  rights, irrevocable and covering the commercial licence, before any outside pull request is merged.
- **Upstream had moved** since the fourth rebase: eight commits from `cdf51dee` to `7b112044` (2026-12-30 and -31; 19
  files, +553/-81), the scheduler's full-pool fixes (#40, #44, #50) and four of the host tests' timing. Two touch files
  the port touches, `docs/17-running-models.md` and `tests/CMakeLists.txt`, in other hunks. The B390 is still not named
  there (`git grep -i b390 origin/main -- src tests`: nothing), nor is any limit.
- **Upstream moved again** while the machine slept: four commits to `bce73ee4` (the tag `v2.1.0` at `45e18b67`,
  2026-12-31 04:56, then three; 526 files, +19830/-5188, 11 of the port's 30 files among them); the B390 is still
  not named there and there is no limit. `git merge-tree` merges the tip onto it without a conflict; not rebased, not
  built: the fifth rebase is for the day the pull request opens, on whichever `main` is that day's.
- **The rebase** (02:00:54, a plain `git rebase origin/main`, rerere off): no conflict. `git range-diff
  cdf51dee..65eeef9a origin/main..HEAD` found the four patches `=`, and the port's added and removed lines were the old
  series' by md5. The old tip is kept as the local branch `b390-port-2.0-cdf51dee` (`65eeef9a`): what the fork has, what
  was measured on the GPU and what `build/` holds.
- **The messages, true to 2.0.0.** The three port commits' messages were 1.15.0's, carried through the third and the
  fourth rebase: the gate's named `l0::held_memory`, locked host memory, `MuseEngine::prepare_prefill` and the Muse
  measurement that went with the last; the limit's named `cli::one_card_too_small`, gone since 1.15.0; the pool's said
  the golden test passes, which on 2.0.0 it does only once its decoder line has lost `--prefill`. Reworded to what the
  commits hold (`/tmp/opencode/pr-7b112044/msg1-4.txt`, applied by an `editor.sh` in a `reword` rebase), each claim read
  against the patch: `l0::Context::held_bytes`, `cli::serve::prefix_cache` in `cli/serve_memory.cc`,
  `linear_prompt_int8_colmax` in `linear_prompt_int8_requant_L0` and `_L1`, `drafter_candidate_stage1` as the test's
  old kernel and the rule that builds the new one, `MqbServed::warm` (`src/mqb/serve/mqb_serve.cc:314`, the cache at
  360), what `hardware_pair_test` and `pipeline_args_test` cover. No message quotes a speed.
- **The hardware page** (`docs/01-hardware.md`, the B390 section, in the gate commit): its speeds were 1.15.0's and one
  sentence was never measured on 2.0.0. Now, from the 2.0.0 logs under `scripts/b390-port/ctest/v2/` (2026-12-30,
  mains): plain 7.1, 7.0 and 6.9-7.2 tokens/s on prose, code and cjk (`t19/*.err`, two passes: 7.11/7.07, 6.96/6.98,
  6.88/7.23); the MTP head 9.5-10.0, 15.5-16.0 and 9.3-9.5 (9.53/10.04, 15.52/16.04, 9.34/9.48); the DFlash 2 drafter
  14.9, 29.6-33.1 and 8.6-8.9 (14.87/14.90, 33.07/29.56, 8.91/8.60); the prompt pass 400, 591 and 523 tokens/s bf16 and
  905, 1,079 and 955 int8 at 2,048, 8,000 and 32,000 tokens (`t20-2k8k32k/*.out`: 399.84, 590.97, 522.58; 905.19,
  1,079.49, 955.31). The 512 and 4,096-token figures are gone (the 512 row carried the first prompt's kernel builds on
  2.0.0; `benchmarks.md`), and "at a 64k context and no limit the server holds about 45 GiB and leaves such a host about
  8 GiB" gives way to what the launcher's checks read on 2.0.0: under `--max-vram-gb 40` the host is left 9.31 GiB with
  the server idle, 5.30 under 48 (`launcher_check_40.out`, `launcher_check.out`).
- **The series now:** `9cafd077` the limit, `7093b5d5` the gate (with the page), `ef88e279` the pool, `8f19d221` the
  golden test's line; 30 files, +637/-69 over `7b112044`. Outside `docs/01-hardware.md` the new tip against the old one
  is upstream's eight commits, added and removed line for line.
- **Host tests on the tip**, as CI builds it: a fresh `cmake-build-ci/`, configured without the model cache as CI's
  runner is, kernels off, no GPU (`cmake --build --target host_tests -j`, `ctest -L host -j8`; on battery, the governor
  `powersave`; `/tmp/opencode/host-7b112044.log`): 375 registered, 357 passed, 18 skipped, none failed, in 210 s,
  02:17 on 2026-12-31 to 13:46 on 2027-01-01. The lid closed at 02:20 and the machine slept to 13:41 in between; the
  build's own clock is 279 s for 935 steps.
- **A first run, in the old `cmake-build-ci`** (its cache of 2026-12-27 knew the model cache): 376 registered, 365
  passed, 10 skipped, and `inkling2_family_test` aborted, 222 s (`/tmp/opencode/*-7b112044-staledir.log`, kept): it had
  its snapshot, ran on the null driver and threw "cannot open kernel binary: .../kernels/support_scratch_reserve.bin",
  which a kernels-off build has none of. The branch touches nothing on that path (Inkling's code, `Module::load`'s
  opening of the file, `reserve_scratch`, the launcher), and why the test's `SKIP_REGULAR_EXPRESSION` ("cannot open
  kernel binary") did not take it was not looked into. In the fresh directory the snapshot is not known and the test
  skips at once, as on CI. The old directory was removed for the run above; 935 steps remake it.
- **Not run on the tip on the GPU:** anything; the GPU counts of "The fourth rebase" are `65eeef9a`'s. What the eight
  commits under them change on the card (the scheduler's full pool, the prefix cache's giving pages back) is unmeasured
  here.
- **Not pushed.** The fork's `b390-port-2.0` is still `65eeef9a`: publishing the rebased tip rewrites a branch that is
  published, which waits for your word and your choice of name (the same, or a new one).
- **`build/` is `65eeef9a`'s** binary still (base `cdf51dee`, the one the launcher checks and the speeds below were read
  from), untouched; the tip was built kernels off only. A `ninja -C build` on the clone builds the tip, which no GPU
  test has run.
- **`wait_rounds_test` on 2.0.0**, read from its log for the comment: of 264 two-card wait kernels launched alone on
  this GPU, 40 are "TOO LONG" at the engines' rounds and 5 "TOO SHORT"; the "24 ... over their bound" of the 1.15.0
  entry is that day's count.
- **The plan** (`plan-upstream-pr.md`, kept out): a state block of 2027-01-01; T11, the pull request's "what ran"
  section, written for 2.0.0 there; T9 (where the speeds belong) and T14-T16 (open it, the grant, watch CI) wait for
  the maintainer.
- **N1, the comment on #38** (13:48 on 2027-01-01, under your account, on your word "then N1"; re-read first: still no
  comment on it): the branch on 2.0.0 and on the fork, the rebase onto `7b112044` with the host tests on that tip, the
  trial merge onto `bce73ee4` unbuilt, the GPU counts with `prompt_order_test` and `wait_rounds_test` as upstream's own
  on this die and the drafter's one failure, and the question of one pull request or two; the text in
  `/tmp/opencode/issue38-comment.md`,
  https://github.com/urakozz/intel-arc-inference-server/issues/38#issuecomment-8279262828. A slip on the way: the first
  attempt's shell line had a quoting error and ran nothing (the comment count was read before and after). The answer:
  not in at 13:49.

## The fifth rebase, onto 2.1.0 (2027-01-01)

Your word "the upstream has moved on, let's rebase and update everything once more" (13:56). Upstream's `main` had moved
by four commits since the rebase onto `7b112044`: `45e18b67`, the tag `v2.1.0` (2026-12-31 04:56; 468 files,
+14585/-5017: Mistral 5 Nano on two cards, Muse Glimmer 1.5 writing up to 12 % faster, the newest request waiting
when the cards are full, Inkling 2 Mini the same alone and beside others, `--prefix-cache-disk` storing a long chat
to its end when the RAM is full of idle ones, "a setup that cannot run says which one can"), `84201087` (#59, Berghain:
a short prompt no longer waits for the burst of long ones), `7fc8e812` (README and docs) and `bce73ee4` (#60, Mistral 5
Nano reads images); 526 files, +19830/-5188 in all, 11 of the port's 30 among them. The B390 is still refused there the
same three ways: `kCardModels` has no `0xB080`, `runs_build` checks the D270 alone, and `Context::memory_bytes()` is
`device_memory(dev_)`; there is no limit, and `GPUReclaim` is named nowhere.

- **On the power, your choice** (asked before the GPU half: 60 %, `powersave`): "wait for mains". Mains came during the
  builds, after 13:58 and before 14:14.
- **The rebase** (13:58, a plain `git rebase origin/main`, rerere off): no conflict. `git range-diff
  7b112044..8f19d221 origin/main..HEAD`: three commits `=`, the first `!` for one context header alone (`hardware_gate`
  lost its `Parallel asked`); the port's added and removed lines are the old series' by md5. The tip before is kept as
  the local branch `b390-port-2.0-7b112044` (`8f19d221`). The series: `518d23bc` the limit, `2711c22b` the gate,
  `27e8a717` the pool, `b0e9a8a3` the golden test's line; 30 files, +637/-69 over `bce73ee4`. Read where the hunks of
  both sides meet, file by file: the B390 section still ends before "Two and four cards" (whose paragraph upstream
  reworded), the GRF rule still wraps `linear_prompt_int8_requant_L0` and `_L1` (upstream added
  `linear_rows_int8_int4_offset_M16` and an int4 form elsewhere in that file), the usage lines, the docs rows and the
  test registrations are as they were, and `golden_server_test` is untouched upstream, so it still needs the fourth
  commit. Nothing re-homed.
- **The build** (`build/`, kernels for `ptl-h`, `ninja -C build -k 0`, 13:58-14:03, its first minutes on battery): 1,291
  steps, exit 0, 326 s; the compiler's log has spill lines in 62 kernel builds (a line an attempt, as at 2.0.0; the
  census is `prefill_scratch_test`'s, in the GPU half); 8,477 kernels in `build/kernel_manifest.txt` (8,468 at 2.0.0).
  `build/`'s binary is the tip's from 14:03 on.
- **Host tests in `build/`** (kernels on; 989 tests registered, 453 of them host; `-j8`): the first run, 14:03-14:07 on
  battery and without `HF_HOME` in the environment: 415 passed, 26 skipped, 12 failed, 243 s. The twelve are 2.1.0's
  new `family_plan_{qwen38,qwen4}_drafter{1,2,3}_test` and `family_rows_{qwen38,qwen4}_N[_own]_test`, each "model not in
  local HF cache" under `/home/smart/.cache/huggingface`, the default cache: they resolve their drafter by repo id at
  run time. Rerun with `HF_HOME=$HOME/local/models/hf-cache`, as `pool_gpu.sh` exports: 12 of 12
  (`/tmp/opencode/host-2.1-rerun12.log`). Then the whole suite with it, on mains (14:15-14:18): 432 passed, 21 skipped,
  none failed, of 453, in 198 s (`/tmp/opencode/host-2.1-hfhome.log`). The 21 skipped need models not here: Mistral 5
  Nano's thirteen and `tekken_test`, Flash-Next's five, two of d1's short kernels. So this tree's host tests want
  `HF_HOME` in the environment, as the launcher has it, or the drafter tests look in the default cache and abort.
- **The CI-equivalent** (a fresh `cmake-build-ci`, configured without the model cache, kernels off; 978 steps, 233 s,
  14:07-14:11): host tests 409 registered, 374 passed, 35 skipped, none failed, 174 s
  (`/tmp/opencode/ctest-ci-2.1.log`). The day before it was 375 and 357: 2.1.0 adds host tests that need no model.
- **The GPU half's lists**, made from `build/`'s test list (`ctest --show-only=json-v1`; `json` alone is refused by
  CMake 4.5): `ctest/v3/model-free.txt`, every test not labelled host whose command names no snapshot, 245 names, the
  port's six first (221 the day before; the 24 new are 15 of Mistral 5 Nano's, 4 of Flash-Next's, and
  `drafter_rows_kernels_test`, `inkling2_halves_test`, `model_limits_refusal_8_test`, `model_limits_refusal_9_test` and
  `muse_rows_int8_test`), none of the old gone. Qwen3.8's one-card list is the 19 of `ctest/v2/qwen38-one-card.txt`, all
  still registered.
- **`t20_speeds.sh` takes `ARGS=`** since today: the bench runs' extra arguments, `--max-len 40000 --max-vram-gb 40`
  for the 32,000-token rows, which the 2k8k32k run of 2026-12-30 had no way to pass.
- **The other session's file**, `image-generation.md`, changed under way (14:01, research only): not touched.
- **Pushed** (14:37, on your word "commit and push"): the tip is on the fork as `b390-port-2.1`, a new branch, since
  a push under `b390-port-2.0` would rewrite what is published; there `b390-port-2.0` stays at `65eeef9a` and
  `b390-port` at `d5dc858e`.
- **The GPU half**, on your word "Go now, all of it", on mains from 14:20 (the model-free suite first, then Qwen3.8's
  19, the launcher check, the fault shape and the speeds), each stage read before the next began:
- **The model-free GPU suite** (`ctest/v3/model-free.txt`, 245 tests; `OUT=ctest/v3 BUDGET=7200 TIMEOUT=900 SAMPLE=2`,
  `pool_gpu.sh`; 14:20-14:39 on mains, 1,139 s; `ctest/v3/free-suite.out`, `results.log`): 176 passed, 50 skipped, 19
  failed, no kernel fault line; the lowest `MemAvailable` 39.9 GiB (`gpu_memory-free.log`). The port's own six first:
  `plannable_memory_test` (11.60 s), `scratch_reserve_test`, `prefill_scratch_test`,
  `prefill_scratch_fp32_operands_test` and `launch_test` pass, and `scratch_size_test` fails, below. The 50 skipped: 16
  for `urakozz/NemoChonk-Nano-95B-A7B-Preview-W4A16-g64-AutoRound` and 14 for
  `urakozz/QwenN-Flash-Next-int3-experts-g64-GPTQ`, not here; 9 whose snapshot argument is not a directory; 4 that need
  two GPUs; 7 for want of reference data or of extra binaries. Of the 19 failed, 16 are `two_cards` family tests of
  Mistral 5 Nano and Flash-Next, stopped at 0.00 s (two GPUs, and their models, not here); `prompt_order_test` and
  `wait_rounds_test` fail as at 2.0.0, the first on the stale `rename-64k.ids` (65551 ids, the set's 65518, first
  difference at id 955), the second with 27 of 264 launches too long and 10 too short (40 and 5 the day before: timings
  that move with the machine); and `scratch_size_test` fails, new.
- **`scratch_size_test` fails on 2.1.0, on the B70's die as on this one.** Eight binaries,
  `attention_rows_halves_M{8,16}_Q{24KV8,12KV4}_F[_KV8]_TREE_PG2048`, declare 32,768 B of scratch a thread, twice
  `l0::Context::kScratchReserve` (16,384): Inkling 2 Mini's decode attention far into a chat
  (`src/kernels/attention/step_window_halves.cl`, new in 2.1.0), in its draft-tree variants; their chain variants
  take 2,048 B here. The test reads the binaries' zeinfo, so no card is needed, and the same eight compiled here for
  `bmg-g31` by the build's own command (`/tmp/opencode/kvar/`) declare the same 32,768 B. IGC 2.44.5 spills about
  300 B of registers; the 32 KB is private memory of the tree path, which walks a tile's last rows one at a time in a
  loop over the rows. So 2.1.0's own invariant fails, on any die built with this toolchain, and the port changes
  nothing for it: for the pull request it is a finding to tell the maintainer. On this machine the consequence is
  plain: compute-runtime 26.44 is before 26.48, where a scratch buffer that grows under lists still using it is the
  fault shape of `scratch_reserve_test`'s header, so until it is fixed upstream, `run-b70-inkling` (a drafter by
  default, `SPEC=dflash`) is not to be started on this build; every kernel Qwen3.8 launches is under the reserve.
- **Qwen3.8-27B's own tests on one card** (`ctest/v3/qwen38-one-card.txt`, the 19 of the day before; `OUT=ctest/v3
  BUDGET=5400 TIMEOUT=1500 SAMPLE=2`, `pool_gpu.sh`; 14:40-15:11 on mains, 1,888 s; `qwen38-suite.out`): 14 passed, 4
  skipped, 1 failed, no kernel fault line; the lowest `MemAvailable` 3.77 GiB (`gpu_memory-qwen38.log`): a family copy
  with its drafter takes the more of the card on 2.1.0. `golden_server_test` passes with the port's caps, the server
  25.8 GB by the limit and a decoder 21.5 GB: prose, code and cjk with the prompt ids identical and 32/32 generated ids
  `b70-decode`'s (94 s). The failure is `family_copy_drafts_qwen38_2_1_test`, as at 2.0.0 and at the same place ("G:
  request 0's 7 drafts at position 78, alone: 6 of 8 ids"). The four skips are new to this list:
  `family_drafts_qwen38_1_test` and the three `family_judge_qwen38_1_{l0,kv8,int8}_test` now need reference data
  (`build/no-reference-data/qwen38/df2-drafts/own/code.txt`, `qwen38/golden/prose.golden.safetensors`), not here.
- **The launcher check** (`run-b70-qwen38` with its defaults, `b390_launcher_check.sh`; 15:11-15:12 on mains;
  `ctest/v3/launcher_check.out`): the card line "42.9 GB, of the host's memory, by the VRAM limit"; the plan as on 2.0.0
  (weights 17.2 GB, KV 9.9, drafter 1.4, prefill scratch 11.6); the warning that `--prefix-cache-gb 4` takes more than
  the limit leaves (38.8 GiB of the 40 on the card); `spec: auto -> dflash`, and still "draft trees are on in the
  model's settings, but this build has no kernels that verify them here": the `_TREE` kernels 2.1.0 adds are Inkling's,
  so Qwen3.8's drafts run as one chain, as on 2.0.0. The host is left 8.28 GiB with the server idle (9.31 the day
  before), ready after 54 s (15 s then: the first start after the suites, the files cold); one request, http 200;
  stopped on one SIGTERM, gone in 3 s; no fault line.
- **The fault shape** (`restore_tail_served.sh`; 15:12-15:13; `ctest/v3/restore_tail.out`): ready in 15 s; A of 8,910
  ids answered in 17 s (the prompt read at 527 t/s), B in 4 s, A2 of 8,610 with "restore restart 4096 of 8610" in 8 s;
  no fault line.
- **The runtime, on your question "how to update the runtime?"** (read 14:5x): `intel-compute-runtime 26.44.40734.8`
  (CachyOS's build of Arch's package, 2026-12-06), `intel-graphics-compiler 2.44.5`, `intel-gmmlib 22.10.2`,
  `level-zero-loader 1.34.0`. Nothing newer is to be had: `checkupdates` lists nothing (CachyOS's and Arch's
  repositories both at 26.44), Intel's newest public release is the same 26.44.40734.8 (published 2026-11-26), and the
  AUR's binary package is at it too. The 26.48 of `scratch_reserve_test`'s header is not published yet. When it is:
  `arch-update` with no engine running and memory to spare (`memory.md`'s checklist, item 7); a new compiler moves the
  toolchain stamp, so the kernels are rebuilt (about nine minutes), and `scratch_size_test`, `prefill_scratch_test`, the
  model-free suite and the launcher check run again.
- **The speeds** (15:14-15:46 on mains; `t19.out`, `t20-2k8k32k.out`, `t19/`, `t20-2k8k32k/`, `t19-plain/`;
  `benchmarks.md`, "The port on 2.1.0 on this B390"). By `--ids`, 128 ids, two passes each: plain 6.32/7.33 on prose,
  6.49/7.21 on code, 6.69/7.30 on cjk, the first pass the machine's first minute after the suite; two more passes of
  the plain runs alone (15:40-15:46): 7.09 and 7.16, 7.23 and 6.89, 7.15 and 7.18, every run's ids pass 2's. The MTP
  head 9.88/10.10, 15.60/15.77, 9.55/9.60; the DFlash 2 drafter 15.71/15.71, 31.52/30.99, 9.66/9.36; the drafter's ids
  the plain run's in all twelve comparisons. The prompt pass by `--bench --prefill-length 2000,8000,32000 --max-len
  40000 --max-vram-gb 40`: bf16 407, 648 and 573 tokens/s at 2,000, 8,000 and 32,000 (4,920, 12,349, 55,875 ms), int8
  1,001, 1,048 and 924 (1,997, 7,632, 34,618 ms). Against 2.0.0: plain and the drafters level, the bf16 prompt pass a
  tenth faster from 8,000 tokens, int8 11 % faster at 2,000 and 3 % slower from 8,000. No kernel fault line in the
  whole GPU half.
- **The fifth commit**, `df2cfec5` (15:52): `docs/01-hardware.md`'s figures made 2.1.0's from these logs (plain
  7.1-7.3, 6.9-7.2 and 7.2-7.3, three passes each; the MTP head 9.9-10.1, 15.6-15.8, 9.6; the DFlash 2 drafter 15.7,
  31.0-31.5, 9.4-9.7; the prompt pass 407, 648, 573 and 1,001, 1,048, 924). It stands on top of the four rather than
  folded into the gate commit, so that the fork's `b390-port-2.1` takes it as a fast-forward, which it did at 15:55
  on your word; it is to be folded at the next rebase, before the pull request.
- **The comment on #38, edited in place** (15:55, on your word "update the Issue comment"; the issue still had the one
  comment and no answer): the text of 13:48 made the 2.1.0 state's, with a note at its head saying it was edited: the
  five commits on `bce73ee4` and the fork's `b390-port-2.1`; both host counts; the GPU counts of the GPU half, with
  `scratch_size_test` as upstream's on the B70's die too; and the question of one pull request or two as before. The
  text in `/tmp/opencode/issue38-comment.md`,
  https://github.com/urakozz/intel-arc-inference-server/issues/38#issuecomment-8279262828 (2,665 characters).
- **The launchers' headers** (comments only; `bash -n` clean on all four): `run-b70-qwen38`, `run-b70-inkling`,
  `run-b70-muse` and `run-b70-qwen4` name `b390-port-2.0` and 2.1.0 since today; the Qwen3.8 one notes 2.1.0's plan
  under 40 (above); the Inkling one warns off its drafter on this build (the `scratch_size_test` bullet). The refusal
  path of each, with a copy of `sleep` named `b70-serve` (15:48): exit 1 in half a second, nothing started.

## The sixth rebase, onto 2.2.0 (2027-01-01)

Your word "meanwhile the intel-arc-inference-server got updated again. let's rebase our port". Upstream's `main` had
moved by one commit since the fifth rebase, fetched at 16:51: `5772282f`, the tag `v2.2.0` (2027-01-01 12:31 +0100;
454 files, +11931/-6842: Mistral 5 Nano reads pictures with `--vision on`, several in one chat and 16 requests with
pictures at once; a short prompt and the next turn of a chat start while long prompts are read, "the first word comes
after 1.2 s (50.1)" on Muse Glimmer 1.5 with two cards; a chat request without tools always answers in text). Four of
the port's 30 files are among them: `README.md`, `docs/17-running-models.md`, `src/kernels/linear/CMakeLists.txt` and
`tests/CMakeLists.txt`. The B390 is still refused there the same three ways: `kCardModels` has no `0xB080`,
`runs_build` checks the D270 alone, and `Context::memory_bytes()` is `device_memory(dev_)`; there is no limit,
`GPUReclaim` is named nowhere, and no line of the change names this card or an integrated GPU.

- **The rebase** (16:52, a plain `git rebase origin/main`, rerere off): one conflict, in the first commit's hunk of
  `tests/CMakeLists.txt`'s `B70_HOST_TESTS` list. 2.2.0 deleted `verify_attn_test` (its executable, its source
  `tests/model/qwen38/verify_attn_test.cc` and its line in the list), and the port's `vram_limit_test` sits two names
  beyond that line. Resolved as upstream's list plus the port's name; the other three files merged by themselves. The
  tip before is kept as the local branch `b390-port-2.0-bce73ee4` (`df2cfec5`). `git range-diff bce73ee4..df2cfec5
  origin/main..HEAD`: four commits `=`, the first `!` for that one context line; the port's added and removed lines
  are the old series' by md5; 30 files, +637/-69 over `5772282f`.
- **The fold**, as the fifth rebase left it (16:54): `df2cfec5`, the page's figures, into the gate commit by a fixup
  (`git rebase -i` with one `fixup` line after the gate's). No conflict, since its lines of the page (114-118) and the
  pool commit's (106-108) do not meet. Four commits now: `d6c1bac1` the limit, `4730687b` the gate (26 files, +443/-77,
  with the 2.1.0 speeds in `docs/01-hardware.md`), `c20ae667` the pool and `271e5a26` the golden test's line; the
  tree is the five-commit tip's (`11fb1dc9`), and the author dates are kept.
- **Read where the hunks of both sides meet**, file by file: the README's B390 paragraph sits after the D270's line
  (2.2.0 changed 76 lines of that file elsewhere); the two flag rows of `docs/17-running-models.md` are where they
  were; the GRF rule still wraps `linear_prompt_int8_requant_L0` and `_L1` (2.2.0 changed a comment 130 lines below);
  and nothing new reaches a card by a path the port changed: 2.2.0 adds no `memory_bytes()` call site and removes
  none, `common/host_memory.h` gains an exception type (`HostShort`) and no reading, and `src/cli/CMakeLists.txt` is
  untouched, so no executable is added.
- **The build** (`build/`, kernels for `ptl-h`, `ninja -C build -k 0`, 16:55-17:01, on mains): 1,078 steps, exit 0,
  342 s. Sixteen kernels compiled (2.2.0's media kernels, two of them new, and `scratch_spill`), each with "Build
  succeeded." and no spill line; the other 8,390 came from the compile cache. 8,406 kernels in
  `build/kernel_manifest.txt` (8,477 at 2.1.0): the prune step removed 73 of 2.1.0's two-card attention variants (47
  `attention_step_walk_*` and 26 `attention_rows_*`, all `_T32_Q12KV2`, `M1` to `M8` and `M16`, dropped with
  `verify_attn_test`), and 2.2.0 declares two media kernels; none of the port's and none of the eight
  `attention_rows_halves_*` of `scratch_size_test` (their files are 14:00's, unbuilt). `build/`'s binary is the tip's
  from 16:57:35; both usage texts name `--max-vram-gb` and "one Arc B390".
- **A slip, put right**: the build re-ran CMake (2.2.0 changed `CMakeLists.txt`) with no `HF_HOME` in the environment,
  against the rule in "Where". One trace: `B70_MISTRAL5_TEKKEN_JSON` of `build/CMakeCache.txt` resolved under
  `~/.cache/huggingface`, the default cache. Neither that path nor the one before exists (the model is not here), so
  nothing built or tested differs. `cmake -S . -B build` under `HF_HOME` at 17:02 put the line back; `ninja` then ran
  the manifest's two steps and nothing else.
- **Host tests in `build/`** (kernels on; 1,002 tests registered, 487 of them host; `pool_build.sh`, which exports
  `HF_HOME`; 17:03-17:06 on mains, 221 s; `ctest/pool/host_main.log`): 466 passed, 21 skipped, none failed. The
  skipped are 2.1.0's 21 (Mistral 5 Nano's thirteen, `tekken_test`, Flash-Next's five and two of d1's short kernels).
  The port's four (`vram_limit_test`, `hardware_pair_test`, `pipeline_args_test`, `prefix_cache_size_test`) pass. The
  34 more than 2.1.0's 453: the thirty `small*` tests, relabelled `host` in 2.2.0 (they link `libze_loader` and open
  no GPU device: the engine's host side on the null driver; at 2.1.0 they ran in the GPU half's model-free suite),
  five new (`host_plan_test`, `own_rounding_lint_test`, `pool_rows_test`, `small_family_lists_test`,
  `small_family_mail_test`), seven renamed (`berghain_*` to `andermatt_*`), and `verify_attn_test` gone.
- **The CI-equivalent** (a fresh `cmake-build-ci`, configured without the model cache, kernels off; 1,006 steps, 266 s,
  17:06-17:11): host tests 443 registered, 408 passed, 35 skipped, none failed, 201 s (`ctest/pool/host_ci.log`); the
  35 are 2.1.0's set. The suite's first run was cut at 440 of 443 by the session's ten-minute limit on a command
  (`/tmp/opencode/host_ci-2.2-partial.log`), so it ran again whole, 17:13-17:16; `pool_build.sh` whole takes longer
  than that limit on this tree.
- **The GPU half's lists**, made from `build/`'s test list (`ctest --show-only=json-v1`): `ctest/v4/model-free.txt`,
  every test not labelled host whose command names no snapshot, 224 names, the port's six first: the 245 of 2.1.0
  less the thirty `small*` tests now host, plus `experts_routed_test` and `model_limits_refusal_10_test` to `_17_test`.
  `ctest/v4/qwen38-one-card.txt` is the 19 of `ctest/v3`, all still registered.
- **The launchers' headers** (comments only; `bash -n` clean on all four): `run-b70-qwen38`, `run-b70-inkling`,
  `run-b70-muse` and `run-b70-qwen4` name `b390-port-2.0` and 2.2.0 since today, after 2.1.0 the same day; the Inkling
  one's warning names the builds of 2.1.0 and 2.2.0, its eight kernels being the same binaries in both; the Qwen3.8
  one records 2.2.0's plan under 40 beside 2.1.0's (`memory.md`, the checklist's item 4, too). The refusal path of
  each, with a copy of `sleep` named `b70-serve` (after 17:06, the CI build running beside it): exit 1 in 0.7-1.1 s,
  nothing started; again for the Qwen3.8 one after that edit: exit 1 in 0.6 s.
- **The GPU half, a quick subset on your word** ("start the gpu tests (do a quick subset if possible). then update the
  notes, commit and push both the notes and the port. update the issue comment"), on mains, 17:34-17:38:
- **The port's six and `golden_server_test`** (`pool_gpu.sh`, `OUT=ctest/v4 BUDGET=1200 TIMEOUT=900 SAMPLE=2`;
  17:34-17:36, 112 s; `ctest/v4/quick-suite.out`, `results.log`): `plannable_memory_test` (9.77 s),
  `scratch_reserve_test`, `prefill_scratch_test`, `prefill_scratch_fp32_operands_test` and `launch_test` pass, and
  `scratch_size_test` fails as at 2.1.0, on the same eight binaries
  (`attention_rows_halves_M{8,16}_Q{24KV8,12KV4}_F[_KV8]_TREE_PG2048`, 32,768 B of scratch a thread against the
  16,384 reserved; 5,882 binaries, 687 with scratch), whose source and `kScratchReserve` 2.2.0 does not touch and
  whose files it did not rebuild. `golden_server_test` passes (98.63 s): the server 25.8 GB by the limit and a decoder
  21.5 GB; prose, code and cjk with the prompt ids identical and 32/32 generated ids the decoder's. The lowest
  `MemAvailable` 4.88 GiB, the highest `GPUActive` 45.62 GiB; no kernel fault line.
- **The launcher check** (`run-b70-qwen38` with its defaults, `b390_launcher_check.sh`; 17:36-17:37 on mains;
  `ctest/v4/launcher_check.out`): the card line "42.9 GB, of the host's memory, by the VRAM limit"; the plan as on
  2.1.0 (weights 17.2 GB, KV 9.9, drafter 1.4, prefill scratch 11.6; 74 pages of 2048; the prefix cache 4.3 GB
  pinned); the warning that `--prefix-cache-gb 4` takes more than the limit leaves (38.8 GiB of the 40 on the card);
  `spec: auto -> dflash`, the drafts verified as one chain, as on 2.1.0. The host is left 5.74 GiB available with
  the server idle (8.28 on 2.1.0: 21.22 GiB of the driver's pool was still held after the tests before), ready
  after 23 s; one request, http 200; stopped on one SIGTERM, gone in 3 s; no fault line.
- **The fault shape** (`restore_tail_served.sh`; 17:37-17:38; `ctest/v4/restore_tail.out`): ready in 27 s; A of
  8,910 ids answered in 17 s (the prompt read at 534 t/s), B in 4 s, A2 of 8,610 with "restore restart 4096 of
  8610" in 9 s; stopped on one SIGTERM; no fault line.
- **Not run on 2.2.0:** the other 218 of the 224 model-free names, Qwen3.8's other 18, and the speeds. So the
  page's figures and the speeds of `benchmarks.md` and `engines.md` stay 2.1.0's, as the comment on #38 says.
- **Pushed** (17:39, on your word): the tip is on the fork as `b390-port-2.2`, a new branch, since the same name
  would rewrite what is published; there `b390-port-2.1` stays at `df2cfec5`, `b390-port-2.0` at `65eeef9a` and
  `b390-port` at `d5dc858e`.
- **The comment on #38, edited in place** (17:39, on your word "update the issue comment"; the issue still had the
  one comment and no answer): the text of 15:55 made the 2.2.0 state's, with a note at its head saying it was
  edited: the four commits on `5772282f` and the fork's `b390-port-2.2`; both host counts; the subset on 2.2.0,
  with `scratch_size_test` as at 2.1.0; and 2.1.0's whole GPU half kept below it for comparison, its speeds named as
  the page's. The text in `/tmp/opencode/issue38-comment.md`,
  https://github.com/urakozz/intel-arc-inference-server/issues/38#issuecomment-8279262828 (3,427 characters).

## Two of upstream's GPU tests fail on a B390 at 1.15.0 (2026-12-27)

Neither file is touched by the branch.

- `dflash_buffers_test` passed on `5941441` and fails at line 64 (`CHECK_EQ failed: b.bytes() != ...`): the release
  made a session's taps 16 rows (`kTapRows`, `runtime/dflash/dflash_sizes.h`) where it was a block's 8 and changed
  `rows_sizes` to divide by `kTapRows`; the test's expected bytes still divide `s.taps` by `kM`. Confirmed on
  upstream's own tip, `87409661`, built alone in the recut worktree: it fails there too (0.48 s).
- `wait_rounds_test`, new in 1.15.0: on one card it launches every built kernel that waits for the other card and
  times the wait. On this GPU 24 of its launches are over the test's bound (`tp_cross` 16, `q4_moe`'s TP variants 4,
  `q4_rot_h`'s 3, Muse's 1): 2.46-5.50 s at the engines' counts, two of them past the driver's 5 s. Kernels for two
  cards, unused on one B390. No GPU fault line came of it.
- `dflash_sampled_slots_test`, one test on `5941441`, is nine registered parts since 1.15.0
  (`dflash_sampled_slots_{rows,behind1,behind2,behind3,planned1,planned2,planned3,scheduler_tp,scheduler_one}_test`).

Both failures go into the pull request's "what ran"; the first is worth a word to the maintainer on its own.

## B-Line's DBlaze-V4 drafter in the port, and the loader's null (2026-12-27)

`nxtlvltech/Qwen4-35B-A3B-B-Line-DBlaze-V4`: the architecture and the tap layers (19/23/27/31/35) of the drafter the
port ships with, BF16, 395M parameters. Measured on battery against the port's own export (`benchmarks.md`,
"DBlaze-V4 in the port"): 39.4 / 118.7 / 61.9 tok/s against 35.7 / 123.0 / 60.7 on prose / code / cjk, its equal.
On prose the own export ran 44 of 106 steps without a draft and DBlaze-V4 none of 80. Drafting is lossless with it,
and the port's correctness suite passes with it in full (the needle at 32K, 128K and 250K).

- **The loader refuses it as shipped.** Its `config.json` carries `"quantization_config": null`, and
  `DFlashCheckpoint::open_and_check` (`src/loader/dflash_repack.cc`) has
  `if (cfg.find("quantization_config")) qc = QuantConfig::parse(cfg);`: the find returns the null, which counts as
  present, so the loader takes the drafter for a packed int4 export and reads `bits` out of a null ("json: expected
  object, value is null"). The target loader guards the same key with `is_object()`
  (`check_qwen4exp_checkpoint_config`, `src/loader/qwen4exp_repack.cc`); the drafter's check should too. One line,
  `if (const common::json::Value* q = cfg.find("quantization_config"); q && q->is_object())`, and a check in
  `tests/loader/dflash_loader_test.cc` (a config with the null key opens unpacked). Not made: the branch waits for
  the maintainer's answer on #38, and whether this joins that pull request or goes as its own is yours to say.
- For the measurements a copy loads: `~/local/models/Qwen4-35B-A3B-B-Line-DBlaze-V4-for-b70-serve`
  (`model.safetensors` a hard link of the original, `config.json` without that line, `WHY-THIS-COPY.txt` beside).
  `run-b70-qwen4` takes `DRAFTER=<folder>` for it.
- Memory: the drafter 0.868-0.870 GB against the export's 0.742-0.744; the plan 31.888 GB of 38.655 GB;
  `GPUActive` 37.0-37.1 GiB.

## Muse Glimmer 1.5 measured on the port (2026-12-28)

- The first benchmark of the port on this model here, on mains, for `benchmarks.md`, "The port against B-Line on
  Muse-Glimmer-1.5-30B" (the launcher `~/local/bin/run-b70-muse`, made the same night).
- `b70-decode --ids` on Meta's release: plain 7.4-7.5 tokens/s (132.7-134.5 ms a token; upstream's B70 figure is 36.1
  at 4k), with its own DFlash 2 drafter 11.4 / 27.8 / 7.3 on prose / code / cjk; the server 7.6-7.7 plain and
  11.8 / 31.2 / 8.2 drafted. The prompt pass 466 / 506 / 484 tokens/s in bf16 and 1,349 / 1,245 / 1,110 in int8
  (`--bench` at 2,000 / 8,000 / 32,000); upstream's B70: 1,998 / 1,885 and 3,805 / 3,057. `b70-decode` read Muse's
  own `muse_long.ids` (3,240 ids) at 497 t/s and 29,946 ids at 481.
- **Lossless:** `b70-decode` plain and drafted and the server plain and drafted give the same 128 ids on each of the
  three prompts, twice. B-Line's DBlaze-P8 run on the same model departs from B-Line's own plain run.
- **The speculative settings make no difference on this GPU:** nine swept (the tree on and off, the confidence cut
  on and off, `--spec-max` 7 and 11, `--spec-fixed-k`, and two of them together): the same count of draft rounds in
  nearly all, as the drafter's acceptance is spent by about the eighth draft (prose 64-69 rounds for 128 ids, code
  25-29, cjk 92-98); only `--spec-max 7` with the tree off is clearly slower. A verify of 8 rows takes 130-153 ms
  and one of 16 rows 136-149 ms: on this die the weights, not the rows, are the cost.
- **Two things a user of the port meets on this model:**
  - Its server built a kernel at its first long prompt (37.09 s for 3,240 ids through a fresh server; 8.59 s for the
    same prompt through the next one, and `b70-decode` had read it in 6.5 s just before): a first-use cost that did
    not recur in a later start.
  - Its prompt pass's buffers grow with the prompt: 21.0 GiB held at ready on short prompts, 36.9 GiB (the cap)
    after two long ones.
- `b70-decode` on Muse prints its result as `tg: 127 ids in ... ms (... t/s, ... ms/tok)` where the other models
  print `generate:`, and its `--bench` a table on stdout where the others print `pp:` lines on stderr:
  `compare_ids.py` reads both.
- The Muse prompts under `~/local/inference/scripts/b390-bline/prompts/muse/` (`models.md`).

## Inkling 2 Mini measured on the port (2026-12-28)

- The first benchmark of the port on this model here, on battery, for `benchmarks.md`, "The port against B-Line on
  Inkling-2-Mini" (the launcher `~/local/bin/run-b70-inkling`, made the same day).
- `b70-decode --ids` on the release: plain 20.5-20.9 tokens/s (48-50 ms a token), with the model's own head (DSpark)
  35.0 / 36.1 / 22.9 and with DFlash 2 (upstream's W4A16 export of incoai's) 43.1 / 40.5 / 23.9 on prose / code / cjk;
  the server plain 23.1-24.9 and DFlash 2 45.8 / 47.8 / 23.6. The prompt pass 1,400 / 1,462 / 1,354 tokens/s in bf16
  and 1,530 / 1,588 / 1,418 in int8 (`--bench` at 2,000 / 8,000 / 32,000); upstream's B70: 5,752 / 5,000 and
  6,068 / 5,146, and 191 on its decode mix with DFlash 2.
- **Lossless:** the server plain and with DFlash 2, `b70-decode` plain, with DSpark and with DFlash 2: one sequence of
  128 ids a prompt, all five alike. B-Line's drafted runs on the same model are not.
- **Two things a user of the port meets on this model:**
  - `b70-decode` turns the model's own head on by default: a plain run by ids needs `--spec off` (the first pass of
    the comparison's by-ids leg had it on in every "plain" run; `compare_port.sh` says it since). `b70-serve` takes
    DFlash 2 by default when it is downloaded, else the head.
  - `b70-serve <Inkling> --spec mtp --parallel 1` does not start at 1.15.0: "SlotsEngine: --spec dflash without the
    engine's drafter". In `serve_inkling` (`src/cli/b70_serve.cc`) the slots engine is built with the drafter flag on
    for `mtp` as well (`draft = f.spec != "off" && ...`), while `Traits::dflash(engine)` is false without a DFlash 2
    drafter, and `cli::SlotsEngineT` throws on that pair (`src/cli/slots_engine.h:477`). Upstream's own code, in no
    file the branch touches, and not of the GPU; `b70-decode --spec mtp` runs the head. A second regression to tell
    the maintainer, with `dflash_buffers_test`.
- The server's speculative line is `dspark:` for every drafter on this model, with its plain steps counted as
  "iterations at K 0..7: a/b/c/..."; `compare_ids.py` reads it. Its first start of the day built kernels (53 s against
  15-19 s after).
- An uncapped start of the launcher at the trained context ran the machine out of memory (`memory.md`, 12:07): the
  engine pins its prefix cache first ("31 GiB pinned system RAM (auto: 62 GiB RAM, 53 GiB available)") and counts on
  the pool and the rest after. `MAX_VRAM_GB` bounds it; the launcher now starts with 40, and every launcher raises its
  `oom_score_adj` so that the kernel takes the engine first.
- The Inkling prompts under `~/local/inference/scripts/b390-bline/prompts/inkling/` (`models.md`).

## The wide projection read past the tap staging (2026-12-29)

- **What happened.** 01:30, a request through OpenCode (`memory.md`, the 01:30 entry): a restore of 4,096 rows from the
  host prefix cache and a 4,458-id tail; 8.3 s in the kernel logged 64 page faults, `VM_NOT_IN_FAULT_MODE`, all in one
  walk of 51,200 B (50 KiB) from `0x0000d5613e000000` on, reset the compute engine, and `b70-serve` ended in
  `DEVICE_LOST`. 11:06, on purpose and cold: a 12,960-id prompt, 128 faulting pages from the same address
  (`scripts/b390-port/restore_tail_repro.sh`, then three sizes away from the shape it meant).
- **The cause.** 50 KiB is one row of the DFlash tap staging (`5 taps x 5120 x bf16`, `pf_own_.df_taps`), and
  `0xd5613e000000` was its end: the device heap is a bump allocator, and in every start the staging, 200 MiB, sat at
  `0xd56131800000` (`l0memlog.so`, then under `/tmp/opencode/`, its source kept as `scripts/b390-port/l0memlog.c`
  since 2027-01-02: a preload that logs the Level Zero memory calls).
  `prefill_runs` stages a pass's rows at the pass's own row, and the wide projection reads them through `gemm_l0`,
  whose `M` is `pad256(n)`: a whole 4,096-row chunk whose projected rows end at the chunk's last row and are not
  a multiple of 256 reads up to 255 rows past the staging. On 11:06: the last whole chunk `[8192, 12288)`, the
  pass ending at 12,928 as `reach`: rows `[2688, 4096)` = 1,408, padded to 1,536, 128 rows past, the 128 pages.
  At 01:30: rows `[2368, 4096)` = 1,728 (or `[2112, ...)`: the system prompt's end as `reach`), padded to 1,792
  (2,048): 64 rows past.
  The writes stop at row 4096, which is why no write fault was ever seen. The window is narrow: the pass must end within
  the drafter's 2,048 ids past the whole chunk and off the 256 boundaries, which is why days of 32k-id prompts never
  met it. `tp_plan.cc`'s and `qwen4exp_sizes.h`'s stagings carry 255 rows for exactly this read; the one card's did not.
- **The fix.** `TapVerifyDims::prefill_taps_bytes` (`src/runtime/buffer_sizes.cc`): `chunk_cap + 255` rows, with the
  reason; its comment in `buffer_sizes.h`. Tests: `dflash_engine_host_test` and `memory_plan_test` pin the new figure,
  `tp_desc_test` spells out the TP window's rows instead of borrowing the one card's. Built 11:12;
  `dflash_engine_host_test`, `dflash_plan_test`, `memory_plan_test`, `tp_desc_test`, `tap_staging_test` and
  `prompt_calls_test` pass.
- **Verified.** The 12,960-id prompt that reset the card at 11:06 answers on the new binary (30.3 s, no kernel fault
  line); the restore shape - 4,096 rows from the host, a whole chunk after them, the pass ending 704 ids past it at
  8,896 (192 past a 256 boundary): rows `[2752, 4096)` = 1,344, padded to 1,408 - answers in 13 s, no fault line. The
  staging is 222,771,200 B = 4,351 rows in the shim's log, at the same address.
- **Upstream.** Same bug on one card at `main` (`87409661`, unchanged since the port's base): pull request
  `urakozz/intel-arc-inference-server#46` on your word ("report it and provide a fixing PR ... in a separate branch"),
  the branch `tap-staging-padding` off `origin/main` in the worktree `~/local/src/intel-arc-inference-server-pr`,
  one commit `db951f14` (the same ten lines), pushed to the fork; its build is CI's (kernels off, no `HF_HOME`) and
  `ctest -L host` there is 347 of 347, the three skips CI keeps. The engine was stopped for the build (11:46-11:57) and
  started again. On `b390-port` the change is still uncommitted: cherry-pick `db951f14` there once the PR is merged.
- **A second finding, not touched:** with about 225 MB a snapshot, the 4 GiB prefix cache holds 19-21 entries and, once
  full, drops the 4096 snapshot during the same prompt's pass ("prefix cache: full - dropped an earlier snapshot
  ending at 4096 ids"), so the next prompt goes in cold.
