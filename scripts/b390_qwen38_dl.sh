#!/usr/bin/env bash
# Download urakozz/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ, the checkpoint intel-arc-inference-server reads, at revision
# 84575a18f209992ef96d819b31f924b489e3d55d into ~/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ/: 20.05 GB in 19 files. Every file is checked against the
# byte size and SHA-256 below before it is accepted (Hugging Face's LFS oids; the smaller files hashed from the
# revision). The superseded 4-shard set (*-of-00004.safetensors) is left out, as the project's own download line does.
# Resumable: rerun it to continue a partial download.   Usage: b390_qwen38_dl.sh [--dry-run]
set -uo pipefail
REPO=urakozz/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ
REV=84575a18f209992ef96d819b31f924b489e3d55d
BASE="$HOME/local/models/Qwen3.8-27B-W4A16-g64-AutoRound-GPTQ"
DRY=${1:-}
[ -n "$DRY" ] || mkdir -p "$BASE"

dl_file() {  # name, expected bytes, expected sha256
  local name="$1" bytes="$2" sha="$3" out part url size got attempt rc
  out="$BASE/$name"; part="$out.part"
  url="https://huggingface.co/$REPO/resolve/$REV/$name"
  if [ ! -f "$out" ] || [ "$(stat -c %s "$out")" != "$bytes" ]; then
    [ -n "$DRY" ] && { echo "would download $name ($bytes bytes)"; return 0; }
    for attempt in $(seq 1 40); do
      echo "$(date '+%F %T') download attempt $attempt: $name ($bytes bytes)"
      curl -L --fail --silent --show-error -C - --retry 5 --retry-delay 5 -o "$part" "$url"
      rc=$?
      size=$(stat -c %s "$part" 2>/dev/null || echo 0)
      [ "$rc" = 0 ] && [ "$size" = "$bytes" ] && break
      echo "$(date '+%F %T') attempt $attempt ended: curl exit $rc, have $size of $bytes bytes"
      [ "$size" -ge "$bytes" ] && rm -f "$part"
      sleep 10
    done
    if [ "$(stat -c %s "$part" 2>/dev/null || echo 0)" != "$bytes" ]; then
      echo "$(date '+%F %T') FAILED: the size of $name is not $bytes" >&2
      return 1
    fi
  fi
  if [ -f "$out" ]; then got=$(sha256sum "$out" | cut -d' ' -f1); else got=$(sha256sum "$part" | cut -d' ' -f1); fi
  if [ "$got" != "$sha" ]; then
    echo "$(date '+%F %T') FAILED: the sha256 of $name is $got, not $sha" >&2
    return 1
  fi
  [ -f "$out" ] || mv "$part" "$out"
  echo "$(date '+%F %T') OK: $name"
}

main_block() {
  echo "$(date '+%F %T') === download run (pid $$)${DRY:+, dry run} ==="
  fail=0
  dl_file ".gitattributes" 1570 34448b82c17d60fec9b65b1f093c115ddbaadc04beb1b0140b6bfed2e012a930 || fail=1
  dl_file "README.md" 3563 8bc79985e3b9f6f06348c3e32513607b0f2e3f5a1724f9ea1b9d71f285053b42 || fail=1
  dl_file "chat_template.jinja" 8952 c3cf9e34abf4f9e36c2d72165aa9c132d3e2a725b6c2586aaa3a8af9d7a81041 || fail=1
  dl_file "config.json" 12375 3b93e6927321334f5b855e966f2f788d006152255604511c8c5a3a5b321ba3c5 || fail=1
  dl_file "generation_config.json" 214 d0d0ed2e37cdfafef4a5067d5ea2407b05f4fb50526e47c008a5b235d50240fb || fail=1
  dl_file "model-00001-of-00007.safetensors" 3198316984 e75bf66ad0f03c80ae25e6fc8af5ecc9d2974d88cb3b60f01083eeaf7fefa55b || fail=1
  dl_file "model-00002-of-00007.safetensors" 3189840112 af8e65b13eb925b2f467645181ef46be8f49d7093777ee92d53032003cd9ee80 || fail=1
  dl_file "model-00003-of-00007.safetensors" 3198317304 0e7451d22109fb91e0eb536c8f5651a6cf4bb05de968ed7a4635cfdc04840477 || fail=1
  dl_file "model-00004-of-00007.safetensors" 3200209088 97065f6532f9fb57ca390442f2a7ea62a008ae85b75d750892f44d171f55d897 || fail=1
  dl_file "model-00005-of-00007.safetensors" 1312898888 efb113d03c94fb3eb4ccfc238c9f50eb43aa2c70d93a28aa5bf69c98c266fd05 || fail=1
  dl_file "model-00006-of-00007.safetensors" 2542807272 55a14ee79d3e5a65a8731d89426f4df477e8bdc7daa7976d41254d8afb9432f0 || fail=1
  dl_file "model-00007-of-00007.safetensors" 2542796896 6866cf8adcccc4cc6a00e74bc025f1a774fb52103b70f2674d0288272951a733 || fail=1
  dl_file "model.safetensors.index.json" 229892 fb285dc08fdd37e46881f3827b70f2257150f0ef884bdc4766ae1a1cdd81bdac || fail=1
  dl_file "model_extra_tensors.safetensors" 849400392 1d8268aa85ace093a561e3e7b63b9d390dac1cd55a90cd55b5ec509c3c9da9fe || fail=1
  dl_file "preprocessor_config.json" 443 3a159dfec9978a186a72ba085e0ad6a050f3968d8b364218d7bd13f5c89381f2 || fail=1
  dl_file "processor_config.json" 1191 d89ef49ce9cd37fbf510158e13c1ef063d9286411c1ec9049932dbe0487143b1 || fail=1
  dl_file "quantization_config.json" 8378 6f7e522743c071d38ddde37abc9ff6d2c675e36875952870649b1d98fd2fb3a7 || fail=1
  dl_file "tokenizer.json" 19989325 06b9509352d2af50381ab2247e083b80d32d5c0aba91c272ca9ff729b6a0e523 || fail=1
  dl_file "tokenizer_config.json" 1166 5f7aa0d810000c4a0940b35c8f16e56c3439260fccc13a321826ebc3ccf2501f || fail=1
  if [ -z "$DRY" ] && [ "$fail" = 0 ]; then
    ( cd "$BASE" && sha256sum .gitattributes README.md chat_template.jinja config.json generation_config.json model-00001-of-00007.safetensors model-00002-of-00007.safetensors model-00003-of-00007.safetensors model-00004-of-00007.safetensors model-00005-of-00007.safetensors model-00006-of-00007.safetensors model-00007-of-00007.safetensors model.safetensors.index.json model_extra_tensors.safetensors preprocessor_config.json processor_config.json quantization_config.json tokenizer.json tokenizer_config.json > SHA256SUMS )
    echo "$(date '+%F %T') === all files verified; SHA256SUMS written ==="
  fi
  echo "$(date '+%F %T') === end, fail=$fail ==="
  exit $fail
}
if [ -n "$DRY" ]; then main_block; else main_block >> "$BASE/download.log" 2>&1; fi
