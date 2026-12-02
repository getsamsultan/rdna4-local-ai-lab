# CDNA in the cloud: verifying on MI300X without owning one

**Status:** plan, 30 Nov 2026. Sam is an AMD AI Developer Program member; credits not yet requested.

## Why

Every published result here is on RDNA4 (R9700, gfx1201). The Inkling model card says it plainly: "other hardware (including CDNA) was not tested here". Enterprises buy CDNA (MI300X, MI325X, MI355X). Running the same scripts on a cloud MI300X turns "verified on a home rig" into "verified on the hardware data centres run", with the same method.

**Prior work, checked 30 Nov:** Seekr already published [Inkling 2 Mini FP8 for MI300X](https://huggingface.co/seekr-org/Inkling-2-Mini-FP8-ROCm) (24 Nov): an FP8 conversion served with their own vLLM build on one MI300X, with speed numbers, a 2.41% weight reconstruction error, and small checks (19 of 20 GSM8K examples). What is not published, as far as a Hub search shows: **the llama.cpp GGUFs on CDNA, checked against a full-precision reference by KL divergence.** That is the gap this session fills, and Seekr's numbers are the comparison point (cite them, do not re-run their claims as ours).

Buying is the wrong move: MI300-class cards are OAM server modules that need their own server, and this lab's [Finding 03](../../findings/03-power-and-cost.md) already shows renting beats owning for occasional use.

## Access and budget

1. **Free first:** AMD AI Developer Program portal → Member Perks → Request Cloud Credits ([how to claim](https://www.amd.com/en/developer/resources/technical-articles/2026/how-to-claim-amd-cloud-credits.html)). Approval takes 2 to 3 business days. **Credits expire 30 days after activation**, so activate only when the pre-flight list below is done.
2. **Then by the hour:** AMD Developer Cloud lists 1x MI300X at US$2.59 per hour and 8x at US$20.72 ([pricing](https://docs.digitalocean.com/products/amd/details/pricing/), last verified by the provider in June 2025; check before paying).

Target: everything below in about 4 hours of one MI300X. At list price that is roughly US$10 to US$15.

## Pre-flight (at home, before activating credits)

Paid time is for measuring, not building.

- [ ] **Build the image at home for gfx942** (no GPU needed to compile): `ARCH=gfx942 REF=46eb1742d ./bench-kit/scripts/inkling-mini.sh build`. Same llama.cpp commit as the published run, so only the hardware changes.
- [ ] **Push it to a private registry** (for example GitHub Container Registry, private) so the cloud machine pulls it in minutes instead of building for 30 to 45.
- [ ] **CPU reference logits:** the KLD runs need the same CPU BF16 reference as the published results (`b8f0fcf6…cb797f97`). Check its size on the rig; upload it to a **private** Hugging Face dataset so the cloud machine can download it and check the sha256. Recomputing it in the cloud would waste paid hours.
- [ ] **Models:** the published Q8_0 and Q4_K_M come straight from Hugging Face in the cloud (`hf download askthesultans/Inkling-2-Mini-GGUF`). The BF16 GGUF (48.6 GiB) is needed for the backend-only row: upload it privately too, or convert it in the cloud from Thinking Machines' release (about 20 minutes of paid time; decide by upload speed).
- [ ] **A single script** for the whole session, tested at home on gfx1201 with `HIP=0`, that runs the steps below in order, logs everything, and copies results off the machine at the end.
- [ ] **Guesses written down** in this file (below) before the session.

## The session, in order of value

| # | Run | Why | Time |
|---|---|---|---|
| 0 | Provenance: `rocminfo`, `rocm-smi`, ROCm and driver versions, CPU, RAM, the image digest | The record that makes the rest citable | 5 min |
| 1 | **KLD against the CPU reference:** BF16, Q8_0, Q4_K_M, 20 chunks, one GPU (`HIP=0`, `-sm none`) | Does the looped model compute correctly on CDNA? The BF16 row is the backend-only number to compare with RDNA4's 0.0026 | 1 h |
| 2 | Perplexity, full wikitext-2, Q8_0 and Q4_K_M | Same numbers as the model card, on CDNA | 45 min |
| 3 | Speed A-B-A with `llama-bench`: pp512, pp2048, tg128, Q8_0 then Q4_K_M then Q8_0 | First R9700 against MI300X numbers on the same file and engine commit | 45 min |
| 4 | Repeatability: the same greedy prompt 20 times with prompt caching on and off | Does the prompt-cache finding seen on RDNA4 happen on CDNA too? | 30 min |
| 5 | Spare time only: DeepSeek V4.1 Flash at a higher quant than the rig can hold (192 GB HBM on one card) | Context for the IQ1_M runs at home | rest |

One MI300X holds BF16 Inkling on a single card, so the multi-GPU split trap does not apply. That is useful in itself: it separates the model's correctness from the split.

## Guesses (to fill in before the session)

| Run | Guess |
|---|---|
| 1, BF16 vs CPU | |
| 1, Q4_K_M same top token | |
| 3, tg128 Q8_0, MI300X vs R9700 | |
| 4, prompt cache changes output on CDNA | |

## After the session

- **Destroy the machine** as soon as results are copied off. Nothing secret goes on it; a Hugging Face token, if needed for the private uploads, is read-only and revoked afterwards.
- Write-up in `data/`, the model card's "Tested on" line updated, and the dataset on Hugging Face extended with CDNA rows.
- If the AMD Community or AMD's developer team would find it useful: a post with the numbers (no repo links on AMD Community).

## Later: Amazon Ergo on 8x MI300X

A separate, paid session once the 1x MI300X session above has proven the scripts. Ergo (Amazon, 1 Dec 2026) is 1.1T parameters with 55B active, 64 layers (1 dense, 63 mixture-of-experts with 256 experts and 8 active plus one shared), sliding-window attention on 3 of every 4 layers, 1M context, text only, reasoning always on.

- **Fit:** the MXFP4 release is 626 GB, so it needs 8x MI300X (about 1.5 TB). MI300X has no native FP4, so MXFP4 will be unpacked at load or computed in higher precision: part of the question.
- **Questions:** does Ergo load on ROCm with vLLM or SGLang; speed at 1 and 8 users; a short correctness check against the MXFP8 or BF16 release on the same machine if time allows.
- **Licence first:** the Ergo Open-Weights License is custom (internal use free; model-as-a-service above US$20M revenue needs an agreement with Amazon; Amazon's acceptable use policy applies; reconstructing training data prohibited). Read it in full before running; publish measurements only, no quants, until it is clear the lab's rule allows it.
- **Source only from `Amazon-FMR`.** Copies appeared within a day (uncensored, abliterated, re-uploads, a GGUF repo with zero downloads).
- **Cost:** about US$21 an hour for 8x MI300X at list price; plan for 2 to 3 hours including download of 626 GB inside the cloud.

## Sources

- [AMD: how to claim cloud credits](https://www.amd.com/en/developer/resources/technical-articles/2026/how-to-claim-amd-cloud-credits.html)
- [AMD Developer Cloud](https://amd.com/developercloud) and [pricing](https://docs.digitalocean.com/products/amd/details/pricing/)
- [Inkling 2 Mini on ROCm (this lab)](../../data/2026-11-21-inkling-2-mini-rocm.md)
- Ergo: [TechCrunch](https://techcrunch.com/2026/12/01/amazon-releases-its-first-open-weight-model-ergo-to-protect-enterprise-exhaust/), [Flavio Copes, Amazon Ergo explained](https://flaviocopes.com/amazon-ergo/) (architecture, licence terms, repository sizes)
