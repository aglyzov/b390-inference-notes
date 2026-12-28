#!/usr/bin/env python3
"""Apply a commit's line changes to another tree, by content and not by line number.

The fold of the B390 branch (2026-12-25): the last of the fourteen commits renames the VRAM cap in every file it is
named in. Folded, each of the seven commits has to carry the new names, so the rename is applied to each commit's tree
on its own. A hunk that is not in a tree, because a later commit wrote its lines, is reported and left alone.

usage: fold_rename.py <worktree> <commit> [--selftest]

In the worktree (checked out at the tree to change) the diff <commit>^..<commit> is read, split into blocks of removed
and added lines with their context, and every block is looked for by content: the removed lines where they are, a pure
insertion between its context lines. With --selftest the worktree stands on <commit>^: the result must be the tree of
<commit>, and the script says whether it is (nothing is committed).
"""
import subprocess
import sys

CONTEXT = 3


def git(args, cwd):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True).stdout.decode("utf-8",
                                                                                                   "surrogateescape")


def parse_blocks(diff):
    """{path: [block]} from a unified diff. block: before, removed, added, after (lists of lines without the marker)."""
    files = {}
    path = None
    minus = None
    hunk = None
    for line in diff.split("\n"):
        if line.startswith("diff --git "):
            path, hunk = None, None
        elif line.startswith("--- "):
            minus = line[4:]
            minus = minus[2:] if minus[:2] == "a/" else minus
        elif line.startswith("+++ "):
            target = line[4:]
            # a deleted file keeps its name: its lines are the blocks, to look for in the file that took them
            path = minus if target == "/dev/null" else (target[2:] if target[:2] in ("a/", "b/") else target)
            files.setdefault(path, [])
            if path is None:
                path = minus
        elif line.startswith("@@ "):
            hunk = []
            if path is not None:
                files[path].append(hunk)
        elif hunk is not None and line and line[0] in " -+\\":
            if line[0] == "\\":
                continue   # "\\ No newline at end of file"
            hunk.append((line[0], line[1:]))
    blocks = {}
    for path, hunks in files.items():
        out = []
        for hunk in hunks:
            i = 0
            while i < len(hunk):
                if hunk[i][0] == " ":
                    i += 1
                    continue
                before = [text for kind, text in hunk[max(0, i - CONTEXT):i]]
                removed, added = [], []
                while i < len(hunk) and hunk[i][0] in "-+":
                    (removed if hunk[i][0] == "-" else added).append(hunk[i][1])
                    i += 1
                after = [text for kind, text in hunk[i:i + CONTEXT]]
                out.append((before, removed, added, after))
        blocks[path] = out
    return blocks


def find(hay, needle, start=0):
    positions = []
    for p in range(start, len(hay) - len(needle) + 1):
        if hay[p:p + len(needle)] == needle:
            positions.append(p)
    return positions


def score(lines, p, length, before, after):
    left = sum(1 for k, text in enumerate(before) if p - 1 - k >= 0 and lines[p - 1 - k] == text)
    right = sum(1 for k, text in enumerate(after) if p + length + k < len(lines) and lines[p + length + k] == text)
    return left + right


def apply_block(lines, block):
    """The lines with the block applied, or (lines, reason) when it is not in them."""
    before, removed, added, after = block
    if removed:
        found = find(lines, removed)
        if not found:
            return lines, "not in this tree"
        if len(found) == 1:
            p = found[0]
        else:
            best = max(score(lines, p, len(removed), before, after) for p in found)
            tops = [p for p in found if score(lines, p, len(removed), before, after) == best]
            if len(tops) != 1:
                return lines, "ambiguous: {} places have these lines"
            p = tops[0]
        return lines[:p] + added + lines[p + len(removed):], "applied"
    left, right = list(before), list(after)
    while left or right:
        positions = [p for p in range(len(lines) - len(right) + 1)
                     if lines[p - len(left):p] == left and lines[p:p + len(right)] == right]
        if len(positions) == 1:
            p = positions[0]
            return lines[:p] + added + lines[p:], "applied"
        if len(positions) > 1:
            return lines, "ambiguous: {} places have this insertion's context"
        if right:
            right.pop()
        else:
            left.pop(0)
    return lines, "not in this tree"


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    worktree, commit = sys.argv[1], sys.argv[2]
    selftest = len(sys.argv) == 4 and sys.argv[3] == "--selftest"
    diff = git(["show", "--format=", "-U%d" % CONTEXT, commit], worktree)
    blocks = parse_blocks(diff)
    # A file the commit deleted and another it added with the same lines under a new name: by content, the two are one.
    status = git(["show", "--format=", "--name-status", commit], worktree).split("\n")
    deleted = [row.split("\t")[1] for row in status if row.startswith("D\t")]
    added = [row.split("\t")[1] for row in status if row.startswith("A\t")]
    # Their diffs are read as from one file to the other, so they take the place of the whole-file blocks above.
    renames, pair_diffs = {}, {}
    for new in added:
        best = (0.0, None, [])
        for old in deleted:
            pair_blocks = parse_blocks(git(["diff", "-U%d" % CONTEXT, commit + "^:" + old, commit + ":" + new], worktree))[new]
            old_lines = git(["show", commit + "^:" + old], worktree).count("\n")
            if not old_lines:
                continue
            alike = 1.0 - sum(len(b[1]) for b in pair_blocks) / float(old_lines)   # the old file's lines it keeps
            if alike > best[0]:
                best = (alike, old, pair_blocks)
        if best[0] >= 0.5:
            renames[best[1]] = new
            del blocks[best[1]]
            blocks[new] = best[2]
    print("  {} -> {}".format(", ".join(renames), ", ".join(renames.values())) if renames else "  no file renamed")
    report = {"applied": 0, "not in this tree": 0, "ambiguous": 0}
    import os
    import pathlib
    for path, path_blocks in blocks.items():
        # A renamed file's lines are in the worktree under its old name.
        source = next((old for old, new in renames.items() if new == path), path)
        full = os.path.join(worktree, source)
        if not os.path.isfile(full):
            continue
        text = pathlib.Path(full).read_bytes().decode("utf-8", "surrogateescape")
        end = "\n" if text.endswith("\n") else ""
        lines = text.split("\n")
        if end:
            lines = lines[:-1]
        notes = []
        for block in path_blocks:
            lines, why = apply_block(lines, block)
            kind = why.split(":")[0]
            report[kind] += 1
            notes.append("    {:<18} {}".format(kind, (block[1] or block[2] or ["?"])[0][:110]))
        pathlib.Path(full).write_bytes(("\n".join(lines) + end).encode("utf-8", "surrogateescape"))
        if source in renames:
            git(["mv", source, renames[source]], worktree)
        print("  {} ({} blocks{})".format(path, len(path_blocks),
                                          ", moved from " + source if source in renames else ""))
        print("\n".join(notes if not selftest else [n for n in notes if "applied" not in n]))
    print("blocks: {applied} applied, {not in this tree} not in this tree, {ambiguous} ambiguous".format(**report))
    if selftest:
        git(["add", "-A"], worktree)
        tree = git(["write-tree"], worktree).strip()
        want = git(["rev-parse", commit + "^{tree}"], worktree).strip()
        print("selftest: the result {} the tree of {}".format("IS" if tree == want else "IS NOT", commit[:8]))
        if os.environ.get("KEEP"):
            return 0 if tree == want else 1   # the worktree is left as it is, to be looked at
        git(["reset", "--hard", "-q"], worktree)
        return 0 if tree == want else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
