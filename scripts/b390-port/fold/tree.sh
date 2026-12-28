#!/usr/bin/env bash
# tree.sh <commit number> <old commit> <patch>...: the worktree on the old commit, the review patches applied by 3-way
# The inputs are beside it: the review patches p*.patch, the messages msg/, the old hashes hashes.txt.
# merge, the rename applied by content, the hand-written lines (handfix.py); all of it staged.
set -u
W=$PWD; F=$(dirname "$(readlink -f "$0")"); S=$HOME/local/inference/scripts/b390-port
k=$1; old=$2; shift 2
git reset -q --hard && git clean -fdq && git checkout -q --detach "$old" || { echo "checkout failed"; exit 1; }
for p in "$@"; do
  out=$(git apply --3way "$F/$p.patch" 2>&1); rc=$?
  echo "$p: $([ $rc = 0 ] && echo applied || echo "exit $rc"), $(grep -c 'CONFLICT' <<<"$out") CONFLICT lines, markers in $(grep -rl -E '^(<<<<<<<|>>>>>>>)' src tests docs README.md 2>/dev/null | wc -l) files"
done
python3 $S/fold_rename.py "$W" 69f90512 | grep -E '^(blocks|  src/cli/memory_limit.h)'
python3 $S/handfix.py "$k" || { echo "handfix failed: nothing is staged for commit $k"; exit 1; }
git add -A
echo "commit $k: $(git diff --cached --shortstat HEAD)"
echo "stale names of the cap: $(git grep --cached -I -i -E 'memory-gb|memory_gb|MEMORY_GB|memory_limit|memory limit|MemoryGb|hold on a card|all told|may hold on|on a card in all' -- . ':!charts' ':!docs/kubernetes.md' ':!third_party' ':!tools/probe' ':!src/kernels' ':!docs/environment-variables.md' | wc -l)"
