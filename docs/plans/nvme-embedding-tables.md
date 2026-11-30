# Big lookup tables on NVMe instead of RAM: a plan over several weeks

**Status:** plan, 30 Nov 2026. Nothing run yet. Solo project, evenings and weekends.

## Why

Some new models carry a huge lookup table next to the usual weights: DeepSeek's Engram tables, and Qwen's per-layer embedding (PLE) tables. Each token reads only a few rows, but the whole table has to be reachable. This rig already runs one: **Qwen3.8-Flash-Next 177B has a 51.2B-parameter `per_layer_token_embd` table (IQ4_NL, about 26.8 GiB)**, which llama.cpp memory-maps into system RAM ([first run](../../data/2026-10-23-qwen38-flash-next-first-run.md)).

NVIDIA's Hyperflare (Apache-2.0, NVIDIA GPUs only) serves exactly these two kinds of table, "DeepSeek Engram and Qwen PLE", from NVMe: `O_DIRECT` reads through `io_uring`, a small RAM row cache (1 GiB by default), prefetch, and only the needed rows sent to the GPU ([repo](https://github.com/NVIDIA/hyperflare-inference), read at `0a8c20f`: `docs/model-preparation.md`, `docs/cli-design.md`, `docs/runtime-core-design.md`, `docs/container.md`). That part runs on the CPU, so the idea is not tied to NVIDIA.

Since the rig went from 96 GB to 64 GB of VRAM, system RAM matters more. 27 GiB of RAM given back is room for experts, cache or a bigger model.

**The question:** can the table live on NVMe with little loss of speed on this rig, first with llama.cpp as it is, then with a row cache built for the job?

## Rules

- The lab method: guess written first, A-B-A, one change at a time, raw data kept.
- **Correctness gate:** a table served from disk must give exactly the same output as the table in RAM (`squeeze check` with the cache off: 20/20 identical, and identical logits on a perplexity run). A faster but different result is a failure.
- Every run records: llama.cpp commit, GGUF sha256, NVMe model and filesystem, memory limit, page cache state (dropped or warm).

## Phase 1: measure llama.cpp as it is (week 1, no code)

**A:** today's setup, the table in RAM. **B:** the same run in a container with a memory limit low enough that the table cannot stay cached, so llama.cpp's memory map has to read it from NVMe. **A** again.

- Memory limit: `docker run --memory=<limit>`. Start at total minus 20 GiB and step down. Check the page cache really is limited (`cat /sys/fs/cgroup/memory.stat` inside the container).
- Record: pp512, pp2048, tg128 (as in the other runs), major page faults (`/proc/vmstat` `pgmajfault` before and after), NVMe read MB/s (`iostat -x 5`), and how full the page cache is.
- Cold and warm: drop caches before the first run of each case (`sync; echo 3 > /proc/sys/vm/drop_caches` on the host), and also report the second run.

**Guess (30 Nov, written before any run):** generation slows only a little once the hot rows are cached, but prompt reading slows a lot, because every 4 KB page fault fetches far more than one small row, and a long prompt touches many rows the first time.

**Done when:** a table of speed and faults for RAM against NVMe, cold and warm, at three memory limits.

## Phase 2: understand the access pattern (week 2)

- Read how llama.cpp looks up `per_layer_token_embd` for this model (the get-rows step on the CPU) and work out the size of one row in bytes at IQ4_NL.
- Log the row indices a real prompt set touches (a debug print or a small patch, only in a lab build). From that log, without the model: rows per token, how often rows repeat, and the hit rate of an LRU cache at 256 MiB, 1 GiB and 4 GiB.
- Compare with the page-fault count from phase 1: how many bytes did the memory map read per useful byte?

**Done when:** a short note with row size, reuse, the cache curve and the read amplification. It decides whether phase 3 is worth building.

## Phase 3: a row cache for llama.cpp (weeks 3 to 5)

Only if phase 2 shows a real gap between what is read and what is needed.

- A lab-build option that loads the table without the memory map: rows read with `O_DIRECT` (through `io_uring` if simple enough, plain `pread` first), kept in an LRU cache of a set size, with the rest of llama.cpp unchanged.
- **Correctness first:** identical output to the RAM path (the gate above) before any speed number counts.
- Then A-B-A against both the RAM path and the memory-mapped NVMe path from phase 1.
- Note: inside Docker, `io_uring` may be blocked by the default seccomp policy (Hyperflare's `docs/container.md` ships a policy that allows it).

**Done when:** correct output, and a speed table for RAM, memory map from NVMe, and row cache from NVMe.

## Phase 4: write it up and share it (week 6)

- Write-up in `data/` with the usual sections, the guesses scored, and raw data.
- If the row cache helps: open a llama.cpp discussion with the numbers. Per llama.cpp's contributing rules, the post is written by Sam, any code in a pull request is code he can explain line by line, and AI help is disclosed.
- AMD Community and X posts: no repo links on AMD Community.

## Later, optional: Hyperflare on ROCm, a feasibility study

Not a port. A read-through that lists which parts are NVIDIA-specific (FlashInfer and b12x kernels, CUDA graph capture in Ignition, CUDA driver calls in the Helios runtime) and which are not (scheduling, cache ownership, the table server, signing), with a rough size for each. It tells us whether a ROCm port of any piece is a project for one person. The table server is the most likely candidate.

## Sources

- [NVIDIA Hyperflare](https://github.com/NVIDIA/hyperflare-inference) (read at commit `0a8c20f`, 29 Nov 2026): `docs/model-preparation.md` (disk tables and the 1 GiB default row cache), `docs/cli-design.md` (`--embedding-table-storage disk|ram`, `--embedding-table-cache-size`), `docs/runtime-core-design.md` (`O_DIRECT` with `io_uring`), `docs/container.md` (seccomp and `io_uring`)
- Lab data: [Qwen3.8 first run](../../data/2026-10-23-qwen38-flash-next-first-run.md), [system RAM sweep](../../data/2026-10-31-qwen38-system-ram-sweep.md)
