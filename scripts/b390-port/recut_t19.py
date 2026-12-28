#!/usr/bin/env python3
"""T19: the hardware page's sentence on the B390's speeds, every figure on mains, the drafters named with their method.

usage: recut_t19.py <path to docs/01-hardware.md>
An exact replacement that has to match once; nothing is written otherwise.
"""
import pathlib
import sys

p = pathlib.Path(sys.argv[1])
t = p.read_text()
old = """On one such host (Core Ultra X9 388H, 12 Xe-cores, system memory), Qwen3.8-27B W4A16 decodes at 6.6–6.9 tokens/s by
`b70-decode --ids` and 10–18 with a drafter; its prompt pass runs at 230 tokens/s at 512 tokens, 422 at 2,048 and
650 at 4,096 by `--bench`, and at 1,079 and 1,038 at 2,048 and 4,096 with the int8 pass (`--prefill-backend
l0-int8`). The B70's figures, measured through the server, are at the top of the README: it has 32 Xe-cores against
the B390's 12, and 638 GB/s of memory of its own.
"""
new = """On one such host (Core Ultra X9 388H, 12 Xe-cores, system memory), Qwen3.8-27B W4A16 decodes at 6.6–6.9 tokens/s by
`b70-decode --ids`; with the model's MTP head (`--spec mtp`) 10.7, 18.1 and 9.3 tokens/s on the prose, code and cjk
prompts of `tests/golden/prompts`, and with the DFlash 2 drafter (`--spec dflash`, K 7) 16.6, 38.8 and 9.1, for 128
ids each and the same greedy ids as the plain run's; its prompt pass runs at 230 tokens/s at 512 tokens, 422 at
2,048 and 650 at 4,096 by `--bench`, and at 1,079 and 1,038 at 2,048 and 4,096 with the int8 pass
(`--prefill-backend l0-int8`). All of these were measured on mains power. The B70's figures, measured through the
server, are at the top of the README: it has 32 Xe-cores against the B390's 12, and 638 GB/s of memory of its own.
"""
if t.count(old) != 1:
    raise SystemExit('{}: {} places have the sentence'.format(p, t.count(old)))
new_t = t.replace(old, new)
long = [len(l) for l in new.split('\n') if len(l) > 120]
if long:
    raise SystemExit('lines over 120 characters: {}'.format(long))
p.write_text(new_t)
print('{}: the sentence replaced'.format(p))
