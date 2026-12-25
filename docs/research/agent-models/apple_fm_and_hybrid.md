# Apple Foundation Models tool calling and hybrid (local-network / cloud) agent options for an iPhone voice assistant (as of 2026-12-25)

Project constraint to keep in mind: OpenListen must keep building on Xcode 26.6 / iOS 26. Everything marked "iOS 27" below needs a deployment-target or `if #available(iOS 27, *)` gate. Anthropic's Swift package docs still described OS 27 as "beta" when fetched on 2026-12-25 (see section 2). I did not confirm iOS 27's public release date.

## 1. Apple Foundation Models on iOS 26: is the on-device model a sound base for a multi-step tool-calling agent?

### Takeaway
Probably not for open-ended, multi-step email agents. The iOS 26 on-device model has about 3B parameters, is 2-bit quantized and has a 4,096-token context. Apple says it "is not designed to be a chatbot for general world knowledge." The framework guarantees that tool calls are well formed, but not that the model picks the right tool or the right arguments. Developers report flaky tool triggering and regressions in iOS 26.4. The model suits narrow, single-step, schema-constrained jobs (intent → one tool → short summary). Deterministic Swift code should handle orchestration, and the context must be kept very small.

### Cited Findings
- On-device model is "approximately 3-billion-parameter," compressed to 2 bits per weight with quantization-aware training. In Apple's Table 3: MMLU 67.8 at 16-bit vs 64.4 at 2-bit, IFEval 85.1 vs 82.3. — [Apple Intelligence Foundation Language Models Tech Report 2025 (arXiv 2507.13575)](https://arxiv.org/html/2507.13575v1)
- In Apple's comparison, AFM On-Device scores MMLU 67.85 / MGSM 74.91, below Qwen-3-4B at 75.10 / 82.97 and above Qwen-2.5-3B and Gemma-3-4B on MMLU. — [Tech Report 2025](https://arxiv.org/html/2507.13575v1)
- The tech report gives **no BFCL or other function-calling benchmark score**. Its only tool-use number is "10% in Agent Sandbox" from a new training prompt set. It says "Model post-training on tool-use data improved the model's reliability for this framework feature." — [Tech Report 2025](https://arxiv.org/html/2507.13575v1)
- The on-device model "is not designed to be a chatbot for general world knowledge." The report also notes hallucination and prompt-injection risks. — [Tech Report 2025](https://arxiv.org/html/2507.13575v1)
- Apple says the framework's constrained tool calling ensures structural correctness, so tool names and arguments cannot be hallucinated. — [Tech Report 2025 PDF](https://arxiv.org/pdf/2507.13575), as summarized by search. Contradicting this in practice, an Apple Developer Forums answer says tool calls are not guaranteed deterministic and arguments may fail validation, so you should validate and repair them inside `Tool.call`. — [Apple Developer Forums: On-device model capabilities, limits, and versioning](https://developer.apple.com/forums/thread/833642). I could not load this thread directly (HTTP 429), so the content comes from search snippets.
- On-device context in iOS 26 is 4,096 tokens: `SystemLanguageModel().contextSize` is 4096 on OS 26.0 and 8192 on OS 27.0 (newer devices), per code comments in WWDC26 session 319. — [WWDC26 session 319](https://developer.apple.com/videos/play/wwdc2026/319)
- iOS 26.4 added `contextSize` and `tokenCount(for:)` APIs and reduced guardrail false positives. — [WWDC26 session 241 "What's new in the Foundation Models framework"](https://developer.apple.com/videos/play/wwdc2026/241)
- Developer reliability reports:
  - "iOS 26.4: Regressions in Foundation Models" says instruction following and tool calling were "degraded significantly." Another post says tool calling "only works half the time for really obvious things." — [Apple Dev Forums thread 820819](https://developer.apple.com/forums/thread/820819)
  - Beta-era threads: "tool calling not working (iOS 26, beta 6)" — [thread 796846](https://developer.apple.com/forums/thread/796846); "Tools not invoking" — [thread 790039](https://developer.apple.com/forums/thread/790039); "tool calling doesn't get triggered" — [thread 792836](https://developer.apple.com/forums/thread/792836).
  - In the threads above, an Apple DTS engineer said the model decides if and when to call a tool based on the tool description and whether generation needs it. Other failures were traced to instructions or tool naming.
  - These come from search summaries of forum pages, not full reads.
- By default the model decides whether to call a tool. A tool-calling mode can be set per request, for example `required`. — [Apple docs: Expanding generation with tool calling](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling.md), via search summary. WWDC26 session 242 lists the modes as `allowed` (default), `disallowed` and `required`. — [WWDC26 session 242](https://developer.apple.com/videos/play/wwdc2026/242). I did not verify whether `required` is available on iOS 26 or only on iOS 27.
- Adapters: Apple provides "a Python toolkit for training rank-32 LoRA adapters." Each adapter works only with one base-model version and must be retrained for every new model version. — [Tech Report 2025](https://arxiv.org/html/2507.13575v1)

### Inferences
- The user's symptoms match the documented weaknesses of the 3B, 2-bit, 4K-context model: summaries of several emails instead of the last one, JSON-like leakage, and searches that sometimes trigger and sometimes don't. These are not just app bugs. Tool descriptions, tool results (email bodies) and the transcript share 4,096 tokens, so a single email search result can push out instructions.
- Better pattern on iOS 26:
  1. Use the model only as an intent/slot extractor with `@Generable` guided generation, for example an enum `{latestEmail, searchEmail(query), summarize(id)}`.
  2. Run the tool in deterministic Swift.
  3. Call a fresh session with just the one email snippet to summarize.
  4. Avoid letting the model chain tools on its own.
  This is an inference from the documented constraints, not an Apple recommendation I found verbatim.
- LoRA adapters could raise tool-selection accuracy for a fixed tool set. But they must be retrained for each OS model update, and the iOS 27 model is "rebuilt from the ground up," so that cost is high for a solo project.

### Gaps
- I found no published BFCL, tau-bench or similar tool-calling score for Apple's on-device model (2025 or 2026). Apple has not published one that I could find.
- I found no official Apple guidance on a maximum or recommended number of tools for iOS 26. WWDC26 session 242 gives no tool-count number either.
- The arXiv tech report was revised on 27 May 2026 (v2, per search listing). I did not identify what changed.
- I did not find any independent measurement of tool-call success rates (percentages) on iOS 26.x.

## 2. WWDC 2026 / iOS 27 changes (confirmed vs unconfirmed)

### Takeaway
WWDC26 (June 2026) brought big changes:
- A rebuilt on-device model, which Apple calls "better at logic and tool calling," with an 8,192-token context on newer devices.
- A new `LanguageModel` protocol, so the same `LanguageModelSession`, Tools and `@Generable` code can run on Apple on-device, Apple PCC (32K context, reasoning), Claude, Gemini, or local MLX/Core AI models.
- Dynamic Profiles for agent orchestration.
- An Evaluations framework.
- Free PCC model access for small developers.

All of these need iOS 27, which conflicts with OpenListen's current iOS 26 / Xcode 26.6 target.

### Cited Findings (confirmed, Apple primary sources)
- New on-device model is "rebuilt from the ground up, and better across the board. It's more intelligent; better at logic and tool calling." No version number or benchmark is given. — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)
- On-device context: 4096 on OS 26.0, **8192 on OS 27.0 (newer devices)**. — [WWDC26 session 319](https://developer.apple.com/videos/play/wwdc2026/319)
- Image input: you can attach UIImage, NSImage, CGImage, Core Image types, CVPixelBuffers or file URLs to prompts. — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)
- `LanguageModel` protocol: "allows both local and servers models to back a `LanguageModelSession`."
  - `SystemLanguageModel` and `PrivateCloudComputeLanguageModel` conform.
  - Apple open-sourced `CoreAILanguageModel` and `MLXLanguageModel`.
  - "Anthropic and Google publish Swift packages."
  - A "Foundation Models framework utilities" package adds transcript management, a Skills API and a **Chat Completions-compatible language model**.
  - The core framework is open-sourced.
  - Responses expose `usage` token counts.
  - Source: [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)
- Apple's WWDC26 iOS guide: "You can now work with any language model, including Apple Foundation Models, cloud models like Claude and Gemini, or any other provider that conforms to the Language Model protocol." — [WWDC26 iOS guide](https://developer.apple.com/wwdc26/guides/ios/)
- PCC model for third-party apps (`PrivateCloudComputeLanguageModel`):
  - Context and reasoning: 32,768-token context; reasoning levels `.light`, `.moderate`, `.deep`. Reasoning tokens count toward the context.
  - Tools and `@Generable` work "just the same" as on-device.
  - Cost and access: no API keys, no token cost to the developer; "available for apps with less than 2M downloads"; apply on the developer website.
  - Quotas: each user gets a daily limit, raised with iCloud+, and there is a `quotaUsage` API.
  - Privacy: "user data is never stored."
  - Requirements: internet connection and an Apple Intelligence device.
  - Source: [WWDC26 session 319](https://developer.apple.com/videos/play/wwdc2026/319)
  - The iOS guide says eligibility requires enrollment in the **App Store Small Business Program** and fewer than 2 million total first-time downloads. — [WWDC26 iOS guide](https://developer.apple.com/wwdc26/guides/ios/)
- Dynamic Profiles: `LanguageModelSession.DynamicProfile` swaps instructions, tools, model, temperature and reasoning level per mode, and history is preserved across switches. — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241); [session 242](https://developer.apple.com/videos/play/wwdc2026/242)
- Built-in Vision tools: `OCRTool` and `BarcodeReaderTool`. A Spotlight-powered search tool enables "fully local Retrieval-Augmented Generation." — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)
- Evaluations framework for measuring prompt and agent accuracy (sessions 298, 299, 335). Core AI is a new framework for running your own models on-device (sessions 324–326). There is also an `fm` CLI and a Python SDK (session 334). — [WWDC26 iOS guide](https://developer.apple.com/wwdc26/guides/ios/)
- Anthropic's Claude for Foundation Models Swift package (beta, changelog 9 June 2026):
  - Conforms Claude to `LanguageModel`; tools, `@Generable`, streaming and images work unchanged.
  - Requires iOS/macOS/visionOS/watchOS 27 and Xcode 27.
  - Auth options: `.appAttest(clientID:)` with no back end and 1-hour workspace-scoped tokens; `.proxied` through your own back end; `.apiKey` for development only.
  - Requests go directly to the Claude API, and "Apple is not in the request path."
  - Supports `claude-haiku-5-5`, `claude-sonnet-5-6`, `claude-opus-5-6`, among others.
  - Sources: [Claude docs: Apple Foundation Models](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/apple-foundation-models); [Claude changelog 2026-06-09](https://claude.com/changelog/claude-in-apple-foundation-models)
- Third-party (Callstack, published 2026-06-08) reports that Apple says the new models use technologies behind Google's Gemini family. It also reports a second, more capable on-device model on higher-end hardware (iPhone Air, iPhone 17 Pro, M4+ iPads, M3+ Macs). — [Callstack blog](https://www.callstack.com/blog/on-device-ai-after-wwdc-2026-whats-new). **Unverified against Apple primary sources.**

### Inferences
- The cleanest path to a "hybrid" design is now native to iOS 27. A Dynamic Profile could use `SystemLanguageModel` for cheap intent classification and offline fallback, then switch to `PrivateCloudComputeLanguageModel` (free for small developers, 32K context, reasoning) or `ClaudeLanguageModel` for multi-step email work. The same `Tool` structs would be reused throughout. Transcription stays on the iPhone either way.
- For OpenListen on iOS 26 today, none of this is available. Options are to raise the deployment target to iOS 27 for the agent feature, or to gate the agent path behind `#available(iOS 27, *)` and use a direct HTTP client (Messages API or an OpenAI-compatible local server) on iOS 26.
- PCC is the most private cloud option (Apple says no storage, independently verified) and costs nothing for small developers. Daily per-user quotas are unspecified, so you need fallback UI.

### Gaps
- iOS 27 public release date and the current point release were not verified. Anthropic's docs still say "OS 27 (all in beta)," which may be stale.
- No numeric PCC per-user daily quota was published in the session.
- No Apple benchmark quantifies the iOS 27 on-device model's tool-calling improvement.
- Whether the 8K context applies to all Apple Intelligence iPhones or only newer ones: the session says "newer devices" without a list.
- WWDC26 adapter/LoRA toolkit changes: session 241's page did not mention adapters.
- Callstack's claims (Gemini-based technology, second on-device model, device list) are unverified.

## 3. Best practices for tool calling with Apple's model

### Takeaway
Use the native `Tool` protocol with `@Generable` arguments rather than prompting for JSON, because the native path constrains decoding to valid tool names and argument schemas. Keep few tools with short, distinct descriptions. Validate arguments inside tools. Control loops explicitly with `toolCallingMode` and exit conditions. Trim the transcript aggressively.

### Cited Findings
- Constrained tool calling ensures structural correctness (no hallucinated tool names or arguments). — [Tech Report 2025](https://arxiv.org/pdf/2507.13575). Asking the model for free-form JSON gives no such guarantee. This is an inference from the framework's design, and it is consistent with the user's "JSON kinda" output.
- Whether a tool is called depends on its description and instructions. Forum failures were traced to tool naming and instructions. — [Apple Dev Forums 792836](https://developer.apple.com/forums/thread/792836); [790039](https://developer.apple.com/forums/thread/790039)
- Validate or repair arguments in the tool and throw on invalid input. — [Apple Dev Forums 833642](https://developer.apple.com/forums/thread/833642), from a search snippet.
- From [WWDC26 session 242](https://developer.apple.com/videos/play/wwdc2026/242) (iOS 27):
  - "When tool calling is required, the model is essentially in a while loop - it is your job to ensure that there is an exit condition." Exit either by conditionalizing the mode on state (`.toolCallingMode(state.queriedDatabase ? .disallowed : .required)`) or with a final-answer tool that throws.
  - When a tool throws, the transcript rolls back by default (`transcriptErrorHandlingPolicy`).
  - `.rollingWindow(size: .entries(10))` and `.droppingCompletedToolCalls()` help with context management.
  - Appending to the transcript preserves the KV cache, while rewriting history invalidates it and "can confuse the model."
  - Use the Evaluations framework to measure context-engineering changes.
- LoRA adapters are rank-32, trained with Apple's Python toolkit, and tied to a single base-model version. — [Tech Report 2025](https://arxiv.org/html/2507.13575v1)

### Inferences
- For OpenListen on iOS 26:
  - Expose about 2–4 tools at most per session, for example `searchEmail(query, limit)`, `getLatestEmail()` and `getEmail(id)`.
  - Have tools return compact text (sender, subject, date, first ~500 characters) rather than full JSON payloads.
  - Use a separate fresh session for summarization.
  - Use `@Generable` output types for the final answer so the UI never shows raw JSON.
  - Map "my last email" deterministically to `getLatestEmail` (limit=1) instead of trusting the model to set `limit`.
- I found no official tool-count guidance. The "2–4 tools" figure is my inference from the 4K context and the forum reports.

### Gaps
- No official Apple number for the recommended or maximum number of tools.
- No public dataset or recipe from Apple for training tool-use adapters specifically.

## 4. Hybrid options: (a) local-network Mac server, (b) Claude API, (c) Gemini / OpenAI small models

### Takeaway
- **(a) Local Mac.** A Mac on the LAN running Ollama, LM Studio or MLX with an OpenAI-compatible endpoint works with mid-size open models: Qwen3.5-9B or gpt-oss-20b on 16 GB, Qwen3.6-35B-A3B on 32 GB. It keeps email off the internet, but it requires the Mac to be on and reachable, and multi-turn tool accuracy for open models is still much lower than single-call accuracy.
- **(b) Claude Haiku 5.5.** At $0.10 / $0.50 per MTok (prompts up to 100K tokens), it makes a typical email command cost roughly a tenth of a cent. Sonnet 5.6 at $2 / $10 costs about 2–3 cents. Email text leaves the device and is retained for up to 30 days by default unless zero data retention (ZDR) is arranged.
- **(c) Gemini Flash-Lite pricing** was inconsistent across sources. OpenAI small-model pricing was not researched (gap).

### Cited Findings — (a) Local network
- Recommendations as of Oct 2026, by memory tier:
  - 8–16 GB: Qwen3.5-9B; gpt-oss-20b for 16 GB.
  - 24–32 GB: Qwen3.6-35B-A3B or GLM-4.7-Flash.
  - 64–128 GB: gpt-oss-120b, Mistral Small 4 or Qwen3.5-122B-A10B.
  - Small Apache-2.0 alternatives: Granite 4.2 8B and Ministral 3 14B.
  - Source: [vdf.ai "Best Local LLM for Agents and Tool Calling (2026)", 2026-10-06](https://vdf.ai/blog/best-local-llm-for-agents-tool-calling/)
- Vendor-reported scores (not directly comparable): BFCL-V4 Qwen3.5-9B 66.1; TAU2-Bench Qwen3.5-9B 79.1 and Qwen3.5-4B 79.9; TAU3-Bench Qwen3.6-35B-A3B 67.2. — [vdf.ai](https://vdf.ai/blog/best-local-llm-for-agents-tool-calling/)
- BFCL from April 2026, live single-call vs multi-turn accuracy: Qwen3-32B 82.01% vs 47.87%; GLM-4.6 80.90% vs 68.00%; Llama 3.3 70B 76.61% vs 21.50%; Gemma 3 27B 74.54% vs 10.75%. — [vdf.ai, citing Berkeley BFCL](https://vdf.ai/blog/best-local-llm-for-agents-tool-calling/)
- 4-bit sizes: Qwen3.5-9B 5.6 GB; gpt-oss-20b 12.1 GB; Qwen3.6-35B-A3B 20.4 GB. Ollama recommends at least 64K tokens of context for agents. Recent Ollama releases fixed dropped tool calls for Gemma 4 and GLM, so stay current. — [vdf.ai](https://vdf.ai/blog/best-local-llm-for-agents-tool-calling/)
- Another small-model test: Qwen3 8B (3-bit) 93% tool-call success on Ollama, against gemma4 78% and Llama 3.2 71%. A separate LM Studio test put Qwen3.5 4B at 97.5%. Hardware differed, so these are not comparable. — [PromptQuorum "Best Small Local Models for Tool Calling 2026"](https://promptquorum.com/power-local-llm/best-local-models-tool-calling-2026), via search summary.
- gpt-oss-120b reportedly decodes at ~68.6 tok/s on an M3 Ultra. — [ollamaherd.com Apple Silicon guide](https://ollamaherd.com/guides/apple-silicon-models), via search summary, unverified.
- On iOS 27, Apple's open-source `MLXLanguageModel` and the utilities package's Chat Completions-compatible `LanguageModel` let a LAN server back a `LanguageModelSession` with the same Tools. — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)

### Cited Findings — (b) Claude API (pricing fetched 2026-12-25 from the official page)

| Model | Input $/MTok | Output $/MTok | Cache hit $/MTok |
| --- | --- | --- | --- |
| Claude Haiku 5.5 (prompts ≤100K tokens) | $0.10 | $0.50 | $0.01 |
| Claude Haiku 5.5 (prompts >100K tokens) | $0.50 | $2.50 | not recorded |
| Claude Sonnet 5.6 | $2 | $10 | $0.10 |
| Claude Opus 5.6 | $4 | $20 | $0.20 |
| Claude Haiku 4.5 (older reference point) | $1 | $5 | not recorded |

Source for all rows: [Claude pricing docs](https://platform.claude.com/docs/en/about-claude/pricing)

- The Batch API halves prices, but it doesn't suit interactive voice use. — [Claude pricing docs](https://platform.claude.com/docs/en/about-claude/pricing)
- Tool-use system prompt overhead is about 285–286 tokens for Haiku 5.5, Sonnet 5.6 and Opus 5.6 with tool_choice auto. Claude 4.7+ models use a tokenizer that produces about 30% more tokens for the same text. — [Claude pricing docs](https://platform.claude.com/docs/en/about-claude/pricing)
- Retention:
  - Standard commercial API retention: "we automatically delete inputs and outputs on our backend within 30 days of receipt or generation." Policy-flagged content is kept up to 2 years; feedback submissions 5 years. Article updated 2026-07-01. — [Anthropic Privacy Center](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)
  - API data "is never used for model training without your express permission." — [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)
  - ZDR (legacy) is available by arrangement through sales, reviewed per organization. Under it, prompts and responses aren't stored at rest after the response, except for legal or misuse needs. Feature carve-outs exist (Files API, batch, some caches). — [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)
  - "Covered Models" (Fable 5.x, Mythos 5.x, **Opus 5.6**) require 30-day retention unless the organization qualifies for ZDR. Haiku 5.5 and Sonnet 5.6 are not on that list. — [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)
- Shipping without embedding keys: the Claude for Foundation Models package (iOS 27) offers App Attest (`.appAttest(clientID:)`) or a proxy. The API key option is for development only, because "Anyone can extract the key from a shipped app." — [Claude docs: Apple Foundation Models](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/apple-foundation-models)

### Cited Findings — (c) Gemini / OpenAI
- Gemini Flash-Lite: one third-party tracker lists `gemini-flash-lite-latest` at $0.30 input and $2.50 output per MTok (as of 2026-12-18). Vertex AI pricing snippets show conflicting rows for Gemini 3.5 Flash-Lite and 3.1 Flash-Lite ($0.25/$1.50, $0.30/$2.50, $0.45/$4.50). — [Bifrost cost calculator](https://www.getmaxim.ai/bifrost/llm-cost-calculator/model/gemini-flash-lite); [Google AI pricing](https://ai.google.dev/gemini-api/docs/pricing). **Conflicting and unverified; check the official page before use.**
- Google publishes a Swift package for the Foundation Models `LanguageModel` protocol. — [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241)

### Inferences
- Cost per typical email command (my estimate, not sourced). Assumptions: system prompt plus 3–4 tool definitions ≈1.5K tokens, one or two email snippets ≈3K tokens, 2–3 model turns, so ≈10K input and ≈500 output tokens in total.

  | Model | Estimated cost per command |
  | --- | --- |
  | Haiku 5.5 | 10K × $0.10/M + 500 × $0.50/M ≈ **$0.00125** |
  | Sonnet 5.6 | ≈ $0.02 + $0.005 = **$0.025** |
  | Opus 5.6 | ≈ **$0.05** |

  Prompt caching of the static system prompt and tools would lower these further. Even heavy personal use (100 commands a day) on Haiku 5.5 comes to roughly $0.13 a day.
- Privacy ranking for the agent step:
  1. On-device Apple model
  2. LAN Mac (data stays home)
  3. Apple PCC (no storage, verified; iOS 27 only)
  4. Claude/Gemini cloud (data leaves the device; 30-day retention by default unless ZDR)
- For a personal app, Haiku 5.5 or Sonnet 5.6 under standard retention may be acceptable with explicit user consent. Opus 5.6 is a Covered Model with mandatory 30-day retention unless the organization qualifies for ZDR.
- The BFCL multi-turn collapse for open models (Gemma 3 27B at 10.75%, Llama 3.3 70B at 21.5%) suggests the agent loop should stay short and host-orchestrated even on a local Mac server. Qwen3.x and GLM hold up best.

### Gaps
- **Latency**: I found no sourced end-to-end latency for Claude Haiku 5.5 / Sonnet 5.6, Apple PCC, or LAN Ollama on Apple Silicon for an email tool loop. This needs measurement in-app.
- **OpenAI small-model pricing** (e.g., GPT-5.x mini/nano) and OpenAI data retention were not researched within the tool-call budget.
- Official Gemini Flash-Lite per-token pricing and Gemini API data-use terms are unresolved because of conflicting snippets.
- The local-model benchmark sources are small guide sites reporting mostly vendor numbers. No independent Mac tokens/sec measurement for Qwen3.5-9B, gpt-oss-20b or Qwen3.6-35B-A3B was found.

## 5. Privacy-preserving patterns: on-device redaction, snippets only, consent toggles

### Takeaway
The architecture itself gives the strongest protection: transcription and intent extraction on-device, deterministic email fetching in Swift, and only the minimum snippet sent to a stronger model after explicit consent. Apple PCC (iOS 27) is the most private remote option, and ZDR is the strongest contractual option for Claude.

### Cited Findings
- With the Claude package, "Apple is not in the request path and does not see prompts or responses." Your app decides per session whether to use Claude or the on-device model. — [Claude docs: Apple Foundation Models](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/apple-foundation-models)
- With App Attest, tokens "carry no end-user identity," so per-user logic stays in your app. — [Claude docs: Apple Foundation Models](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/apple-foundation-models)
- PCC is "designed with end-to-end privacy in mind, ensuring that user data is never stored… independently verified by researchers." — [WWDC26 session 319](https://developer.apple.com/videos/play/wwdc2026/319)
- Dynamic Profiles can route specific modes to specific models, for example review on-device "to save on unnecessary server calls." `historyTransform` can apply per-request transcript changes without mutating the stored transcript. — [WWDC26 session 242](https://developer.apple.com/videos/play/wwdc2026/242)
- Claude data retention: 30-day default deletion, no training without permission, and ZDR on request. — [Anthropic Privacy Center](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data); [API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)

### Inferences
- Suggested pattern:
  1. Keep speech-to-text and intent classification on-device.
  2. Fetch the email in Swift.
  3. Redact on-device before any cloud call. The on-device model or `NSDataDetector` / regex could strip addresses, phone numbers and account numbers; replacing names with placeholders is optional.
  4. Send only the subject, sender display name and a truncated body to the cloud model.
  5. Put cloud use behind a per-feature consent toggle ("Use cloud AI for email: Off / Apple PCC / Claude") with a visible indicator when a request leaves the device.
  6. Fall back to on-device when offline or on quota limits. The Claude docs suggest catching `.rateLimited` and falling back to `SystemLanguageModel`.
  - `historyTransform` (iOS 27) could strip email bodies from the transcript before cloud turns.
  - These are design inferences, not quoted vendor guidance.

### Gaps
- I found no Apple- or Anthropic-published reference implementation for on-device PII redaction before cloud LLM calls.
- I did not check Apple's App Review rules on disclosing third-party AI data sharing (guideline 5.1.2(i) updates in 2025/2026).
