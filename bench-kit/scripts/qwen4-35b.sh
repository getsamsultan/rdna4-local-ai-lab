#!/usr/bin/env bash
# Qwen4-35B-A3B (Qwen, Apache-2.0, released 4 Dec 2026) on ROCm with llama.cpp master, verified before publishing.
# Same architecture family as Qwen3.8-Flash-Next (llama.cpp arch "qwen4exp"): 3 Gated DeltaNet layers to 1 Qwen Sparse
# Attention layer, 256 experts (8 + 1 shared), hyper-connections, a 20B n-gram (PLE) table at layer 2, 1 MTP layer.
# Stages, in order, or "all":
#   build    worktree of llama.cpp at REF + ROCm image (--target full, includes the converter)
#   convert  official BF16 safetensors -> BF16 GGUF (text model; vision is a separate mmproj, not made here).
#            CHECKS the GGUF says qwen4exp and carries the sparse-attention indexer and PLE keys.
#   quant    BF16 -> Q8_0 and Q4_K_M, sha256 of everything
#   ppl      perplexity on wikitext-2, ctx 2048, Q8_0 and Q4_K_M on the GPUs (BF16 does not fit 2x 32 GB)
#   kld      two CPU references (BF16 and Q8_0, 20 chunks, logits saved), then:
#              backend only:  ROCm Q8_0 vs CPU Q8_0 (same file, so only the backend differs)
#              quant cost:    ROCm Q8_0 and Q4_K_M vs CPU BF16
# Usage: [REF=<commit>] [HIP=0,1] [QUANTS="q8_0 q4_k_m"] [GPU_ARGS="-ngl 99 -sm layer -fa on"] ./qwen4-35b.sh <stage>|all
#   Needs: no containers holding the GPUs (docker stop lab-llm lemon)
#   Disk: about 400 GB in all (download 112 GB, BF16 GGUF ~115 GB, quants, two reference logit files ~20 GB each).
set -euo pipefail
STAGE="${1:?usage: $0 build|convert|quant|ppl|kld|all}"
SRC="${SRC:-$HOME/llama.cpp}"                     # existing upstream clone, left untouched
WT="${WT:-$HOME/llama-qwen4}"                     # separate worktree
REF="${REF:-59b7165}"                             # llama.cpp master on 3 Dec 2026, checked to convert Qwen4MoeForConditionalGeneration
HFDIR="${HFDIR:-/mnt/models/qwen4-35b-a3b}"       # hf download Qwen/Qwen4-35B-A3B --local-dir $HFDIR
OUTDIR="${OUTDIR:-/mnt/models/qwen4-35b-a3b-gguf}"
NAME=qwen4-35b-a3b
OUT="$HOME/bench/qwen4-$(date +%F)"; mkdir -p "$OUT" "$OUTDIR"
QUANTS="${QUANTS:-q8_0 q4_k_m}"
GPU_ARGS="${GPU_ARGS:--ngl 99 -sm layer -fa on}"
ARCH="${ARCH:-gfx1201}"
TAG="${TAG:-}"
log() { echo "$(date -Is) $*" | tee -a "$OUT/qwen4.log"; }
image() { cat "$OUT/image.txt" 2>/dev/null || ls -t "$HOME"/bench/qwen4-*/image.txt 2>/dev/null | head -1 | xargs -r cat || true; }
gpus_free() {
  local busy; busy=$(docker ps --format '{{.Names}}')
  [ -z "$busy" ] || { log "STOP: running containers may hold VRAM: $(echo $busy). docker stop them first, start them after."; exit 1; }
}
run() {  # run <gpu|cpu> <entrypoint> <args...>
  local mode=$1 ep=$2 img; shift 2
  img=$(image); [ -n "$img" ] || { log "STOP: no image, run the build stage first"; exit 1; }
  local dev=(); [ "$mode" = gpu ] && dev=(--device /dev/kfd --device /dev/dri --group-add video --group-add render -e HIP_VISIBLE_DEVICES="${HIP:-0,1}")
  docker run --rm "${dev[@]}" -v "$HFDIR:/hf:ro" -v "$OUTDIR:/out" -v "$OUT:/log" --entrypoint "$ep" "$img" "$@"
}

build() {
  cd "$SRC" && git fetch -q origin master
  [ -d "$WT" ] || git worktree add -q --detach "$WT" origin/master
  cd "$WT" && git fetch -q origin master && git checkout -q --detach "$REF"
  local sha; sha=$(git rev-parse --short HEAD)
  ls src/models/qwen4exp.cpp >/dev/null 2>&1 && grep -q 'Qwen4MoeForConditionalGeneration' conversion/qwen4exp.py \
    || { log "STOP: $sha cannot convert or run Qwen4-35B-A3B"; exit 1; }
  local tag="lab-llama:qwen4-$sha-$ARCH"
  log "building $tag from llama.cpp $sha ($(git log -1 --format=%cd --date=short))"
  docker build -f .devops/rocm.Dockerfile --target full --build-arg ROCM_DOCKER_ARCH="$ARCH" -t "$tag" . > "$OUT/build.log" 2>&1 \
    || { log "STOP: build failed, see $OUT/build.log"; tail -20 "$OUT/build.log"; exit 1; }
  echo "$tag" > "$OUT/image.txt"; log "built $tag"
}

convert() {
  [ -f "$HFDIR/config.json" ] || { log "STOP: no config.json in $HFDIR: is the download finished?"; exit 1; }
  [ -f "$HFDIR/model-00033-of-00033.safetensors" ] || { log "STOP: shard 33 missing: is the download finished?"; exit 1; }
  log "hashing the release (sha256 of every shard)"
  (cd "$HFDIR" && sha256sum *.safetensors) > "$OUT/hf-weights.sha256"
  log "converting safetensors -> BF16 GGUF"
  run cpu python3 /app/convert_hf_to_gguf.py /hf --outtype bf16 --outfile "/out/$NAME-bf16.gguf" > "$OUT/convert.log" 2>&1 \
    || { log "STOP: convert failed"; tail -20 "$OUT/convert.log"; exit 1; }
  run cpu python3 -c "import gguf,sys; r=gguf.GGUFReader('/out/$NAME-bf16.gguf'); \
a=bytes(r.fields['general.architecture'].parts[-1]).decode(); keys=list(r.fields); \
idx=[k for k in keys if 'indexer' in k]; ple=[k for k in keys if 'ple' in k or 'ngram' in k]; hc=[k for k in keys if 'hyper_connection' in k]; \
print('arch', a); print('indexer keys', idx or 'NONE'); print('ple keys', ple or 'NONE'); print('hyper-connection keys', hc or 'NONE'); \
print('chat template', 'tokenizer.chat_template' in r.fields); \
sys.exit(0 if a=='qwen4exp' and idx and ple else 1)" | tee "$OUT/arch-check.txt" \
    || { log "STOP: GGUF is not qwen4exp, or lacks indexer or PLE keys"; exit 1; }
  log "arch check: $(tr '\n' ' ' < "$OUT/arch-check.txt")"
  grep -E 'n_tensors|total_size|successfully' "$OUT/convert.log" | tee -a "$OUT/qwen4.log" || true
}

quant() {
  for q in Q8_0 Q4_K_M; do
    log "quantising $q"
    run cpu /app/llama-quantize "/out/$NAME-bf16.gguf" "/out/$NAME-$(echo $q | tr A-Z a-z).gguf" "$q" > "$OUT/quant-$q.log" 2>&1 \
      || { log "STOP: quantise $q failed"; tail -20 "$OUT/quant-$q.log"; exit 1; }
  done
  log "hashing"; (cd "$OUTDIR" && sha256sum *.gguf) | tee "$OUT/gguf.sha256"
}

wiki() {
  [ -f "$OUTDIR/wiki.test.raw" ] && return
  for d in /mnt/models/inkling-2-mini-gguf /mnt/models/ripple-65b-gguf; do
    [ -f "$d/wiki.test.raw" ] && { cp "$d/wiki.test.raw" "$OUTDIR/"; return; }
  done
  (cd "$OUTDIR" && bash "$WT/scripts/get-wikitext-2.sh" >/dev/null && mv wikitext-2-raw/wiki.test.raw . && rm -rf wikitext-2-raw*)
}

ppl() {
  gpus_free; wiki
  for q in $QUANTS; do
    log "perplexity $q, ctx 2048, GPUs ${HIP:-0,1} ($ARCH), $GPU_ARGS"
    run gpu /app/llama-perplexity -m "/out/$NAME-$q.gguf" -f /out/wiki.test.raw -c 2048 $GPU_ARGS \
      > "$OUT/ppl-$q$TAG.log" 2>&1 || true
    grep -E 'model buffer size' "$OUT/ppl-$q$TAG.log" | sed "s/^/$q: /" | tee -a "$OUT/qwen4.log" || true
    grep -E 'Final estimate' "$OUT/ppl-$q$TAG.log" | sed "s/^/$q: /" | tee -a "$OUT/qwen4.log" || log "$q: no final estimate, see ppl-$q$TAG.log"
  done
}

cpu_base() {  # cpu_base <quant>: CPU reference logits for one file, reused only if the run that wrote it finished
  local q=$1 base="/out/kld-cpu-$1-c20.bin" done="$OUTDIR/kld-cpu-$1-c20.done"
  [ -f "$done" ] && return
  rm -f "$OUTDIR/kld-cpu-$q-c20.bin" 2>/dev/null || run cpu rm -f "$base"
  log "CPU $q reference, 20 chunks (saves logits; the PLE table is read through the memory map)"
  run cpu /app/llama-perplexity -m "/out/$NAME-$q.gguf" -f /out/wiki.test.raw -c 2048 --chunks 20 -t 16 \
    --kl-divergence-base "$base" > "$OUT/kld-cpu-base-$q.log" 2>&1 \
    && grep -q 'Final estimate' "$OUT/kld-cpu-base-$q.log" \
    || { log "STOP: CPU $q reference did not finish, see kld-cpu-base-$q.log"; exit 1; }
  grep 'Final estimate' "$OUT/kld-cpu-base-$q.log" | sed "s/^/cpu $q: /" | tee -a "$OUT/qwen4.log"
  sha256sum "$OUTDIR/kld-cpu-$q-c20.bin" | tee "$done"
}

score() {  # score <gpu quant> <cpu reference quant> <label>
  log "KLD: ROCm $1 vs CPU $2 ($3), $GPU_ARGS"
  run gpu /app/llama-perplexity -m "/out/$NAME-$1.gguf" -c 2048 --chunks 20 $GPU_ARGS \
    --kl-divergence-base "/out/kld-cpu-$2-c20.bin" --kl-divergence > "$OUT/kld-rocm-$1-vs-cpu-$2$TAG.log" 2>&1 || true
  grep -E 'Mean +KLD|Same top p|Mean PPL\(Q\)/PPL\(base\)' "$OUT/kld-rocm-$1-vs-cpu-$2$TAG.log" | sed "s/^/$1 vs cpu $2: /" | tee -a "$OUT/qwen4.log"
}

kld() {
  gpus_free; wiki
  cpu_base q8_0
  score q8_0 q8_0 "backend only"
  cpu_base bf16
  for q in $QUANTS; do score "$q" bf16 "quant cost plus backend"; done
}

case "$STAGE" in
  build) build ;; convert) convert ;; quant) quant ;; ppl) ppl ;; kld) kld ;;
  all) build; convert; quant; ppl; kld ;;
  *) echo "unknown stage $STAGE"; exit 1 ;;
esac
log "stage $STAGE done; results in $OUT"
