#!/usr/bin/env python3
"""The lines of the folded B390 branch that no patch carries (2026-12-25). Run in the worktree, on the tree as tree.sh
and fold_rename.py left it.

usage: handfix.py <commit number 3..6>

Each folded commit's tree is the old commit's tree, the review patches that belong to it, and the rename applied by
content. Four things are left over, which were written between commits that are now one:
  3  the rename's block for a line of the host-test list names vram_limit_test, a test of commit 4: left as it was;
     and tests/l0/plannable_memory_test.cc calls l0::meminfo_kib, whose include came with the old commit 5
  4  the cap does not cover the prefix cache on a B390 until commit 5: the help and docs/17's row say what the
     decoder's do; context.h's two declarations take the new names (their block carried a comment of commit 5)
  3-7 golden_server_test's SKIP line says what keeps the decoders from running (SKIP, below)
Every replacement must find exactly one place: otherwise the script stops and changes nothing.
"""
import pathlib
import sys

INCLUDE_OLD = '#include "l0/gpu_info.h"\n'
INCLUDE_NEW = '#include "l0/gpu_info.h"\n#include "l0/memory.h"\n'
HELP_FINAL = '''  [[=Help("N", "the most video memory (VRAM) the engine may hold, GiB: weights, KV cache and prompt-pass\\n"
                "buffers; on a B390, whose video memory is the host's RAM, the prefix cache too. 0, the\\n"
                "default: no limit - the card's memory or, on a B390, what the host has available.\\n"
                "B70_MAX_VRAM_GB gives the default.")]]'''
HELP_WITHOUT_CACHE = '''  [[=Help("N", "the most video memory (VRAM) the engine may hold, GiB: weights, KV cache and prompt-pass\\n"
                "buffers. 0, the default: no limit - the card's memory or, on a B390, what the host has\\n"
                "available. B70_MAX_VRAM_GB gives the default.")]]'''
ROW_OLD = "| `--memory-gb N` | no limit | "
ROW_NEW = ("| `--max-vram-gb N` | no limit | the most video memory (VRAM) the engine may hold, GiB: weights, KV cache and"
           " prompt-pass buffers.")
ROW_KEEP = " `0`:"   # from here to the row's end the old row stands, under the variable's new name

SKIP_OLD = r"""      std::printf("SKIP: an Arc B390's memory is the host's; the server and b70-decode cannot be resident together\n");
"""
SKIP_NEW = r"""      std::printf("SKIP: an Arc B390's memory is the host's: the server takes all the host has available, and what a\n"
                  "       decoder frees stays in the driver's pool, which MemAvailable leaves out\n");
"""
# Every commit from the third on has the test: the reason it prints says what keeps the decoders from running, which
# the run by hand of 2026-12-25 showed ("The long test groups"): under caps the server and one decoder are resident
# together; the pool does it.
SKIP = [("tests/server/golden_server_test.cc", SKIP_OLD, SKIP_NEW)]

FIXES = {
    3: [("tests/CMakeLists.txt", "  vram_bars_test vram_limit_test vision_protocol_test",
         "  vram_bars_test vision_protocol_test"),
        ("tests/l0/plannable_memory_test.cc", INCLUDE_OLD, INCLUDE_NEW)] + SKIP,
    4: [("src/cli/b70_serve.cc", HELP_FINAL, HELP_WITHOUT_CACHE),
        ("docs/17-running-models.md", ROW_OLD, ROW_NEW, ROW_KEEP),
        ("src/l0/context.h", "  static void set_memory_limit(size_t bytes);\n  static size_t memory_limit();",
         "  static void set_vram_limit(size_t bytes);\n  static size_t vram_limit();"),
        ("tests/l0/plannable_memory_test.cc", INCLUDE_OLD, INCLUDE_NEW)] + SKIP,
    5: SKIP,
    6: SKIP,
    7: SKIP,
}


def main():
    if len(sys.argv) != 2 or int(sys.argv[1]) not in FIXES:
        sys.exit(__doc__)
    number = int(sys.argv[1])

    def refuse(what, path):
        sys.exit("handfix: {} in {} (commit {}): nothing changed".format(what, path, number))

    texts = {}
    for fix in FIXES[number]:
        path, old, new = fix[:3]
        text = texts.get(path) or pathlib.Path(path).read_text()
        if text.count(old) != 1:
            refuse("{} places have '{}'".format(text.count(old), old[:60]), path)
        if len(fix) == 4:   # a table row: a new head, then the old row from `keep` on, under the variable's new name
            a = text.index(old)
            line = text[text.rfind("\n", 0, a) + 1:text.find("\n", a)]
            tail = line.split(fix[3], 1)[1]
            if tail.count("`B70_MEMORY_GB`") != 1:
                refuse("the row's tail has no single B70_MEMORY_GB", path)
            text = text.replace(line, new + fix[3] + tail.replace("`B70_MEMORY_GB`", "`B70_MAX_VRAM_GB`"))
        else:
            text = text.replace(old, new)
        texts[path] = text
    for path, text in texts.items():
        pathlib.Path(path).write_text(text)
    print("handfix, commit {}: {} written".format(number, ", ".join(texts)))


if __name__ == "__main__":
    main()
