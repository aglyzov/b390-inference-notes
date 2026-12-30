#!/usr/bin/env bash
# /opt/ml-models as a btrfs subvolume of its own, so that snapshots of the root subvolume (snapper's config root) leave
# the models out. The store lies in the root subvolume (since 2026-12-30 12:15); /opt itself stays where it is. Root
# (through sudo; it asks for the password once and remembers it): create /opt/ml-models.new as a subvolume, give it
# the store's owner before the copy and owner, group and mode again after it, swap the two directories, remove the
# old one. Everything else is done here, as the user who runs it:
#   - the checks: no engine running, no xenithium-server unit active, the store not a subvolume already, neither
#     working name left by an earlier run;
#   - the tree copied by reflink into the new subvolume (the same data, no second copy; one copy of the whole tree,
#     so the hard links of the dedupe stay one inode);
#   - every file verified by sha256, with its mode, group and link structure, against a fresh inventory of the old
#     store (store_facts.py): a mismatch stops before the swap, and the new subvolume is then yours to delete;
#   - after the swap: the links that name the store resolve (~/local/models, its HF cache layout, /var/lib/xenithium).
# No GPU. The names /opt/ml-models and every path under it are the same after it, so nothing that names them changes.
#   Usage: make_subvolume.sh [--dry-run]     --dry-run: the checks and the inventory only.
set -euo pipefail
export LC_ALL=C
S=/opt/ml-models; N=/opt/ml-models.new; O=/opt/ml-models.old
here=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
dry=${1:-}

[ -d "$S" ] || { echo "no store at $S" >&2; exit 1; }
[ "$(stat -c %i "$S")" = 256 ] && { echo "$S is a subvolume already (inode 256): nothing to do"; exit 0; }
for d in "$N" "$O"; do
  [ -e "$d" ] && { echo "$d exists: an earlier run stopped in between; look at it by hand before going on" >&2; exit 1; }
done
running=$("$HOME/local/bin/engine-running") || true
[ -z "$running" ] || { echo "an engine runs ($running): make the subvolume while none does" >&2; exit 3; }
if systemctl list-units --state=active --no-legend 'xenithium-server@*.service' 2>/dev/null | grep -q .; then
  echo "a xenithium-server unit is active: stop it first (it reads the store)" >&2; exit 3
fi
owner=$(stat -c %U:%G "$S"); mode=$(stat -c %a "$S")
echo "=== $(date '+%F %T'): $S ($owner, $mode) becomes a subvolume$( [ "$dry" = --dry-run ] && echo ' (dry run: nothing made)')"
work=$(mktemp -d /tmp/opencode/make-subvolume.XXXXXX)
python3 "$here/store_facts.py" "$S" 2> "$work/before.count" > "$work/before.tsv"
echo "the store now: $(cat "$work/before.count"); its root $(stat -c '%a %U:%G' "$S")"
root_before=$(stat -c '%a %u %g' "$S")
if [ "$dry" = --dry-run ]; then
  echo "dry run: the checks pass; without --dry-run the next steps need sudo (one password)"
  rm -rf "$work"; exit 0
fi

sudo btrfs subvolume create "$N"
sudo chown "$owner" "$N"
s=$(date +%s)
cp -a --reflink=always "$S/." "$N/"
echo "copied by reflink into $N in $(( $(date +%s) - s )) s: $(du -sh "$N" | cut -f1) by path, the data shared"
# cp -a re-applies the source root's mode as this user, and the kernel silently drops the setgid bit for a caller
# outside the file's group (a session started before the group existed is one): root sets owner, group and mode again
sudo chown "$owner" "$N" && sudo chmod "$mode" "$N"
python3 "$here/store_facts.py" "$N" 2> "$work/after.count" > "$work/after.tsv"
if ! cmp -s "$work/before.tsv" "$work/after.tsv" || [ "$(stat -c '%a %u %g' "$N")" != "$root_before" ]; then
  echo "the copy does not match the old store, in its files or in its root's mode (facts in $work)." >&2
  echo "Nothing swapped; $N is a subvolume of its own now: sudo btrfs subvolume delete $N removes it" >&2
  exit 1
fi
echo "verified against $(cat "$work/before.count"): every file by sha256, modes, groups and the hard links"

sudo mv "$S" "$O" && sudo mv "$N" "$S"
broken=0
for l in "$HOME"/local/models/* "$HOME"/local/models/b-line/* "$HOME"/local/models/hf-cache/hub/models--*/snapshots/* /var/lib/xenithium/*; do
  [ -e "$l" ] || [ -L "$l" ] || continue
  if [ -L "$l" ] && [ ! -e "$l" ]; then echo "dangling: $l -> $(readlink "$l")"; broken=1; fi
done
[ "$broken" = 0 ] || { echo "a link does not resolve; the old store is at $O (sudo mv $O $S undoes the swap)" >&2; exit 1; }
echo "the links resolve: $(ls "$HOME"/local/models | wc -l) under ~/local/models, $(find "$HOME/local/models/hf-cache/hub" -maxdepth 3 -path '*/snapshots/*' -type l | wc -l) in the HF cache layout, $(ls /var/lib/xenithium | wc -l) under /var/lib/xenithium"
sudo rm -rf "$O"
echo "=== $(date '+%F %T'): $S is a subvolume (inode $(stat -c %i "$S")), $(stat -c '%a %U:%G' "$S"); $O removed."
echo "Snapshots of / leave the store out from the next one on; earlier ones hold the old copy until snapper's"
echo "cleanup drops them."
rm -rf "$work"
