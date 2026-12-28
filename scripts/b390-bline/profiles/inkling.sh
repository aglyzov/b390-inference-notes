# compare_port.sh's profile for Inkling-2-Mini (a looped mixture of experts: 24 layers run as 48 visits): the port on
# Thinking Machines' release (the experts in their NVFP4 and MXFP8 codes), B-Line on its B70-B60-NVFP4-MXFP8-Q8 pack
# (the same expert codes in a Q8_0 trunk; run-bline-inkling).
# The model's own head (the release's mtp.safetensors: "DSpark" to the port, which runs it as --spec mtp; "DFlare" to
# B-Line, which ships it bit-exact beside its pack and loads it as int4, depth 5 by default): the mtp step's runs.
# The port's server refuses --spec mtp on one card (upstream 1.15.0: "SlotsEngine: --spec dflash without the engine's
# drafter"), so its DSpark runs are b70-decode's alone (port.mtp.*): pspecs leaves mtp out of its server's.
# The separate drafter on the port: DFlash 2 of incoai's design (5 layers, blocks of 8, the taps after visits 5, 23,
# 41, 48), in upstream's W4A16 g64 export (the BF16 release beside it loads too). The separate drafter on B-Line:
# DBlaze-FT-V4, B-Line's own fine-tune of the release's head (the same 54 tensors as mtp.safetensors), at depth 5.
# Neither engine loads the other's: the port has no loader for B-Line's tensor set and B-Line none for a DFlash 2 on
# this model. (BLOCK=, BLOCK_LABEL=, DBLAZE= name another drafter for B-Line's drafter step; DRAFT=, LABEL=,
# SPECS=dflash for the port's server.)
# The prompts: the golden prose, code and cjk texts and the two long ones, as prompts/muse keeps them, under Inkling's
# tokenizer (prompts/inkling, made by the port's server; they round-trip).
snap=$HOME/local/models/Inkling-2-Mini
draft=${DRAFT:-$HOME/local/models/Inkling-2-Mini-DFlash2-W4A16-g64-AutoRound}       # the port's DFlash 2 drafter
block=${BLOCK:-dblaze}         # the stem of B-Line's drafter step (bline.<block>.*)
block_label=${BLOCK_LABEL:-DBlaze-FT-V4}
block_model=${DBLAZE:-${BLOCK_MODEL:-$HOME/local/models/b-line/B-Line-Mini-Inkling-2-Mini/DBlaze-FT-V4}}   # B-Line's
bline_launcher=$HOME/local/bin/run-bline-inkling
port_launcher=$HOME/local/bin/run-b70-inkling
pdir=$HOME/local/inference/scripts/b390-bline/prompts/inkling   # the prompts: <name>.ids, and their text
long='long long32k'            # the long prompts: <pdir>/<name>.ids (3,940 and 33,862 ids)
maxlen=40960; cap=36           # b70-decode's context and VRAM cap (GiB)
bmtp=5                         # B-Line's own head at depth 5 in its mtp step (its default)
pspecs='off dflash'            # the port's server: no mtp run (above)
mtp_label='B-Line DFlare 5'; port_draft_label='port DFlash 2'
port_mtp_label='port dec DSpark'   # the report's column labels
pprefix=4; pcap=36; pctx=40960   # the port's server: the prefix cache in GiB, the cap, the context
export CONTEXT=${CONTEXT:-40960}   # B-Line's context in every step, the same (its launcher's default is the trained one)
