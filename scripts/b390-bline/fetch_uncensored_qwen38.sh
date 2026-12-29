#!/usr/bin/env bash
# The default model of run-bline-qwen38 since 2026-12-29, from the Hub at the revisions models.md records, so that a
# new machine, or this one after a cleanup, gets the same files: the uncensored Qwen3.8-27B pack (its vision tower and
# MTP head are inside it) and Tencent's DSpine b16 drafter, the best one for this model on the evidence: upstream's
# recommended settings name it ("the fastest setup we know"), and here against z-lab's DFlash 2 it is ahead on code and
# cjk and 4 % behind on prose (benchmarks.md, "Decode"). The launcher starts with it (without that folder it falls back
# to the pack's own MTP head). Both through fetch_pack.sh, which resumes, stops at 20 % battery off mains and checks
# every file against the Hub's own hashes; a file already complete is left alone. Nothing here needs the GPU. Each
# run's output is appended to download.log beside the pack.
#   fetch_uncensored_qwen38.sh [ROOT]   ROOT: where the two folders go (default ~/local/models/b-line, the launcher's)
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
root=${1:-$HOME/local/models/b-line}
fetch() {  # REPO_ID@REVISION FOLDER: the pack under ROOT
  mkdir -p "$root/$2"
  "$here/fetch_pack.sh" "$1" "$root/$2" 2>&1 | tee -a "$root/$2/download.log"
}
pack=noon-at-cgn/Qwen3.8-27B-Uncensored-W4A16-AutoRound@5ad552477e2a544c69cde7894957debc58dd383f
drafter=tencent/Qwen3.8-27B-DSpine-b16@1167cb08d2b08e2f8710494d83235be2e6640712
fetch "$pack" Qwen3.8-27B-Uncensored-W4A16-AutoRound
fetch "$drafter" Qwen3.8-27B-DSpine-b16
echo "fetch_uncensored_qwen38.sh: done at $(date '+%F %T'); run-bline-qwen38's defaults are in place under $root"
