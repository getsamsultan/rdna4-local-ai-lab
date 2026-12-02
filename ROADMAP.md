# Roadmap

Why this exists: to stand in the shoes of the people deciding whether to run AI on their own hardware — build it, break it, measure it, and report what's true.

## Done

### Phase 1 — Build and bring-up
- [x] Built a 3× Radeon AI PRO R9700 workstation (96 GB VRAM) on a consumer B850 board
- [x] Got the ODS local AI stack (originally built for Strix Halo) running on discrete RDNA4 — the installer had picked the CPU's integrated GPU target (gfx1036); fixed to gfx1201, plus device-detection and GPU-visibility fixes
- [x] Verified which binary actually serves requests (hash match, process path, Dockerfile)

### Phase 2 — Baseline and topology · 2026-10-07
- [x] Mapped real PCIe links at the upstream switch ports (5.0 x8 / 5.0 x8 / 4.0 x4 chipset)
- [x] Built an isolated benchmark image from the stack's own build stage, leaving the production stack untouched
- [x] ROCm 7.2 baseline: chipset slot −12% generation; layer split −7% writing / +50% reading; ~1 ms hand-off independent of link width → [Finding 01](findings/01-pcie-topology-and-layer-split.md)

### Phase 3 — Method and tooling · 2026-10-11
- [x] Benchmark runbook and scripts: provenance capture, sysfs GPU logger, benchmark matrix, safe stop/restore of services → [bench-kit](bench-kit/)
- [x] Power-monitoring design: wall meter → smart plug → Pi historian → ESP32 meter-LED reader → Modbus

### Phase 4 — Power, cost and a 61% fix · 2026-10-17 → 18
- [x] Wall meter installed; idle, generation and prompt-reading power measured for an 80B model on three cards
- [x] Cost per million tokens, local vs rented vs a frontier-lab small model, including hardware payback → [Finding 03](findings/03-power-and-cost.md)
- [x] Found a 2.6× gap between benchmark and real serving; bisected it across nine hypotheses to `HSA_ENABLE_SDMA=0`; fixed (21.0 → 54.3 t/s) → [Finding 02](findings/02-hsa-enable-sdma.md)
- [x] Reported upstream: [Osmantic/ODS #7786](https://github.com/Osmantic/ODS/issues/7786) and [#7787](https://github.com/Osmantic/ODS/issues/7787). The maintainer showed the SDMA setting came from my local config, not ODS; corrected after checking the full ODS history
- [x] Update to current ODS `main`: done (v3.0.0), but superseded; see Phase 7

### Phase 5 — How many cards does the 80B need? · 2026-10-20
- [x] Two vs three cards, A–B–A order: two CPU-lane cards 57.3 t/s vs 54.6 / 54.1 on three (+5%)
- [x] 128K context on two cards: four attempts, all ~1 GB short → three cards for long context ([data](data/2026-10-20-80b-two-vs-three-cards.md))

### Phase 6 — A 177B preview of Qwen4 on 96 GB · 2026-10-23
- [x] Qwen3.8-Flash-Next UD-Q3_K_XL (83.8 GiB) loads on three cards with build 11804: 57.7 GiB on GPUs, 27.5 GiB n-gram table in system RAM
- [x] First numbers: 1,251 t/s prompt, 36 t/s generation; two cards 4% faster (A–B–A) ([data](data/2026-10-23-qwen38-flash-next-first-run.md))
- [x] Blind eval vs the 80B: 177B wins on quality (27–28 vs 18–23 of 30), 80B ~3.7× faster → [Finding 04](findings/04-qwen38-vs-80b-blind-eval.md)
- [x] Experts in system RAM (`--n-cpu-moe` 0/6/12/24, A–B–A): −13/−21/−31% generation for 6.7/12.9/25.4 GiB VRAM freed; SMT threads halve generation; op offload +25% prompt ([data](data/2026-10-31-qwen38-system-ram-sweep.md)) · 2026-10-31
- [x] **ROCm vs Vulkan** (Qwen3.8, 2 cards, same commit, A–B–A–B ×2): Vulkan +4.3% generation, ROCm +23% prompt (pp2048), pp512 ~tie ([data](data/2026-10-31-rocm-vs-vulkan.md)) · 2026-10-31
- [ ] Why generation is slower than the 80B; context limit on two cards; MTP speculative decoding

### Phase 7 — Engine and stack · 2026-10-24 → 25
- [x] Same 80B, same cards: engine image b8763 / ROCm 7.2.0 → b11804 / ROCm 7.2.1 = **+13–19%** (51.8–54.5 → 61.8 t/s, A–B–A) ([data](data/2026-10-25-engine-upgrade-aba.md))
- [x] Upgraded the third-party stack to its v3.0.0; it pins AMD to an older engine (b9014) that can't load Qwen3.8 and rejects engine overrides by design. Decision: **leave it and build my own minimal, offline-first ROCm stack** ([upgrade notes](docs/ods-upgrade-rdna4.md))
- [x] **ROCm 7.2.1 vs 10.1.0**, same llama.cpp build: no difference on the 80B; Qwen3.8 2.7–3.9% slower on 10.1 ([data](data/2026-10-25-rocm-7.2.1-vs-10.1.md))
- [x] Find why the old engine dropped from 54.7 to 51.8 t/s: **the monitoring agent as started at boot costs ~5% of generation, a restart fixes it.** Reproduced 31 Oct on build 11804 (61.86 → 65.27 → 65.34). Not about uptime (slow after 43 min). Which plugin: next ([data](data/2026-10-31-netdata-aba.md))
- [ ] Which Netdata plugin costs the 5%: plugins off one at a time, live `pidstat` during a slow run, boot test ([plan](data/2026-10-31-netdata-aba.md#next))

## Next

- [ ] **What does system RAM do for us?** (Sunday 1 Nov) Before spending on a Threadripper Pro / 8-channel board: on Qwen3.8 177B (GPUs 0,1), move experts from VRAM to system RAM step by step with `--n-cpu-moe` (0 → 6 → 12 → 24 → 0 again) and plot generation and prompt speed against GB in RAM. Record the host's measured memory bandwidth and free RAM alongside. **Decision rule:** if speed collapses as experts move to RAM, memory bandwidth is the bottleneck and more channels would pay; if it barely moves, don't buy.
- [ ] **ROCm vs Vulkan, part 2:** the 80B Q6 on 3× R9700, and Vulkan with experts in RAM (Qwen3.8 on 2 cards is [done](data/2026-10-31-rocm-vs-vulkan.md))
- [ ] **Blind eval round 2** (Sunday 1 Nov): more executable checks, style stripping, length-matched scoring, a human blind pass, split reporting → [design](eval/README.md#round-2-design-planned-from-community-feedback-on-round-1). Added 25 Nov from [Eugene Yan's review of public evals](https://eugeneyan.com/writing/public-evals): negative controls for the judges, pass^3 on the executed prompts, and a prompt-rubric audit (done; five rubric clarifications). The round 2 write-up credits him

- [ ] **Re-test the 35B through the stack** after the SDMA fix (earlier ~45 t/s vs 75 t/s benchmark — likely the same cause)
- [ ] **Physical slot swap** to confirm the chipset-slot result is the slot, not the card
- [x] **ROCm 10 side-by-side**: 80B no difference; Qwen3.8 −2.7% generation, −3.9% prompt on 10.1 (A–B–A–B after warm-up). Staying on 7.2.1 for serving
- [ ] **Multi-user serving** — how batching changes cost per token
- [ ] **What does "local" send out?** Audit outbound traffic from the stack's containers. Extend it into a reusable **egress audit**: capture every outbound connection and DNS lookup during a normal workday, and report how much of what leaves is sensitive. "Stateless" requests still carry their content, so minimising and redacting what's sent matters more than whether the far end keeps state
- [ ] **Routing eval (hybrid local + frontier):** run the same blind eval on a local model and a frontier model, and measure which tasks the local model handles as well. The output is a measured "local share" per task type, not a slogan, plus what the remaining frontier calls would expose
- [ ] **PSU telemetry** — read the AX1600i (if Linux can see it) to measure power-supply losses, wall vs DC
- [ ] **Apartment energy monitoring** — ESP32 on the meter's pulse LED, Pi historian, Grafana: a mini EPMS
- [ ] **OT security lab** — expose that data over Modbus and show what an unauthenticated industrial protocol looks like on the wire
- [ ] **Cross-rig comparison** with another builder's server-class setup

## Later (after the Lemonade challenge entry and eval round 2)

### Inference engineering projects, adapted to this AMD lab

From a widely shared list of 12 "inference infrastructure" projects, rewritten for ROCm and a home lab. Not doing: multi-node H100/L40 disaggregation over InfiniBand and cloud spot-GPU autoscaling (hardware and budget this lab does not have; simulated instead inside the security track below).

- [ ] **Custom kernel:** a fused RMSNorm or attention kernel in Triton on RDNA4, profiled with ROCm's profilers against PyTorch (roofline, memory bandwidth)
- [x] **Spilling to RAM and NVMe:** MoE experts in system RAM measured (`-ncmoe` sweep) and a 748B model running with SSD offload; next, the KV cache itself
- [ ] **Grammar-constrained decoding:** guaranteed-valid JSON tool calls with llama.cpp grammars, measured for speed and failure rate
- [ ] **MoE across GPUs:** expert placement and load across the three cards (builds on the Inkling split finding)
- [x] **Quantisation with proven cost:** KL divergence against a full-precision reference for Ripple-65B and Inkling 2 Mini; next, imatrix and very low-bit quants
- [ ] **Speculative decoding:** a draft or MTP model, speedup measured A-B-A, output identity checked with `squeeze check`
- [ ] **Semantic cache and complexity router:** built with the security requirements first (see below)
- [ ] **Edge fallback:** a small model on a laptop or in the browser when the rig is down
- [x] **Public benchmarks:** this lab; next, Pareto curves (cost vs time to first token vs throughput) for llama.cpp, Lemonade and vLLM on ROCm

### CDNA in the cloud (MI300X)

Verify the published models on the hardware enterprises run, with the same scripts, on AMD Developer Cloud credits (Sam is an AMD AI Developer Program member) → [plan](docs/plans/cdna-cloud-runs.md)

- [ ] Pre-flight at home: gfx942 image built and pushed privately, CPU reference logits uploaded privately, one session script tested, guesses written
- [ ] Request credits, then one session of about 4 hours: provenance, KLD, perplexity, speed A-B-A, repeatability
- [ ] Write-up; model card and Hugging Face dataset extended with CDNA rows
- [ ] **Amazon Ergo on 8x MI300X (later, paid):** Amazon's first open-weights model (1 Dec 2026): 1.1T parameters, 55B active, 1M context, from `Amazon-FMR` on Hugging Face. The MXFP4 release (626 GB) fits 8x MI300X (about 1.5 TB of memory; about US$21 an hour at list price), never the home rig. Questions: does it run on ROCm with vLLM or SGLang at all (Amazon tuned it for Trainium), and at what speed and correctness. Before running: (1) read the Ergo Open-Weights License (custom, not MIT or Apache: a separate agreement above US$20M revenue for model-as-a-service, plus Amazon's acceptable use policy), so no quants are published under the lab's permissive-only rule until it is checked; (2) use only `Amazon-FMR`'s own repositories. Within a day of release the Hub had uncensored, abliterated and re-uploaded copies; scan anything else with GGUF Radar. Watch for a smaller Ergo that fits the rig

### Architecture research

What open models are changing (sparse attention, linear-attention hybrids, looped layers, conditional memory in RAM, FP4 releases) and which questions are worth measuring on this rig → [architecture map](docs/architecture-map.md)

- [ ] **Sparse attention on ROCm, full scale:** DeepSeek V4-Flash first (mature llama.cpp support), then GLM-5.3-Flash (support merged 30 Sep 2026, checked upstream only on a tiny model). KLD against a CPU reference, guess written first
- [ ] **Prompt cache and recurrent state:** repeat the prompt-cache null tests on Qwen3-Coder-Next 80B (Gated DeltaNet hybrid, already on the rig)
- [ ] **One placement study for every new layout:** loops, recurrent plus KV, n-gram tables in RAM
- [ ] **FP4-native experts:** is a 4-bit GGUF of DeepSeek V4-Flash close to lossless, and how fast are 4-bit kernels on gfx1201
- [ ] Watch: GigaChat 4's 37B-A4B sibling (fits one card if it ships)

### My own engine

- [ ] **Report the Inkling weight-split rule to llama.cpp** (written by me, per their AI policy), separate from #32718; then offer ROCm results on #32718's patch
- [ ] **A teaching inference engine for RDNA4:** written from scratch in C++ and HIP, Qwen3 dense on one R9700, measured against llama.cpp on the same GGUF at every step. Milestones M0 (GGUF reader and tokenizer) to M5 (Q8_0) teach how an engine works; M6 to M8 make outputs repeatable by design, harden the server and check provenance at load, the start of an engine you can audit → [design](docs/teaching-engine.md)

### Ways of working

- [x] **Rules for AI coding agents** in [CLAUDE.md](CLAUDE.md), adopted 27 Nov: work on branches and open a PR, never push to `main` or merge (Sam merges); no Claude attribution in commits or PRs; no em dashes; no secrets.
- [ ] **Enforce them on GitHub, not just in the file:** branch protection on `main` (PR required, no force push, no deletion) and a check that rejects commits not authored by Sam. A rules file is advice to the agent; only the platform enforces. Lesson from 26 Nov: the commit that first proposed these rules was itself authored as Claude.
- [ ] **Nightly mirror backups** of every repo (`git clone --mirror`) to the 8 TB drive, plus one offsite copy. GitHub's 90-day restore for deleted repos is a safety net, not a backup.

### Lessons for Enact Cyber (from the Songe and OpenAPPA plans)

- **Assess an AI tool before it is installed:** run it isolated, capture what it sends out, check that undo and uninstall leave nothing behind (including services that start at login). The Songe plan is the template.
- **Judge a guardrail on four numbers, not one:** attacks blocked, tasks still completed, ordinary actions wrongly blocked, and added delay. Vendors usually quote only the first. The OpenAPPA plan is the template.
- **Read install scripts before running them**, instead of piping them into a shell.

### Agentic security track

The same 12 layers plus one new one (13: agents that learn from their own conversations), asked a different question: what can an attacker do at each one once the model acts as an agent, and how do we close it. → [docs/agentic-security-projects.md](docs/agentic-security-projects.md)

- [ ] **Test Songe on AMD.** [Songe](https://github.com/sous-labs/songe) (Apache-2.0) trains a LoRA adapter on a local model from the agent's own conversations. Its README lists AMD training and llama.cpp as supported but not tested end to end. Run it on the R9700s with llama.cpp, guess written first, and report on its testing board (issue #15). Doubles as the setup for project 13
- [ ] **Test OpenAPPA in front of local models.** [OpenAPPA](https://github.com/archestra-ai/OpenAPPA) (MIT, preview): deterministic information-flow checks on every tool call. Its published results are with frontier agents; measure it with local open-weight models as the first step of project 4 → [test plan](docs/test-plans/openappa-local-models.md)

## Learning

Full exercise-by-exercise plan with rubrics: [CERTIFICATION.md](CERTIFICATION.md)

- [ ] **AMD ROCm Certified: Associate** (ROCm fundamentals, HIP programming, single-GPU optimisation) · target: Oct 2026
    - Module 1 quiz (HIP basics, ROCm tools, CPU vs GPU): 8/11 on first attempt
    - [x] Module 2 quiz, passed 25 Oct 2026 (Instinct generations, memory hierarchy, MFMA, CDNA vs RDNA, MI300X topology). Revisit: MFMA, the MI300X hierarchy (package → XCD → CU → SIMD), host vs GPU-to-GPU links
- [ ] **Professional** (multi-GPU inference, vLLM/SGLang serving, multi-node) · when released
- [ ] **Expert** (capstone: multi-GPU optimisation, MLOps, fleet management) · when released
