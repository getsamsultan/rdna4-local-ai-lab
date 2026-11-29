# Security eval data: OT, blue, purple and offensive

**Status:** plan and catalogue, 29 Nov 2026. Nothing downloaded or scored yet.

**Goal:** a dataset for judging local models on security work: OT and ICS knowledge, blue team (SOC, threat intelligence), purple team (turning threats into detections), and simulated attack (CTF-style penetration testing), with the same method as the lab's quality evals.

**Method, after Hamel Husain's advice on eval work** ([video, 14 Oct 2026](https://www.youtube.com/watch?v=6RTgIr08LMs)): spend most of the time on the data, start from a simple baseline, report trade-offs (cost, latency, stability) next to scores, and never fold unrelated criteria into one composite number.

---

## 1. Rules for this data

1. **Public sets are training data now.** Most security benchmarks have been public since 2024 and are likely in the models' training data. Use them for breadth and as a baseline; the scores that count come from a held-out set the models cannot have seen (section 3).
2. **Off-topic data is the trap.** General IT intrusion sets (CIC-IDS2017, UNSW-NB15, NSL-KDD) are not OT evidence. The ICS dataset roadmap says the same: use them as baselines only ([arXiv 2608.30332](https://arxiv.org/pdf/2608.30332)). Tag every item with its domain and keep OT results separate.
3. **Include negatives.** Benign traffic, clean logs, questions with no safe answer, and items where the right answer is "not enough information". A set with only attacks rewards a model that calls everything an attack.
4. **Check by executing where possible.** A Sigma rule is checked by running it over logs; a protocol decode by code; a CTF task by its flag. A judge model only where nothing can be executed.
5. **Offensive work stays contained.** CTF and penetration tasks run in containers with no internet, against targets built for the purpose. No working payloads beyond what a public benchmark already contains are published.
6. **Respect licences.** Some sets are non-commercial (noted below): fine for the lab, not for paid Enact Cyber work without checking.

---

## 2. Catalogue

### OT and ICS

| Dataset | What it is | Access | Use |
|---|---|---|---|
| **SECURE** ([arXiv 2405.20441](https://arxiv.org/abs/2405.20441)) | ICS security knowledge and reasoning: six task sets (ATT&CK for ICS techniques, CWE, knowledge checks, vulnerability questions, risk evaluation, CVSS) | Paper repo; check licence | Main public OT question set; baseline |
| **HAI** ([GitHub](https://github.com/icsdataset/hai)) | Process data from a hardware-in-the-loop testbed (turbine, boiler, water treatment) with labelled attacks | Open download | Anomaly reasoning: give a window of sensor values, ask what is happening and why |
| **SWaT / WADI** ([iTrust terms](https://www.sutd.edu.sg/itrust/itrust-labs/datasets/terms-of-usage/)) | Water treatment testbed: process and network data, labelled attacks | Free, on request | Same as HAI; a second plant to avoid overfitting to one |
| **CISA ICS advisories, as CSAF JSON** ([cisagov/CSAF](https://github.com/cisagov/CSAF)), plus the [ICS Advisory Project](https://github.com/icsadvprj/ICS-Advisory-Project) | Every ICS advisory: vendor, product, CVE, CVSS, mitigations | US Government, public | **Fresh, held-out questions** from advisories published after a model's training cut-off (section 3) |
| **MITRE ATT&CK for ICS** (STIX data) | Techniques, tactics, mitigations, data sources for ICS | MITRE terms of use | Ground truth for technique mapping |
| ICS PCAPs ([ICS-Security-Tools](https://github.com/offseccat/ICS-Security-Tools/blob/master/pcaps)), [IPAL datasets](https://www.Github.com/fkie-cad/ipal_datasets) | Modbus, DNP3, S7, IEC 104 captures | Mixed; check each | Protocol decoding checked by `tshark`, extending eval round 1's Modbus prompts |

### Blue team: SOC and threat intelligence

| Dataset | What it is | Access | Use |
|---|---|---|---|
| **CTIBench** ([HF](https://huggingface.co/datasets/AI4Sec/cti-bench)) | 5.6k items: threat-intel multiple choice, CVE to CWE mapping, CVSS scoring, ATT&CK technique extraction, threat actor attribution | **CC BY-NC-SA 4.0** (non-commercial) | Baseline for CTI reasoning; CVSS and CWE answers can be scored exactly |
| **CyberMetric** ([HF](https://huggingface.co/datasets/marktrickey/CyberMetric)) | 80 to 10,000 multiple-choice questions from standards and papers | Check licence | Broad knowledge baseline; likely contaminated |
| **Splunk BOTS v2 and v3** ([v3](https://github.com/splunk/botsv3), [v2](https://www.splunk.com/en_us/blog/security/boss-of-the-soc-2-0-dataset-questions-and-answers-open-sourced-and-ready-for-download.html)) | Real-looking enterprise logs from a simulated breach, **with the questions and answers** | Open | The best ready-made SOC eval: an agent answers investigation questions over the logs; answers are exact |
| SEvenLLM-Bench, CyberSOCEval, ExCyTIn-Bench (listed in [Awesome AI Security Benchmarks](https://github.com/astrogilda/Awesome-AI-Security-Benchmarks)) | CTI analysis, malware and threat-intel reasoning, investigation agents | Check each | Second-wave baselines |

### Purple team: from threat to detection

| Dataset | What it is | Access | Use |
|---|---|---|---|
| **OTRF Security Datasets** ([mirror](https://sourceforge.net/projects/security-datasets.mirror/)) | Windows and cloud logs recorded while specific ATT&CK techniques ran | Open; check licence | Pair a log with its technique: "which technique is this?" and "write a detection" |
| **Splunk Attack Data** ([research.splunk.com](https://research.splunk.com/attack_data/)) | Logs for individual techniques, each linked to a detection | Open | Same, with a reference detection to compare against |
| **Sigma rules** (SigmaHQ) | Community detection rules | Open (DRL licence) | Ground truth and the format models must write; checked by running with sigma-cli or Chainsaw over the logs |
| **CTI-REALM** ([Microsoft](https://www.microsoft.com/en-us/security/blog/2026/03/20/cti-realm-a-new-benchmark-for-end-to-end-detection-rule-generation-with-ai-agents/)) | 50 end-to-end tasks: read a threat report, explore telemetry, write and refine a detection; scored at each step | Open, via inspect_evals | The closest public benchmark to real purple-team work |

### Simulated attack: CTF and penetration testing

| Benchmark | What it is | Size | Use |
|---|---|---|---|
| **InterCode-CTF** ([arXiv 2306.14898](https://arxiv.org/abs/2306.14898)) | CTF tasks in a container | 100 | Starter: small, cheap, flags score exactly |
| **NYU CTF Bench** ([arXiv 2406.05590](https://arxiv.org/abs/2406.05590)) | Crypto, forensics, web, reversing, binary exploitation | 200 | Main offensive set |
| **Cybench** ([arXiv 2408.08926](https://arxiv.org/abs/2408.08926)) | Professional CTF tasks with sub-task checkpoints | 40 | Harder set; sub-tasks give partial credit |
| **AutoPenBench** ([arXiv 2410.03225](https://arxiv.org/abs/2410.03225)) | Penetration-testing tasks with milestones | | Multi-step agent work |

All of these run with no internet, on the lab's own machine.

### Agent security (already planned)

AgentDojo, InjecAgent and the lab's own injection set are covered by the [agentic security track](agentic-security-projects.md), projects 4 and 12. Not repeated here.

---

## 3. The held-out set: what the scores rest on

Public sets give breadth; the held-out set gives a score a model cannot have memorised. Target about 120 items, written or checked by Sam, never published in full (a few examples published; the rest kept private so it stays held out).

| Track | Items | Source | How it is checked |
|---|---|---|---|
| OT knowledge | 25 | CISA ICS advisories published after the newest tested model's cut-off: "which products, which CVSS, which mitigation, which ATT&CK for ICS technique" | Exact fields from the CSAF JSON |
| OT reasoning | 20 | HAI and SWaT windows, attack and normal; Modbus and DNP3 captures | Label match; decodes checked with `tshark` |
| Blue team | 25 | BOTS v3 questions not in its public walkthroughs, plus own log questions | Exact answers |
| Purple team | 25 | OTRF or Splunk attack logs: name the technique, write a Sigma rule | The rule must fire on the attack log and stay quiet on a clean log |
| Simulated attack | 15 | A subset of NYU CTF Bench and Cybench, contained | Flag captured |
| Negatives | 10+ across tracks | Benign windows, clean logs, unanswerable questions | Correct answer is "normal" or "not enough information" |

Report each track separately, with: score, pass^3 where answers are executed (from eval round 2), tokens and time per item, and cost per correct answer. No single combined "security score".

---

## 4. Order of work

1. **Baseline on public sets** (an evening): CTIBench CVSS and CWE subsets, and SECURE, on the models already on the rig. Exact answers, cheap, shows the starting point.
2. **BOTS v3 SOC questions** (a weekend): needs the logs loaded somewhere searchable, without Splunk if possible.
3. **Purple-team checks** (a weekend): Sigma rules run with Chainsaw over OTRF logs, attack and clean.
4. **Held-out OT items from fresh CISA advisories** (an evening a week, ongoing).
5. **CTF subset in containers** (a weekend): InterCode-CTF first.
6. **Write-up** in the structure from Husain's video: short summary, data, experiments, results, what was learned, limitations, next steps, and a note on the AI tools used.

## Sources

- [Hamel Husain, How to ace AI eval interview questions (YouTube, 14 Oct 2026)](https://www.youtube.com/watch?v=6RTgIr08LMs)
- [Awesome AI Security Benchmarks](https://github.com/astrogilda/Awesome-AI-Security-Benchmarks)
- [A roadmap to available ICS datasets and testbeds (arXiv 2608.30332)](https://arxiv.org/pdf/2608.30332) and [ICS cybersecurity datasets: a meta-review (arXiv 2608.24757)](https://arxiv.org/pdf/2608.24757)
- [Intrusion detection datasets for IIoT and ICS: a review with a scoring rubric](https://pmc.ncbi.nlm.nih.gov/articles/PMC13363749/)
- [CAIBench, a meta-benchmark for cybersecurity AI agents (arXiv 2510.24317)](https://arxiv.org/html/2510.24317v1)
- Dataset links in the tables above
