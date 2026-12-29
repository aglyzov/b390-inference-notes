# compare_port.sh's profile for Qwen3.8-27B with the DSpine b16 drafter on both sides: the drafter B-Line ships for this
# model (Tencent's, 16-token blocks, up to 15 guesses). B-Line on the bf16 release (int4 at load, B-Line's depth table for
# it: run-bline-qwen38); the port on urakozz's W4A16 g64 export of it, the release the port's tests name (K 15).
# The rest is qwen38.sh: the port on its own W4A16 g64 export, B-Line on dbirks's AutoRound pack, the long prompts the
# Qwen3.8 export's. The port's "dflash" slot (port.dflash.*, serve.dflash.*) holds its DSpine runs here.
# A folder with this profile starts as a copy of the evening's DFlash 2 folder (profile qwen38) without B-Line's DFlash 2
# runs, so the plain and the MTP figures in its report are that folder's, of the same period (chain_q38_dspine.sh).
snap=$HOME/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ
draft=${DRAFT:-$HOME/local/models/Qwen3.8-27B-DSpine-b16-W4A16-g64-AutoRound}     # the port's DSpine drafter
block_model=${DBLAZE:-${BLOCK_MODEL:-$HOME/local/models/b-line/Qwen3.8-27B-DSpine-b16}}   # B-Line's
bline_launcher=$HOME/local/bin/run-bline-qwen38
port_launcher=$HOME/local/bin/run-b70-qwen38
long='long long32k'            # the long prompts: tests/golden/prompts/<name>.ids
maxlen=40960; cap=36           # b70-decode's context and VRAM cap (GiB)
bmtp=${BMTP:-3}                # B-Line's MTP depth in its mtp step
block=dspine                   # the stem of the block drafter's step (bline.<block>.*)
mtp_label='B-Line MTP 3'; block_label='DSpine b16'; port_draft_label='port DSpine 16'
pprefix=4; pcap=36; pctx=40960   # the port's server: the prefix cache in GiB, the cap, the context
export CONTEXT=${CONTEXT:-40960}   # B-Line's context in every step (its launcher's default is now the trained one)
