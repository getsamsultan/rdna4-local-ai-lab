---
license: cc-by-4.0
pretty_name: Inkling 2 Mini GGUF verification on AMD ROCm
tags:
  - gguf
  - llama.cpp
  - rocm
  - amd
  - rdna4
  - quantization
  - evaluation
  - inkling2_loop
size_categories:
  - n<1K
configs:
  - config_name: kl_divergence
    data_files: kl_divergence.csv
    default: true
  - config_name: perplexity
    data_files: perplexity.csv
  - config_name: multi_gpu_split
    data_files: multi_gpu_split.csv
  - config_name: timing
    data_files: timing.csv
  - config_name: files
    data_files: files.csv
---

# Inkling 2 Mini GGUF: verification results on AMD ROCm

The measurements behind [askthesultans/Inkling-2-Mini-GGUF](https://huggingface.co/askthesultans/Inkling-2-Mini-GGUF): how much each quant of [Inkling 2 Mini](https://huggingface.co/thinkingmachines/Inkling-2-Mini) loses, whether the new looped architecture computes correctly on AMD GPUs, and how llama.cpp places it across several cards.

## Tables

| Config | What it holds |
|---|---|
| `kl_divergence` | Each GGUF on ROCm against a **CPU BF16 reference**: mean KL divergence, same-top-token rate, perplexity ratio, with errors. The BF16 row measures the GPU backend alone |
| `perplexity` | wikitext-2 test set, context 2048, full set, per quant |
| `multi_gpu_split` | Which tensor splits load or run out of memory, with stored layers per card. Rows marked "derived" are worked out from the rule, not measured |
| `timing` | Wall time for the full perplexity run under two splits (one run each, a hint, not an A-B-A) |
| `files` | sha256 of the BF16 conversion, both published quants and the CPU reference logits |

## Headline

- **ROCm computes Inkling correctly:** ROCm against CPU on the same BF16 file gives mean KLD 0.0026, the size of ordinary backend rounding (a 65B dense model measured the same way on the same rig: 0.0022).
- **Q8_0 is practically lossless:** +0.03% perplexity. **Q4_K_M** costs 0.71% and keeps the same top token 95% of the time.
- **Multi-GPU split rule:** the looped model has 48 cache slots (24 stored layers plus 2 extra passes of the 12 looped ones). llama.cpp's `-sm layer` divides 49 slots (48 plus output) across cards, but weights live only in slots 0 to 23. So the default split overloads the first card. Matching splits: `-ts 8,8,33` on 3 cards (measured), `-ts 12,37` on 2 cards (derived, not yet run).

## Setup

| | |
|---|---|
| Model | `thinkingmachines/Inkling-2-Mini` (Apache-2.0), text backbone only |
| Engine | llama.cpp `46eb1742d` (21 Nov 2026), ROCm 7.2.1 container |
| GPUs | 3x AMD Radeon AI PRO R9700, 32 GB each, gfx1201 (RDNA4) |
| Reference | The same BF16 GGUF on CPU, logits saved with `--kl-divergence-base` |
| Date | 21 Nov 2026 |

Guesses were written down before the runs, and a publish gate was set in advance (ROCm BF16 KLD above 0.05 means do not publish; the result passed by a factor of 20). Full method, commands and caveats: [the write-up](https://github.com/getsamsultan/rdna4-local-ai-lab/blob/main/data/2026-11-21-inkling-2-mini-rocm.md).

## Caveats

- One evaluation text (wikitext-2); KLD over 20 chunks.
- Text only: vision and multi-token prediction are not in the GGUFs.
- Tested on RDNA4 only.

## Use it

```python
from datasets import load_dataset
kld = load_dataset("askthesultans/Inkling-2-Mini-GGUF-verification", "kl_divergence", split="train")
```

If these numbers saved you time, a ❤️ like on this dataset or on [the model](https://huggingface.co/askthesultans/Inkling-2-Mini-GGUF) helps other AMD users find verified quants.

## Licence and credits

Measurements by Sam Sultan, under CC BY 4.0. Model by Thinking Machines Lab. GGUF support by the llama.cpp contributors. Not affiliated with Thinking Machines Lab or AMD.
