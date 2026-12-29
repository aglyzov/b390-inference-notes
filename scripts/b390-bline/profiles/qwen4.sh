# compare_port.sh's profile for Qwen4-35B-A3B (its default): the port on its own W4A16 g64 export, B-Line on its int4
# pack; B-Line's block drafter its DBlaze-V4; the long prompts the Qwen4 export's (q4exp_4k, q4exp_32k ids).
snap=$HOME/local/models/Qwen4-35B-A3B-W4A16-g64-AutoRound-GPTQ
draft=${DRAFT:-$HOME/local/models/Qwen4-35B-A3B-DFlash2-W4A16-g64-AutoRound}       # the port's DFlash 2 drafter
block_model=${DBLAZE:-${BLOCK_MODEL:-$HOME/local/models/b-line/Qwen4-35B-A3B-B-Line-DBlaze-V4}}   # B-Line's block drafter
bline_launcher=$HOME/local/bin/run-bline
port_launcher=$HOME/local/bin/run-b70-qwen4
long='q4exp_4k q4exp_32k'     # the long prompts: tests/golden/prompts/<name>.ids
maxlen=40960; cap=36          # b70-decode's context and VRAM cap (GiB)
bmtp=2                        # B-Line's MTP depth in its mtp step
block=dblaze                  # the stem of the block drafter's step (bline.<block>.*, serve.<block>.*)
mtp_label='B-Line MTP 2'; block_label='DBlaze-V4'; port_draft_label='port DFlash 2'   # the report's column labels
pprefix=4; pcap=36; pctx=     # the port's server: the prefix cache in GiB, the cap, the context (empty: the launcher's)
export CONTEXT=${CONTEXT:-40960}   # B-Line's context in every step (its launcher's default is now the trained one)
