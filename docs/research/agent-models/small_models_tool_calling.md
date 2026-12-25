# Small open-weight models (0.5B–8B) for agentic tool calling on iPhone 17 Pro, as of 2026-12-25

Research date: 2026-12-25. Every number below carries its source and date. Most 2026 numbers come from vendors' own evaluations. Independent replication is rare, so expect several points of drift between sources (see "vendor variance" below).

## Q1. Which small models score best on tool-calling benchmarks (BFCL v3/v4, tau2/tau3, others)?

### Takeaway
Late-2026 vendor numbers put three ~2B-class models at the top for small-model tool calling: **LFM3-1.7B** (Liquid AI, Oct 2026, BFCL v4 71.39), **MiniCPM5-2B** (OpenBMB, Sep 2026, BFCL v4 66.6, tau2-Telecom 97.1) and **Qwen3.5-4B / 9B** (Qwen, Feb 2026, BFCL v4 50–66, TAU2 ~79–80). **Gemma 4 E2B/E4B** are clearly weaker at agentic tool use (Tau2 24.5% / 42.2%) despite good general scores. On the official Berkeley CSV, older 2025-era models are far lower: the best sub-10B entry is ~51% overall, and multi-turn scores are under 25% for most general 1–4B models. None of the 2026 headline numbers has been independently replicated.

### Cited Findings

**Main comparison table (vendor-reported unless noted; BFCL v4 overall unless noted)**

| Model (release) | Params | BFCL v4 | tau-bench family | Other agent scores | Source / date |
|---|---|---|---|---|---|
| LFM3-1.7B (Liquid, 2026-10-27) | 1.73B | **71.39** | τ³-bench avg 68.01 | ToolSandbox 80.36; IFEval 96.66; IFBench 73.03 | [HF card](https://huggingface.co/LiquidAI/LFM3-1.7B), Oct 2026 |
| MiniCPM5-2B (OpenBMB, ~2026-09-06/07) | 2.52B total (1.98B non-emb) | **66.6** | τ²-Telecom **97.1**; τ³-Banking 20.8 | GAIA-Text 88.7; Claw-Gym 59.2 | [HF card](https://huggingface.co/openbmb/MiniCPM5-2B); date from [secondary search results](https://www.orcarouter.ai/blog/minicpm5-2b-open-weights-release) |
| LFM3 card's MiniCPM5-2B column | — | 62.65 | τ³ avg **69.44** | ToolSandbox 68.16 | [LFM3-1.7B card](https://huggingface.co/LiquidAI/LFM3-1.7B) |
| Qwen3.5-9B (Feb 2026) | ~9.7B | 66.1 (Qwen) / 62.83 (Liquid) / 60.13 (Liquid blog) | TAU2 79.1 | VITA-Bench 29.8; DeepPlanning 18.0 | [Qwen3.5-4B card](https://huggingface.co/Qwen/Qwen3.5-4B); [LFM3 card](https://huggingface.co/LiquidAI/LFM3-1.7B); [LFM2.5 blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b) |
| Qwen3.5-4B (Feb 2026) | 4B (HF lists ~5B with vision) | 50.3 (Qwen) / 50.56 / 55.12 / 56.8 (other vendors) | TAU2 **79.9** (Qwen); τ²-Telecom 92.1 (MiniCPM table) | VITA 22.0; DeepPlanning 17.6; GAIA-Text 78.6 | [Qwen card](https://huggingface.co/Qwen/Qwen3.5-4B); [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) |
| LFM2.5-2.6B (Liquid, 2026-08-04) | 2.6B | 56.88 (blog) / 55.89 (LFM3 card) / 61.1 (MiniCPM card) | τ³-Banking 5.67; τ²-Telecom 90.4 | ToolSandbox 77.83 | [Liquid blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b); [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) |
| Qwen3.5-2B (Feb 2026) | 2B | 43.6 (thinking) | TAU2 48.8 (thinking) | — | [Qwen3.5-2B card](https://huggingface.co/Qwen/Qwen3.5-2B) |
| Qwen3.5-0.8B | 0.8B | 25.3 | TAU2 11.6 | — | [Qwen3.5-2B card](https://huggingface.co/Qwen/Qwen3.5-2B) |
| Qwen3-4B-Instruct-2507 (per Qwen3.5 card) | 4B | 39.9 | TAU2 43.2 | — | [Qwen3.5-2B card](https://huggingface.co/Qwen/Qwen3.5-2B) |
| Gemma 4 E4B (Google, tech report 2026-07-02) | 4.5B eff / 8B w/ emb | 46.39 / 48.25 / 47.0 (other vendors; Google publishes no BFCL) | **Tau2 avg 42.2%** (Google) | — | [Gemma 4 E2B card](https://huggingface.co/google/gemma-4-E2B-it); [LFM2.5 blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b); [LFM3 card](https://huggingface.co/LiquidAI/LFM3-1.7B) |
| Gemma 4 E2B | 2.3B eff / 5.1B w/ emb | 36.98 / 36.6 (other vendors) | **Tau2 avg 24.5%** (Google); τ²-Telecom 20.8 | Audiofc V10 (agentic tool selection, 20 tools × 1,000 scenarios) 55.2% | [Gemma 4 E2B card](https://huggingface.co/google/gemma-4-E2B-it); [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) |
| granite-4.2-3B (IBM) | 3B | 52.2 | τ²-Telecom 40.9 | Claw-Gym 60.0 | [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) (third-party-run) |
| Granite 4.1 3B / 8B (IBM, 2026-04-29) | 3B / 8B dense | BFCL **v3**: 60.80 / 68.27 | not reported | — | [Granite 4.1 3B card](https://huggingface.co/ibm-granite/granite-4.1-3b) |
| Granite 4.0 1B (nano) | ~1B | BFCL **v3**: 54.82 (column ambiguous, flagged) | — | — | [search summary of HF card / VentureBeat](https://venturebeat.com/ai/ibms-open-source-granite-4-0-nano-ai-models-are-small-enough-to-run-locally) — unverified |
| Nemotron-3-Nano-4B (NVIDIA) | 4B | 43.7 | τ²-Telecom 28.1 | — | [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) |
| LFM2.5-8B-A1B (MoE, 1B active) | 8B | 49.2 | τ²-Telecom 16.1 | — | [MiniCPM5 card](https://huggingface.co/openbmb/MiniCPM5-2B) |

**Official Berkeley BFCL v4 CSV (older models; page says "last updated 2026-04-12", but the CSV has no Qwen3.5/LFM/Gemma 4/MiniCPM5 rows, so it covers roughly 2025-era models)** — [BFCL data_overall.csv](https://gorilla.cs.berkeley.edu/data_overall.csv), [leaderboard page](https://gorilla.cs.berkeley.edu/leaderboard.html)

| Rank | Model | Overall | Non-live | Live | **Multi-turn** | Memory | Irrelevance |
|---|---|---|---|---|---|---|---|
| 25 | Nanbeige4-3B-Thinking-2511 (FC) | 51.40 | 81.58 | 79.42 | 51.12 | 36.77 | 83.09 |
| 34 | xLAM-2-8b-fc-r | 46.68 | 84.58 | 67.95 | **70.00** | 13.98 | 63.28 |
| 39 | Qwen3-8B (FC) | 42.57 | 87.58 | 80.53 | 41.75 | 14.62 | 79.07 |
| 40 | ToolACE-2-8B | 42.44 | 87.10 | 77.42 | 38.38 | 18.49 | 90.79 |
| 42 | xLAM-2-3b-fc-r | 41.22 | 82.96 | 62.92 | **58.38** | 11.40 | 63.45 |
| 54 | Qwen3-4B-Instruct-2507 (FC) | 35.68 | 87.88 | 76.39 | 22.12 | 17.63 | 84.93 |
| 56 | Arch-Agent-3B | 35.36 | 86.67 | 72.91 | 34.88 | 6.88 | 74.67 |
| 60 | Arch-Agent-1.5B | 32.14 | 82.67 | 67.73 | 26.62 | 8.17 | 74.83 |
| 64 | Hammer2.1-7b | 31.67 | 85.50 | 69.50 | 23.87 | 0.00 | 90.12 |
| 65 | xLAM-2-1b-fc-r | 30.44 | 69.04 | 55.14 | 36.00 | 3.87 | 64.47 |
| 68 | Hammer2.1-3b | 29.71 | 84.96 | 70.54 | 16.50 | 3.01 | 86.12 |
| 71 | Qwen3-1.7B (FC) | 28.41 | 82.92 | 74.61 | 11.00 | 6.02 | 76.54 |
| 75 | Hammer2.1-1.5b | 27.88 | 82.98 | 69.50 | 15.62 | 0.00 | 79.40 |
| 86 | MiniCPM3-4B-FC | 25.55 | 81.75 | 65.21 | 3.88 | 12.04 | 72.84 |
| 92 | Qwen3-0.6B (FC) | 23.93 | 71.79 | 56.62 | 3.62 | 8.60 | 80.84 |
| 98 | Llama-3.2-3B-Instruct (FC) | 21.95 | 82.67 | 58.33 | 4.00 | 6.24 | 52.06 |
| 100 | Hammer2.1-0.5b | 21.22 | 65.98 | 54.63 | 2.88 | 1.08 | 80.79 |
| 101 | Gemma-3-4b-it (Prompt) | 19.62 | 61.12 | 60.84 | 0.38 | 8.60 | 53.94 |
| 103 | Granite-4.0-350m (FC) | 18.98 | 67.92 | 46.11 | 2.50 | 3.23 | 60.84 |
| 105 | Ministral-8B-Instruct-2410 (FC) | 11.10 | 0.00 | 0.00 | 0.00 | 4.52 | 100.00 |
| 107 | Llama-3.2-1B-Instruct (FC) | 10.82 | 38.38 | 11.77 | 0.00 | 3.23 | 51.57 |
| 109 | Gemma-3-1b-it (Prompt) | 7.17 | 20.21 | 11.84 | 0.00 | 3.23 | 33.18 |

- Not on the official CSV: Qwen3.5 (all sizes), LFM2/2.5/3, Gemma 4, MiniCPM5, SmolLM3, Phi-4-mini, Granite 4.1/4.2, Ministral 3 — [BFCL CSV](https://gorilla.cs.berkeley.edu/data_overall.csv).
- Mistral publishes no BFCL score for Ministral 3 (3B/8B); it only says the models have "native tool use" — [search summary](https://tinyweights.dev/posts/granite-4-1-8b-vs-ministral-3-8b/) (secondary).
- LFM2-1.2B-Tool (2025) was evaluated only on a proprietary benchmark and is now deprecated; Liquid points users to LFM2.5-1.2B-Instruct — [LFM2-1.2B-Tool card](https://huggingface.co/LiquidAI/LFM2-1.2B-Tool), [Liquid docs](https://docs.liquid.ai/lfm/models/lfm2-1.2b-tool.md).
- Third-party aggregators list other small entries without primary sources, e.g. "Spark-X2.6-4B" 71.8 and "Sage-S2.1-Flash" 75.5 on BFCL v4 — [BenchGen](https://benchgen.com/blog/ai-benchmarks-compared-2026-mmlu-gpqa-swe-bench-bfcl-gdpval), [Open LLM Radar](https://open-llm-radar.com/benchmarks/bfcl-v4). **Unverified.** I could not find model cards for these.
- A vendor blog (Ertas, updated 2026-08-07) says Qwen3-4B-Instruct-2507, Gemma 4 E4B and Phi-4-mini score in the "mid-to-high 80s" on BFCL v4. The post calls these "illustrative" figures, and they conflict with the official CSV (Qwen3-4B-2507 = 35.68). **Do not use.** — [Ertas](https://www.ertas.ai/blog/on-device-tool-calling-2026-qwen3-gemma4-phi4)

**Vendor variance (same model, different evaluator)**
- Qwen3.5-4B BFCL v4: 50.3 (Qwen), 50.56 (Liquid blog, Aug 2026), 55.12 (LFM3 card, Oct 2026), 56.8 (MiniCPM5 card). LFM2.5-2.6B: 55.89 / 56.88 / 61.1. Gemma 4 E4B: 46.39 / 47.0 / 48.25. — sources: [Qwen](https://huggingface.co/Qwen/Qwen3.5-4B), [Liquid blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b), [LFM3](https://huggingface.co/LiquidAI/LFM3-1.7B), [MiniCPM5](https://huggingface.co/openbmb/MiniCPM5-2B)
- LFM3's vendor benchmarks had not been independently replicated as of release (2026-10-27) — [MarkTechPost](https://www.marktechpost.com/2026/10/27/liquid-ai-lfm3-open-weight-2b-multimodal-models/) (via search summary).

### Inferences
- Gaps of ~5 points between models are within evaluator noise, since the same model's score moves 5–6 BFCL points depending on who runs it. The tiers look stable, though: {LFM3-1.7B, MiniCPM5-2B, Qwen3.5-9B} > {Qwen3.5-4B, LFM2.5-2.6B, granite-4.2-3B} > {Gemma 4 E4B, Qwen3.5-2B, Nemotron-3-Nano-4B} > {Gemma 4 E2B, Qwen3.5-0.8B}.
- For OpenListen's workload (pick 1 of ~8 tools, chain 2–4 steps), the BFCL **multi-turn** and tau2 columns matter more than the overall score. On those, older general small models (Llama 3.2, Gemma 3, Qwen3 ≤4B) score near zero to ~22% on multi-turn. Specialist FC models (xLAM-2-3B 58%, xLAM-2-8B 70%) and the 2026 generation do much better.
- Gemma 4 E2B/E4B have weak agentic scores (Tau2 24.5/42.2 from Google itself). They look like a poor fit for the planner role, even though they are fast and multimodal.

### Gaps
- No official BFCL leaderboard rows were found for any 2026 small model (Qwen3.5, LFM3, MiniCPM5, Gemma 4, Granite 4.1/4.2). All 2026 numbers are vendor-run.
- No BFCL numbers were found for Phi-4-mini, SmolLM3-3B, Ministral 3 3B/8B or Hammer 3.x (if it exists). No ACEBench, When2Call or NexusRaven numbers were found for the 2026 models in this time budget.
- The BFCL multi-turn sub-score for LFM3-1.7B and MiniCPM5-2B is not published separately in what I read.

## Q2. Per-model specs: context, tool-call template, thinking modes, languages/Hindi, license, 4-bit size and RAM

### Takeaway
The best-documented on-device-ready options are **Qwen3.5-4B / 2B** (Apache-2.0, 262K context, 201 languages, thinking toggle), **LFM3-1.7B** (Hindi explicitly supported, ~1 GB at 4-bit, but a custom LFM Open License with a reported US$10M revenue cap), **MiniCPM5-2B** (Apache-2.0, but English/Chinese only) and **Gemma 4 E2B/E4B** (Apache-2.0, native audio and Hindi ASR, but weak at agentic tasks). All of them ship native tool-call chat templates. Their output formats differ (XML vs JSON vs Pythonic), so the app parser has to match the model.

### Cited Findings

| Model | Context | Tool-call format | Thinking | Languages / Hindi | License | 4-bit size / RAM |
|---|---|---|---|---|---|---|
| LFM3-1.7B | 256K | XML `<tool_call><function=…><parameter=…>`; ChatML; supports deferred tool loading (`defer_loading`) | On by default; `enable_thinking=False` possible but "may be inconsistent" | 16 langs **incl. Hindi** | LFM Open License v1.0; free commercial use reportedly stops at $10M annual revenue (secondary) | "about 1 GB" at 4-bit |
| MiniCPM5-2B | 131K | XML-style tool calls (vLLM ≥0.21 / SGLang parsers) | `enable_thinking=True` in example | English, Chinese tagged; Hindi not mentioned | Apache-2.0 (one secondary page claims CC BY-NC-SA; likely an error) | Ships MLX 4-bit, GGUF, LiteRT-LM for iOS; no RAM figure |
| Qwen3.5-4B | 262,144 native (YaRN to ~1M) | Qwen tool template; `qwen3_coder` parser | Thinking on by default; `enable_thinking: False` to disable; no `/think` soft switch | "201 languages and dialects"; Hindi not named | Apache-2.0 | not stated (see inference) |
| Qwen3.5-2B | 262,144 | same | **Non-thinking by default**; thinking mode "more prone to thinking loops" | 201 langs | Apache-2.0 | not stated |
| LFM2.5-2.6B | 128K | Liquid tool format | — | not stated in blog | LFM license (not stated in blog) | "under 2.5 GB" memory |
| Gemma 4 E2B / E4B | 128K | Native structured tool use | `<\|think\|>` token or `enable_thinking=True` | 35+ supported, 140+ pretrained; **Vaani Hindi WER 19.4** (audio) | Apache-2.0 | E2B ~3 GB RAM (secondary); Google reports 56.5 tok/s on iPhone 17 Pro (secondary report) |
| Granite 4.1 3B / 8B | 131,072 | OpenAI JSON schema in, JSON inside `<tool_call>` out | not mentioned | 12 langs, **no Hindi** | Apache-2.0 | not stated |

Sources: [LFM3-1.7B card](https://huggingface.co/LiquidAI/LFM3-1.7B); LFM license revenue cap from [search summary incl. aicybr](https://aicybr.com/blog/liquid-ai-lfm3-1-7b-multimodal-local-deployment-license-guide) (secondary, unverified against license text); [MiniCPM5-2B card](https://huggingface.co/openbmb/MiniCPM5-2B); [Qwen3.5-4B card](https://huggingface.co/Qwen/Qwen3.5-4B); [Qwen3.5-2B card](https://huggingface.co/Qwen/Qwen3.5-2B); [LFM2.5 blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b); [Gemma 4 E2B card](https://huggingface.co/google/gemma-4-E2B-it); Gemma RAM/iPhone speed from [itechguides/locul search summaries](https://www.itechguides.com/open-source-edge-ai-models-for-private-offline-apps-what-to-run/) (secondary); [Granite 4.1 3B card](https://huggingface.co/ibm-granite/granite-4.1-3b).

- LFM3-1.7B card: at 32K context it prefills ≥2.5× and decodes ≥1.8× faster than every compared model (Qwen3.5-4B/9B, Gemma 4 E4B, MiniCPM5-2B, LFM2.5-2.6B) on an **iPhone 17 Pro (A19 Pro)**, using Q4_0 GGUF in llama.cpp. The exact tok/s numbers are only in a chart image — [LFM3-1.7B card](https://huggingface.co/LiquidAI/LFM3-1.7B)
- LFM2.5-2.6B: Liquid says ~30 tok/s is enough for capable phone agents; 220 tok/s on an M5 Max CPU — [Liquid blog](https://huggingface.co/blog/LiquidAI/lfm2-5-2-6b)
- Qwen3.5 small models are on Ollama in 0.8b, 2b, 4b and 9b sizes with the tools tag — [search summary](https://localaimaster.com/blog/best-ollama-models-tool-calling) (secondary)
- One guide lists LFM3-1.7B Q4_K_M at 1.10 GB — [search summary](https://vdf.ai/blog/best-local-llm-for-agents-tool-calling/) (secondary)

### Inferences
- 4-bit RAM rule of thumb (my estimate, not sourced): about 0.55–0.65 GB per billion params for weights, plus KV cache. That gives Qwen3.5-2B ~1.3–1.6 GB, Qwen3.5-4B ~2.6–3.2 GB (more if the vision tower is loaded), Qwen3.5-9B ~5.5–6.5 GB and MiniCPM5-2B ~1.6 GB. iOS jetsam limits per-app memory well below the 12 GB physical RAM, so 9B is risky and ≤4B is comfortable. Verify with the `increased-memory-limit` entitlement.
- On licenses for an MIT app: Apache-2.0 models (Qwen3.5, Gemma 4, MiniCPM5, Granite) are cleanly compatible when downloaded at runtime. LFM3's custom license with a revenue cap is fine for a hobby or OSS app, but it is not OSI-open and needs review before bundling.
- Hindi: only LFM3 lists Hindi explicitly among the text candidates. Qwen3.5's 201-language claim likely covers it (unverified). Accent robustness is mostly an ASR problem, not an LLM problem.

### Gaps
- Licenses I did not verify this session (from prior knowledge, flag before use): xLAM-2 is believed to be CC-BY-NC-4.0 (non-commercial); Llama 3.2 uses the Llama Community License; Phi-4-mini is believed to be MIT; SmolLM3 is believed to be Apache-2.0; Hammer 2.1 inherits Qwen2.5's license. **All unverified.**
- I found no measured iPhone 17 Pro tok/s or RAM numbers for Qwen3.5-4B or MiniCPM5-2B from a primary source.
- Granite 4.2 specs and release date were not looked up. It appears only as a column in the MiniCPM5 table.

## Q3. Independent evaluations of multi-step reliability (hallucinated tool calls, wrong tool) and the effect of 4-bit quantization

### Takeaway
Independent 2026 research shows that **4-bit quantization leaves the final task score flat but amplifies per-step tool errors**: in one case tool-name hallucination roughly doubled (Gemma-4-31B, tau2 telecom, 19.5% → 38.3%). The damage tracks how error-prone the model already is at full precision. Qwen models hallucinated tool names far less (<1.3%) than Gemma 4 in the same study. Mitigations that worked: constrained tool-name decoding and a repair prompt.

### Cited Findings
- "Flat Score, Amplified Failures" (arXiv 2607.27275, Jul 2026), tau2-bench retail and telecom, 456 episodes per arm, BF16 vs FP8 vs INT4 AWQ: no significant change in final score in any cell. But Gemma-4-31B telecom tool-name hallucination went from 19.51% to 38.26% of calls (649 → 1,646 events), and budget-exhausted episodes went from 5 to 46 — [arXiv 2607.27275](https://arxiv.org/html/2607.27275v1)
- Same paper: Qwen-3.5-27B hallucination 0.26% → 1.21% (significant); Qwen-3.6-27B 0.38% → 0.47% (n.s.); Gemma-4-26B-A4B 19.26% → 23.05% (n.s.). FP8 caused no significant change anywhere — [arXiv 2607.27275](https://arxiv.org/html/2607.27275v1)
- Same paper: under a tighter error budget (2 errors instead of 10), the BF16–INT4 gap for Gemma-4-31B grew from 1.3 to 16.7 points. A repair prompt cut INT4 hallucination to 2.90% and raised the score +5.9 points. Recommendations: screen full-precision error propensity, constrain tool-name decoding, and track per-channel error rates — [arXiv 2607.27275](https://arxiv.org/html/2607.27275v1)
- "Which Decisions Low-Bit Quantization Breaks" (arXiv 2608.06564, 16 models, BFCL among the tasks): Qwen3-4B's call/no-call decision flipped on 10/160 items at 4-bit, rising to 93/160 and 88/160 at 3-bit and 2-bit — [alphaxiv 2608.06564](https://www.alphaxiv.org/abs/2608.06564) (via search snippet; full paper not read)
- Official BFCL relevance and irrelevance columns show small models' tendency to call tools when they shouldn't: Llama-3.2-3B irrelevance 52.06%, xLAM-2-3B 63.45% vs Qwen3-4B-2507 84.93%, ToolACE-2-8B 90.79% — [BFCL CSV](https://gorilla.cs.berkeley.edu/data_overall.csv)
- Other related papers found but not read: a three-model Polish agentic tool-use quantization study, 8-bit→2-bit (arXiv 2609.32042), and "Small Reasoning Models are Instruction Followers in Function Calling" (arXiv 2608.22472) — [arXiv 2609.32042](https://arxiv.org/pdf/2609.32042), [arXiv 2608.22472](https://arxiv.org/pdf/2608.22472)
- The PromptQuorum "best small local models for tool calling" test (updated 2026-12-23) actually tested only 27B–70B models (well-formed-call rates of ~93–97%) and reported no hallucination or multi-step numbers. It is not useful for sub-8B models — [PromptQuorum](https://promptquorum.com/power-local-llm/best-local-models-tool-calling-2026)

### Inferences
- For OpenListen: whichever model is chosen, **constrain the decoder to the 8 valid tool names and JSON-schema arguments** (grammar-constrained decoding in llama.cpp/MLX). Keep the error budget explicit with max steps and a repair or retry prompt. This targets the failure channels that 4-bit amplifies.
- A user's "summarize my latest email" that comes back as several summaries in JSON is the kind of argument or format error these papers describe. Small models need a tightly specified tool schema (e.g. `gmail_latest(count=1)`) and a final-answer step that is separate from the raw tool JSON.
- Test candidates at the exact quantization you will ship (Q4 on device), and log per-step tool-name and argument errors, not just "task succeeded".

### Gaps
- I found no independent (non-vendor) multi-step evaluation of the specific 2026 small models (LFM3-1.7B, MiniCPM5-2B, Qwen3.5-2B/4B) at 4-bit on a phone.
- I found no ACEBench or When2Call results for small 2026 models.
- The Apple Foundation Models on-device model is outside this scope and has no BFCL entry in the sources I found.
