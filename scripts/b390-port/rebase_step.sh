#!/usr/bin/env bash
# One step of the b390-port rebase: stage the files resolved by hand, continue, and say where it stopped.
#   rebase_step.sh [<resolved file>...]
# Bounded output only; the full log of the step is /tmp/opencode/rebase_step.log.
# The committer is the clone's own identity (git config --local), as the author is.
set -uo pipefail
cd "$HOME/local/src/intel-arc-inference-server" || exit 2
export GIT_EDITOR=true

if [ $# -gt 0 ]; then
  for f in "$@"; do
    if grep -q -E '^(<<<<<<< |>>>>>>> )' "$f" 2>/dev/null; then
      echo "refused: $f still holds conflict markers"; exit 1
    fi
  done
  git add -- "$@" || exit 2
fi
left=$(git status --porcelain | grep -c -E '^(UU|AA|DU|UD|AU|UA|DD) ')
if [ "$left" -gt 0 ]; then
  echo "still unmerged: $left path(s)"; git status --porcelain | grep -E '^(UU|AA|DU|UD|AU|UA|DD) ' | cut -c1-110; exit 1
fi

git -c rerere.enabled=false rebase --continue > /tmp/opencode/rebase_step.log 2>&1
echo "rebase --continue exit: $?"
grep -v -E '^hint:|^$' /tmp/opencode/rebase_step.log | head -14 | cut -c1-150

if git rev-parse -q --verify REBASE_HEAD >/dev/null 2>&1; then
  echo "STOPPED on: $(git log -1 --format='%h %s' REBASE_HEAD | cut -c1-115)"
  echo "replayed so far: $(git rev-list --count origin/main..HEAD) of $(cat "$(git rev-parse --git-path rebase-merge)/end" 2>/dev/null)"
  echo "unmerged paths:"
  git status --porcelain | grep -E '^(UU|AA|DU|UD|AU|UA|DD) ' | cut -c1-110
else
  echo "REBASE FINISHED: $(git rev-list --count origin/main..HEAD) commits on origin/main; HEAD $(git rev-parse --short HEAD); branch $(git rev-parse --abbrev-ref HEAD)"
fi
