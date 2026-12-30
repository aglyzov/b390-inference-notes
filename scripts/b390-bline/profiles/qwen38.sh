# compare_port.sh's profile for Qwen3.8-27B: the port on its own W4A16 g64 export (urakozz's), B-Line on the W4A16
# AutoRound pack it serves (dbirks's: int4, groups of 128; it refuses ours, groups of 64); the block drafter on both
# sides a DFlash 2 of z-lab's release (B-Line: the release itself; the port: urakozz's W4A16 export of it); the long
# prompts the Qwen3.8 export's (long: 2,820 ids; long32k: 32,768 ids).
snap=$HOME/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ
draft=${DRAFT:-$HOME/local/models/b-line/Qwen3.8-27B-DFlash2-W4A16-g64-AutoRound}       # the port's DFlash 2 drafter
block_model=${DBLAZE:-${BLOCK_MODEL:-$HOME/local/models/b-line/Qwen3.8-27B-DFlash2}}   # B-Line's block drafter
bline_launcher=$HOME/local/bin/run-bline-qwen38
port_launcher=$HOME/local/bin/run-b70-qwen38
long='long long32k'            # the long prompts: tests/golden/prompts/<name>.ids
maxlen=40960; cap=36           # b70-decode's context and VRAM cap (GiB)
bmtp=${BMTP:-3}                 # B-Line's MTP depth in its mtp step (the engine's default for a lone stream)
block=dflash                   # the stem of the block drafter's step (bline.<block>.*; the port's is its serve.dflash)
mtp_label='B-Line MTP 3'; block_label='DFlash 2'; port_draft_label='port DFlash 2'   # the report's column labels
pprefix=4; pcap=36; pctx=40960   # the port's server: the prefix cache in GiB, the cap, the context
export CONTEXT=${CONTEXT:-40960}   # B-Line's context in every step (its launcher's default is now the trained one)
