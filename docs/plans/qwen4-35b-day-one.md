# Qwen4-35B-A3B on day one: verify, then publish

**Status:** plan, 4 Dec 2026. Script: [`bench-kit/scripts/qwen4-35b.sh`](../../bench-kit/scripts/qwen4-35b.sh). Rig: 2x R9700 (64 GB VRAM), 91 GiB RAM.

## The release

[Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B), **Apache-2.0** (so the lab's publishing rule allows quants), released 4 Dec 2026: 35B parameters with 3B active, plus a 20B n-gram embedding table and a 2B MTP layer; 40 layers in a 3 Gated DeltaNet to 1 Qwen Sparse Attention pattern; 256 experts (8 routed + 1 shared); 4-branch hyper-connections; 1M context; a vision encoder. BF16 download: 33 shards, about 112 GB.

llama.cpp master `59b7165` (3 Dec 2026) converts it: `Qwen4MoeForConditionalGeneration` is registered in `conversion/qwen4exp.py`, the same `qwen4exp` architecture as Qwen3.8-Flash-Next, which has run on this rig since October.

Already on the Hub when this plan was written: ggml-org and Unsloth GGUFs, MLX and NVFP4 versions, all a few hours old. None says it was checked on AMD.

## What this adds

1. **Sparse attention on ROCm, at full scale:** research question 1 in the [architecture map](../architecture-map.md). The backend-only KLD (ROCm Q8_0 against CPU Q8_0, the same file) shows whether Qwen Sparse Attention computes correctly on RDNA4.
2. **Measured quant cost:** Q8_0 and Q4_K_M against a CPU BF16 reference.
3. **The PLE table on AMD:** where llama.cpp puts the 20B n-gram table, and what it costs. Feeds the [NVMe plan](nvme-embedding-tables.md).

BF16 (about 115 GB) does not fit 2x 32 GB, so the backend-only check uses Q8_0 on both sides instead of BF16 (Inkling's method needed BF16 on the GPUs).

## Guesses (written 4 Dec, before any run)

| Measure | Guess |
|---|---|
| Backend only: ROCm Q8_0 vs CPU Q8_0, mean KLD | under 0.005 (Inkling's backend gap was 0.0026) |
| Backend only: same top token | above 97% |
| Q8_0 vs CPU BF16, perplexity ratio | within 0.2% |
| Q4_K_M vs CPU BF16, mean KLD | 0.01 to 0.04 |
| Q4_K_M vs CPU BF16, same top token | 93 to 97% |
| Where llama.cpp puts the PLE table | system RAM through the memory map (as with Qwen3.8) |

**Publish gate, set in advance:** backend-only mean KLD above 0.05 means do not publish; open an issue instead, with the numbers.

## Order on the night

1. `hf download Qwen/Qwen4-35B-A3B --local-dir /mnt/models/qwen4-35b-a3b` (112 GB; time depends on the line).
2. `./qwen4-35b.sh build`, then `convert`, `quant`: about 1 to 2 hours.
3. `./qwen4-35b.sh kld`, then `ppl`.
4. Check every number against the guesses, run GGUF Radar on the files, then upload to `askthesultans/Qwen4-35B-A3B-GGUF` with the Inkling card as the template (hashes, method, results, security section, the like request), and the results as a dataset.

## Not in this first pass

Vision (mmproj), the MTP head and speed numbers: added later, each checked the same way.
