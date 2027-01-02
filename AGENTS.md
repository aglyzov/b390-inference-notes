# Working in this repository

Notes and scripts from running local LLM inference on an Intel Arc B390 iGPU that shares the machine's 62 GiB of
memory: the port of intel-arc-inference-server and B-Line. The notes record what was measured on this machine and
stay true by being checked against it again. [README.md](README.md) indexes them; before any run on the GPU, read
`memory.md`, "Pre-run checklist". The engines' own sources are elsewhere (`~/local/src/`).

## The notes

- Consult them before acting, on every task. [README.md](README.md), "Documentation index", says which file holds
  which subject, and much of what is asked for is measured, decided or refused there already.
- An answer about this machine, its engines or its models rests on the notes or on a fresh reading, never on general
  knowledge, and names the file and section (`engines.md`, "Memory rule on a B390").
- A figure goes in only once it has been read from the machine, a log or a report; say when and where.
- What was removed stays, marked as history with its date, as the xpu-serve, inferzero and XeMaya sections are.
- Wrap at 120 characters. When a fact changes, `git grep` finds every file that states it; change them all.
- No secrets and no personal address beyond the author's public one: the repository is public.

## Engines and memory

- One engine at a time. The GPU shares the machine's memory, and a second engine can run it out of memory; every
  launcher refuses while another runs (`bin/engine-running`).
- Start an engine, a benchmark or a GPU test only on the user's word: each takes most of the memory for minutes.
- Stop an engine by its own rule (`engines.md`): one SIGTERM when idle, `~/local/bin/stop-engine`. Ending one with GPU
  work in flight faulted this GPU.

## Scripts

- The launchers and tools are in `bin/`, and `~/local/bin` holds a link to each. Edit them here.
- After a change to a launcher: `bash -n`, then a refusal test with `bin/refusal-test` (a copy of `sleep` named
  like an engine, never a real engine; it runs no launcher unless `engine-running` lists the fake), never a loop typed
  by hand: one started three engines at once on 2027-01-02 (`memory.md`). The chains under `scripts/` start and stop
  engines by themselves.
- New run output lands under `scripts/*/logs`, `compare`, `bench-runs` and `ctest`; `.gitignore` keeps the raw
  dumps out and the reports in. Do not force-add.

## Git

- `git push` publishes at once, here and in the port's clone (`~/local/src/intel-arc-inference-server`, whose
  `b390-port` is on a public fork): only on the user's word, and no history rewrite there either.
- Two files of this directory are kept out on purpose; `README.md` names them. Never add them.
- The smallest change that solves the whole task, made once where its cause is; new logic gets a small test.
