# compare_port.sh's profile for Muse-Glimmer-1.5-30B: the port on Meta's INT4 QAT release, B-Line on its W4-g32 pack
# with the QAT g256 overlay (run-bline-muse); the drafter on each side its engine's own, the same design both (5 layers,
# width 6656, blocks of 16, the taps after layers 1, 13, 25, 37, 49): Meta's assistant, a DFlash 2 drafter at K <= 15,
# on the port; B-Line's DBlaze-P8 at full width, int4 at load, on B-Line. Neither engine reads the other's (the port's
# loader wants Meta's packed fractional_q4 layout, B-Line's a BF16 release).
# No MTP head on either engine (bmtp empty): the MTP runs are left out of every step.
# The prompts are the port's own Muse ones (tests/golden/prompts/muse_*.ids: the golden prose, code and cjk texts under
# Muse's tokenizer), kept as prose, code, cjk and long (3,240 ids, across the 2,048 sliding window) under prompts/muse/,
# with long32k: the Qwen3.8 comparison's 32K text under the same tokenizer.
snap=$HOME/local/models/Muse-Glimmer-1.5-30B-INT4
draft=${DRAFT:-$HOME/local/models/Muse-Glimmer-1.5-30B-INT4-assistant}       # the port's drafter
block_model=${DBLAZE:-${BLOCK_MODEL:-$HOME/local/models/b-line/Muse-Glimmer-1.5-30B-B-Line/DBlaze-P8}}   # B-Line's
bline_launcher=$HOME/local/bin/run-bline-muse
port_launcher=$HOME/local/bin/run-b70-muse
pdir=$HOME/local/inference/scripts/b390-bline/prompts/muse   # the prompts: <name>.ids, and the short ones' text
long='long long32k'            # the long prompts: <pdir>/<name>.ids
maxlen=40960; cap=36           # b70-decode's context and VRAM cap (GiB)
bmtp=                          # no MTP head on either engine
plain_env='DRAFTER=0'          # B-Line plain: run-bline-muse's switch
texts=port                     # the port's server turns the ids into text: B-Line's Muse engine has no prompt log-probabilities
block=dblaze                   # the stem of B-Line's drafter step (bline.dblaze.*); the port's is serve.dflash.*
mtp_label='B-Line MTP'; block_label='DBlaze-P8'; port_draft_label='port DFlash 2'   # the report's column labels
pprefix=4; pcap=36; pctx=40960   # the port's server: the prefix cache in GiB, the cap, the context (B-Line's: below)
export CONTEXT=${CONTEXT:-40960}   # B-Line's context in every step (its launcher's default is now the trained one)
