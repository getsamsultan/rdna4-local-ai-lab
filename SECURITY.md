# Security

This repository and the models published from it on Hugging Face ([askthesultans](https://huggingface.co/askthesultans)) are maintained by Sam Sultan. This page says what is done to keep them safe, how you can check for yourself, and how to report a problem.

## What is published here

- **Text, data and readable scripts only:** write-ups, CSV results, shell scripts and standard-library Python. No compiled programs, no installers, no pickle files.
- **Models (on Hugging Face):** GGUF quants of unmodified, permissively licensed releases. Weights whose behaviour was deliberately changed (abliteration, fine-tunes, merges) are not published.

## How the models are made

1. Downloaded from the original publisher's own Hugging Face repository, never from a third-party re-upload.
2. Converted to GGUF with llama.cpp's own `convert_hf_to_gguf.py` at a recorded commit, then quantised with `llama-quantize`. The chat template comes from the publisher's files through that converter and is not edited.
3. Checked against a full-precision reference (KL divergence on CPU) before upload, with the numbers published.
4. sha256 of every file published in the model card. Files are not changed after upload; any change would appear in the repository's commit history with a new hash.

## Check for yourself

Do not take this page's word for it.

1. **Compare the hash** of the file you downloaded with the one in the model card:
   ```bash
   sha256sum inkling-2-mini-q4_k_m.gguf          # Linux, macOS
   Get-FileHash inkling-2-mini-q4_k_m.gguf        # Windows PowerShell
   ```
2. **Scan it with [GGUF Radar](https://github.com/Root0ne/gguf-radar)** (MIT), which looks for hidden programs after the last tensor and for poisoned chat templates, without running the model. Install it from PyPI or the original repository, not from copies that ship executables:
   ```bash
   pip install gguf-radar
   gguf-radar scan askthesultans/Inkling-2-Mini-GGUF
   gguf-radar compare-template inkling-2-mini-q4_k_m.gguf --base thinkingmachines/Inkling-2-Mini
   ```
3. **Run any model you did not make yourself in isolation,** and give a local agent only the files, tools and network access it needs. A poisoned chat template is most dangerous when the agent has a shell.

## Measures on this repository

- GitHub secret scanning and push protection are on.
- Changes go through pull requests on branches; Sam reviews and merges.

## Report a problem

If you find something wrong with a file, a script or a model (a hash that does not match, a scan result, anything suspicious), please report it privately through GitHub's **Report a vulnerability** button on the Security tab of this repository. For a non-sensitive problem, open an issue.

## Background

In November 2026, scans of public Hugging Face repositories found five malicious GGUF repositories (2,428 downloads combined, as reported), using poisoned chat templates and a Windows trojan appended after the last tensor. Hugging Face disabled them. See [Five poisoned GGUF models (DEV Community)](https://dev.to/gabrielanhaia/five-poisoned-gguf-models-a-trojan-after-the-last-tensor-orders-in-the-chat-template-1a93), [Splunk: GGUF templates at scale](https://www.splunk.com/en_us/blog/security/gguf-llm-security-inference-time-poisoning-templates.html) and [Pillar Security: chat template backdoors](https://www.pillar.security/blog/llm-backdoors-at-the-inference-level-the-threat-of-poisoned-templates).
