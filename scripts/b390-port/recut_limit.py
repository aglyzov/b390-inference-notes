#!/usr/bin/env python3
"""Author the VRAM limit commit on upstream's code, the first of the re-cut series: the cap alone, no B390 in it.

usage: recut_limit.py <worktree> <tip commit>
The worktree is on origin/main; the tip commit (the eight on that base) gives the two new files and one doc row.
Every edit is an exact replacement that has to match once, so a file that is not as expected stops the script
before anything is written.
"""
import pathlib
import subprocess
import sys

wt, tip = pathlib.Path(sys.argv[1]), sys.argv[2]
edits = []


def sub(path, old, new):
    edits.append((path, old, new))


def after(path, anchor, addition):
    sub(path, anchor, anchor + addition)


def before(path, anchor, addition):
    sub(path, anchor, addition + anchor)


def from_tip(path):
    return subprocess.check_output(['git', 'show', '{}:{}'.format(tip, path)])


taken = ['src/cli/vram_limit.h', 'tests/cli/vram_limit_test.cc']

# --- l0: the limit's store and what it leaves of the card's figure ---
after('src/l0/gpu_info.h',
      'constexpr bool runs_build(uint32_t device_id, std::string_view target) { return !is_d270(device_id) || target == "cri"; }\n',
      '// What the engine plans against once the VRAM limit is given (l0::Context::set_vram_limit): the lesser of the card\'s\n'
      '// figure and of the limit. No limit (0) leaves the figure.\n'
      'constexpr size_t limited_memory(size_t bytes, size_t limit) { return limit != 0 && limit < bytes ? limit : bytes; }\n')
sub('src/l0/context.h',
    '  // "of <GB>" of Engine::memory_line() and the budget --max-len auto plans against.\n'
    '  size_t memory_bytes() const;\n',
    '  // "of <GB>" of Engine::memory_line() and the budget --max-len auto plans against; never more than the VRAM limit\n'
    '  // (set_vram_limit) when one is given.\n'
    '  size_t memory_bytes() const;\n'
    '  // The most video memory (VRAM) the engine may hold: 0, no limit, or bytes. Given once, before anything asks, from\n'
    '  // the command line or the environment (cli/vram_limit.h); memory_bytes() is then the lesser of the card\'s figure\n'
    '  // and of it, and so is every plan\'s.\n'
    '  static void set_vram_limit(size_t bytes);\n'
    '  static size_t vram_limit();\n')
after('src/l0/context.cc', '#include <algorithm>\n', '#include <atomic>\n')
sub('src/l0/context.cc', 'size_t Context::memory_bytes() const { return device_memory(dev_); }\n',
    'size_t Context::memory_bytes() const { return limited_memory(device_memory(dev_), vram_limit()); }\n')
after('src/l0/context.cc', 'std::vector<CopyEngine> Context::copy_engines() const { return copy_engines_of(dev_); }\n',
      '\n'
      'namespace {\n'
      '// The most video memory the engine may hold (Context::set_vram_limit): 0 until one is given, which is no limit.\n'
      'std::atomic<size_t> g_vram_limit{0};\n'
      '}  // namespace\n'
      '\n'
      'void Context::set_vram_limit(size_t bytes) { g_vram_limit.store(bytes, std::memory_order_relaxed); }\n'
      'size_t Context::vram_limit() { return g_vram_limit.load(std::memory_order_relaxed); }\n')
sub('src/l0/context.cc', '    g.memory_bytes = device_memory(d);\n',
    '    g.memory_bytes = limited_memory(device_memory(d), vram_limit());\n')

# --- the gate: the card line names the limit when it is what the figure is ---
sub('src/cli/hardware_check.h', 'inline std::string card_line(const l0::GpuInfo& gpu, uint32_t index) {\n',
    '// `limit`: the VRAM limit given (l0::Context::vram_limit), named when it is what the figure is.\n'
    'inline std::string card_line(const l0::GpuInfo& gpu, uint32_t index, size_t limit = 0) {\n')
sub('src/cli/hardware_check.h', '  return std::format("card {}: {} ({}), {} Xe-cores, {} EUs, {} MHz, {:.1f} GB{}", index,\n',
    '  return std::format("card {}: {} ({}), {} Xe-cores, {} EUs, {} MHz, {:.1f} GB{}{}", index,\n')
after('src/cli/hardware_check.h', '                     gpu.max_clock_mhz, gpu.memory_bytes / 1e9,\n',
      '                     limit != 0 && gpu.memory_bytes == limit ? ", by the VRAM limit" : "",\n')
sub('src/cli/hardware_gate.h',
    '  for (uint32_t i = 0; i < hw.visible; ++i) std::println(stderr, "{}", card_line(hw.gpus[i], i));\n',
    '  for (uint32_t i = 0; i < hw.visible; ++i)\n'
    '    std::println(stderr, "{}", card_line(hw.gpus[i], i, l0::Context::vram_limit()));\n')

# --- both programs: the flag, given before anything asks a card ---
apply = ('  // Before anything asks a card: the hardware gate\'s figure and every plan\'s are the limited one.\n'
         '  cli::apply_vram_limit(f.max_vram_gb.given, f.max_vram_gb.value);\n')


def flag(indent):
    return ('  [[=Help("N", "the most video memory (VRAM) the engine may hold, GiB: weights, KV cache and prompt-pass\\n"\n'
            + ' ' * indent + '"buffers. 0, the default: no limit - the card\'s memory. B70_MAX_VRAM_GB gives the default.")]]\n'
            '  Arg<uint32_t> max_vram_gb{0};   // (cli/vram_limit.h)\n')


after('src/cli/b70_decode.cc', '#include "cli/max_len.h"\n', '#include "cli/vram_limit.h"\n')
after('src/cli/b70_decode.cc', '  Arg<std::string> max_len{"16384"};\n', flag(15))
after('src/cli/b70_decode.cc', '  cli::refuse_dropped_model(path);\n', apply)
after('src/cli/b70_serve.cc', '#include "cli/max_len.h"\n', '#include "cli/vram_limit.h"\n')
after('src/cli/b70_serve.cc', '  std::string max_len = "auto";\n', flag(16))
after('src/cli/b70_serve.cc', '    throw std::runtime_error("--vision-sidecar requires --vision on|RELEASE");\n', apply)

# --- tests ---
after('tests/CMakeLists.txt', 'add_test(NAME drafter_origin_test COMMAND drafter_origin_test)\n',
      '# --max-vram-gb / B70_MAX_VRAM_GB: the most video memory the engine may hold (cli/vram_limit.h).\n'
      'add_executable(vram_limit_test cli/vram_limit_test.cc)\n'
      'target_include_directories(vram_limit_test PRIVATE ${CMAKE_SOURCE_DIR}/src ${CMAKE_SOURCE_DIR}/tests)\n'
      'target_link_libraries(vram_limit_test PRIVATE b70_l0)\n'
      'add_test(NAME vram_limit_test COMMAND vram_limit_test)\n')
sub('tests/CMakeLists.txt', '  vram_bars_test vision_protocol_test', '  vram_bars_test vram_limit_test vision_protocol_test')
after('tests/cli/hardware_pair_test.cc', '    CHECK(l0::runs_build(m.device_id, "unknown") == !d270);\n  }\n',
      '  // A limit given: the lesser of the card\'s figure and of it; none given: the figure\n'
      '  CHECK_EQ(l0::limited_memory(62ull << 30, 0), 62ull << 30);\n'
      '  CHECK_EQ(l0::limited_memory(62ull << 30, 30ull << 30), 30ull << 30);\n'
      '  CHECK_EQ(l0::limited_memory(20ull << 30, 30ull << 30), 20ull << 30);\n')
before('tests/cli/hardware_pair_test.cc', '  std::printf("hardware_pair_test: all 3-card and 4-card pairing checks passed\\n");\n',
       '  // 9. The card line names a limit that is what the figure is, and says nothing of one that is not.\n'
       '  {\n'
       '    CHECK(cli::card_line(make_b70(), 0, 0).ends_with(", 32.5 GB"));\n'
       '    CHECK(cli::card_line(make_b70(), 0, 64ull << 30).ends_with(", 32.5 GB"));\n'
       '    CHECK(cli::card_line(make_b70(), 0, 32530000000ull).ends_with(", 32.5 GB, by the VRAM limit"));\n'
       '  }\n'
       '\n')

# --- docs: a row for the flag after the --max-len row, the variable's own row after B70_KV_CACHE ---
flag_row = ('| `--max-vram-gb N` | no limit | the most video memory (VRAM) the engine may hold, GiB: weights, KV cache and '
            'prompt-pass buffers. `0`: no limit, the card\'s memory; `B70_MAX_VRAM_GB` gives the default |\n')
env_rows = [l for l in from_tip('docs/environment-variables.md').decode().split('\n') if l.startswith('| `B70_MAX_VRAM_GB` |')]
assert len(env_rows) == 1, env_rows
rows = {'docs/17-running-models.md': ('| `--max-len auto\\|L` |', flag_row),
        'docs/18-development.md': ('| `--max-len L\\|auto` |', flag_row),
        'docs/environment-variables.md': ('| `B70_KV_CACHE` |', env_rows[0] + '\n')}

# --- apply: all anchors are checked before any file is written ---
texts, added = {}, []
for path, old, new in edits:
    text = texts.get(path) or (wt / path).read_text()
    if text.count(old) != 1:
        raise SystemExit('{}: {} places have the text: {!r}'.format(path, text.count(old), old[:80]))
    texts[path] = text.replace(old, new)
    added += [(path, l) for l in new.split('\n') if l and l not in old.split('\n')]
for path, (prefix, row) in rows.items():
    text = texts.get(path) or (wt / path).read_text()
    found = [l for l in text.split('\n') if l.startswith(prefix)]
    if len(found) != 1:
        raise SystemExit('{}: {} rows start with {!r}'.format(path, len(found), prefix))
    anchor = found[0] + '\n'
    texts[path] = text.replace(anchor, anchor + row)
long = [(p, len(l), l[:60]) for p, l in added if len(l) > 120]
if long:
    raise SystemExit('added lines over 120 characters: {}'.format(long))
for path, text in texts.items():
    (wt / path).write_text(text)
for path in taken:
    (wt / path).write_bytes(from_tip(path))
print('written: {} files edited, {} taken from the tip'.format(len(texts), len(taken)))
