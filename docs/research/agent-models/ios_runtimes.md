# On-device LLM runtimes for iPhone (Swift/SwiftUI), as of late 2026

Context: OpenListen targets iOS 26, iPhone 17 Pro (A19 Pro, 12 GB), Swift 6, Xcode 26.x. It needs (a) reliable tool calling in an agent loop and (b) transcript summarization. Research date: 2026-12-25. About 15 tool calls, so coverage is broad but not exhaustive. Dates are given for every figure. Anything I could not verify is marked or moved to Gaps.

## 1. Runtimes: maturity, license, Swift ergonomics, formats, tool calling, constrained decoding, caching, streaming

### Takeaway
For a Swift app that needs tool calling today, **MLX Swift (mlx-swift-lm)** is the most complete native option. It ships per-model tool-call parsers, multi-round tool calling in `ChatSession`, KV-cache and prompt-cache features, and grammar-constrained guided generation, and it releases often (latest 3.33.0, 17 Nov [2026]). **AnyLanguageModel** (Hugging Face, Apache-2.0) is the best abstraction layer if you want Apple's Foundation Models API shape with MLX or llama.cpp underneath. It has one caveat: local backends cannot *force* a tool call. **llama.cpp** (prebuilt XCFramework or mattt/llama.swift) is the most portable option and has GBNF/JSON-schema grammars, but you work against a C API unless you use a wrapper. **LEAP SDK** is deprecated in favor of raw llama.cpp. **LiteRT-LM** has the fastest decode numbers, but its Swift API has been slow to arrive. **Cactus** Swift support is thin, and **ExecuTorch**'s LLM runner is still marked experimental.

### Cited Findings

**MLX Swift / mlx-swift-lm (MLXLLM, MLXLMCommon)**
- Latest release is **3.33.0 (17 Nov)**. It adds a MiniCPM5 tool-call format, Qwen 3.8, LFM2.5 dense/MoE, LFM3, and Nemotron 3.5. Reasoning now streams separately from the answer (`reasoning_content` in `ChatSession`). `RotatingKVCache` gained exact-prefix rewind and pinned-prefix handling. Guided generation now puts the response schema in the prompt, and `GrammarConstraint.freshMatcher()` was added. — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- **3.32.3 (30 Sep)**: "massive improves in draft models, KVCache handling, tool handling". Tool round-trips now record the assistant tool-call message before the tool results. MLXFoundationModels gained multi-round tool calling. Gemma tool params are converted by schema type. A bug where guided generation dropped required properties was fixed. Also added: TurboQuant KV cache compression and a `ChatConventionsProviding` protocol. — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- **3.31.4 (30 Jun)**: type-aware tool-call parsing via tool schemas, stringified JSON args, parser hardening for mixed text/tool output, Gemma 4 tool calls (`GemmaFunctionParser`), a `kvScheme` KV-compression parameter, and an **iOS build fix** (replaced `homeDirectoryForCurrentUser`). — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- **3.31.3 (15 Apr)**: first 3.x release, with **breaking API changes** and an upgrade guide. Adds Gemma 4 (incl. E2B/E4B), fixes Llama 3 tool calling, and fixes prompt-cache round-trips for `ArraysCache`/`MambaCache`. — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- **2.31.3 (01 Apr)**: optional tool-call dispatch and tool-output injection, multiple tool calls in `ChatSession`, and fixes for Qwen3.5 and LFM2 nested-paren arguments. **2.30.6 (18 Feb)**: configurable tool-call parsing for several model formats, Pythonic tool-call output for LFM2.5, and a `tools` parameter on `ChatSession`. — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- MLXLMCommon contains tool-call parsers for Pythonic, XML-function, and MiniMax M2 formats (`Tool/Tool.swift`, `Tool/Parsers/`). The generation stream emits a `.toolCall` event. — [Swift Package Index build log](https://swiftpackageindex.com/builds/FF54EE94-F85C-4181-820D-4A8A33393904); secondary: [clawhub mlx-swift-lm skill](https://clawhub.ai/skills/mlx-swift-lm)
- Rated "easy from Swift" and recommended as the default runtime for general local LLM use on iPhone (blog, 2026-06-02, updated 2026-09-01). — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)
- Apple's WWDC26 session 232, "Run local agentic AI on the Mac using MLX", demos agent loops with tool calling through Python `mlx_lm.server`. Its setup model is `mlx-community/Qwen-3.5-4B-8bit`, and it lists mlx-swift-lm and MLX Swift Examples as resources. It gives no iPhone guidance. — [WWDC26 session 232](https://developer.apple.com/videos/play/wwdc2026/232/)

**AnyLanguageModel (Hugging Face)**
- Apache-2.0. The install example uses `from: "1.5.2"`. It mirrors Apple's Foundation Models API. On-device backends: Apple Foundation Models, Private Cloud Compute, Core ML, MLX, llama.cpp (GGUF), plus a `FoundationLanguageModel` wrapper that also covers Core AI models. Remote backends: Ollama, OpenAI, Anthropic, Gemini. Heavy backends are opt-in SwiftPM traits (`CoreML`, `MLX`, `Llama`). The README warns that a SwiftPM bug with traits can cause "exhausted attempts to resolve the dependencies graph". — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)
- Tool calling works on every provider except Core ML. For Core ML, "nothing parses or runs a tool call". llama.cpp tool calling depends on the model's chat format. **MLX, Ollama, and llama.cpp "can't force a tool call" (`required` is treated like `allowed`).** — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)
- `@Generable` guided generation works on MLX, llama.cpp, and Core ML. Structured streams from these backends yield **one completed snapshot** (no incremental partials). MLX uses a `repetitionPenalty` of 1.1 for structured generation. — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)
- Requires Swift 6.3+ (Xcode 26.4+) and iOS 17+. `FoundationLanguageModel` and `PrivateCloudComputeLanguageModel` need Swift 6.4 / Xcode 27+. Known issue: llama.cpp on Metal can hit an assertion at process exit, which `GGML_METAL_NO_RESIDENCY` avoids. The LiteRT-LM backend was removed in 0.11.0 because its dependency could break builds. — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)
- Sources disagree on when 1.0 shipped: 13 Oct 2026 per a Korean report, 20 Oct 2026 per a German one. — [PyTorch KR](https://discuss.pytorch.kr/t/hugging-face-apple-foundation-models-anylanguagemodel-1-0/12258); [mind-verse](https://www.mind-verse.de/news/anylanguagemodel-1-0-swift-modelle-41fb25a47d12)

**llama.cpp (official XCFramework, llama.swift, LLM.swift)**
- Every llama.cpp release publishes a prebuilt `llama.xcframework` with iOS device and simulator, macOS, visionOS, and tvOS slices. It is Metal-enabled, includes mtmd, and can be used from Swift without building from source. — [llama.cpp docs/xcframework.md](https://raw.githubusercontent.com/ggml-org/llama.cpp/master/docs/xcframework.md)
- `mattt/llama.swift` is a SwiftPM package that re-exports the llama.cpp C API from the precompiled XCFramework and tracks upstream releases (Swift 6.0+, iOS 16+). AnyLanguageModel's `Llama` trait uses it. — [mattt/llama.swift](https://github.com/mattt/llama.swift); [AnyLanguageModel](https://github.com/huggingface/AnyLanguageModel)
- `LLM.swift` (eastriverlee) wraps llama.cpp. It offers function calling via a `Tool` protocol and grammar-constrained JSON via `@Generatable`. — [LLM.swift docs index](https://docsearch.algolia.com/mcp/docs/repo/eastriverlee/llm.swift)
- Liquid AI's docs say llama.cpp supports constraining output to a JSON schema or GBNF grammar, and that upstream llama.cpp parses LFM2/LFM2.5 tool calls. — [Liquid docs: llama.cpp mobile](https://docs.liquid.ai/deployment/on-device/llama-cpp/mobile)
- Building a custom iOS-only XCFramework with mtmd meant patching `build-xcframework.sh` ("Sounds simple, but it ain't so", May 2026). — [DEV, fosteman](https://dev.to/fosteman/local-multimodal-llm-on-ios-with-llamacpp-swift-objc-2jbc)
- Described as "Not flashy, but solid" and valued for GGUF portability (2026-06/09). — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)

**Liquid LEAP SDK**
- The iOS SDK registers `LeapFunction`s on a conversation. Tool calls come back as `MessageResponse.functionCall`. `LFMFunctionCallParser` is the default, and `HermesFunctionCallParser` handles Qwen3/Hermes formats. Requires iOS 17+. — [Liquid docs: function calling](https://docs.liquid.ai/deployment/on-device/sdk/function-calling)
- **Superseded.** Liquid's migration page calls LEAP a KMP wrapper around llama.cpp, says "everything it did is available directly from llama.cpp", and tells developers to replace the LeapSDK Swift package with `llama.xcframework` and call the C API. — [Liquid: migrating from LEAP SDK](https://docs.liquid.ai/deployment/on-device/llama-cpp/migrating-from-leap-sdk)

**Google LiteRT-LM**
- Fastest decode in one iPhone 17 Pro comparison (Gemma 4 E2B). The author says "The Swift API was in development for ages", and the runtime had **no max-output-tokens API** (it generates to EOS). — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)
- Hugging Face removed its LiteRT-LM backend from AnyLanguageModel (0.11.0) because the dependency "could prevent builds even when the backend was disabled". — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)

**Cactus**
- Swift SDK: you build an xcframework (`cactus build --apple`) and copy in `Cactus.swift`. Requirements: iOS 14+ and Swift 5.7+. The engine exposes OpenAI-compatible chat, tool calling, embeddings, and more. — [Cactus Apple docs](https://docs.cactuscompute.com/apple)
- InfoQ (Dec 2025, older) reported that native Swift support was "minimal" and lagged other SDKs, and suggested KMP bindings for iOS. — [InfoQ](https://www.infoq.com/news/2025/12/cactus-on-device-inference)
- Quality risk: on iPhone 17 Pro, Cactus's newer default CQ4 Gemma 4 E2B build scored **3% on GSM8K**, against **87%** for the older build, at the same speed (2026-07-29). — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)

**ExecuTorch (PyTorch)**
- The iOS LLM runner is exposed in Swift as `TextRunner` with a token callback. The docs mark the LLM runner APIs as **experimental**. Requires iOS 17+. Apple backends are Core ML and MLX. — [ExecuTorch run-on-iOS (stable)](https://docs.pytorch.org/executorch/stable/llm/run-on-ios.html); [using ExecuTorch on iOS 1.6](https://docs.pytorch.org/executorch/1.6/using-executorch-ios.html)
- The MLX delegate supports Llama 3.2 1B, Qwen 3 (0.6B/1.7B/4B), Phi-4 mini, and Gemma 3. — [PyTorch blog: ExecuTorch MLX delegate](https://pytorch.org/blog/running-pytorch-models-on-apple-silicon-gpus-with-the-executorch-mlx-delegate/)

**Core ML / Apple "Core AI"**
- One benchmark repo calls "Apple Core AI" the Core ML successor in **iOS 27 / macOS 27**. Apple's `coreai-models` 0.2.0 needed a local patch to compile with Xcode 27. — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)
- Core ML/ANE LLM inference has a long first load (ANE compilation) and was slowest on decode in the iPhone comparison. — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)
- In AnyLanguageModel, the Core ML backend (via swift-transformers) renders tools into the template but never parses or executes tool calls, and it reports zero cached tokens. — [AnyLanguageModel README](https://github.com/huggingface/AnyLanguageModel)

### Inferences
- The mlx-swift-lm release page shows month and day without a year. The sequence (Gemma 4 support in 3.31.3, Qwen 3.8 in 3.33.0) puts these releases in 2026. Its weekly-to-monthly cadence and the 3.x breaking changes mean the dependency should be pinned to an exact version.
- For OpenListen's agent loop, the most robust stack on iOS 26 is mlx-swift-lm's `ChatSession` with tools plus `GrammarConstraint`-backed guided generation, or AnyLanguageModel with the MLX trait if the existing code already uses `FoundationModels` types. Because local backends can't force a tool call, the app should validate output and retry, or use guided generation (`@Generable`) to make the model emit a "next action" JSON instead of relying on native tool-call tokens.
- Core AI is iOS 27+, so it does not apply while the project must stay on Xcode 26.x / iOS 26.

### Gaps
- I did not confirm licenses from repo LICENSE files for MLX Swift, llama.cpp, LiteRT-LM, ExecuTorch, or Cactus. MLX and llama.cpp are widely known to be MIT, and ExecuTorch to be BSD-style, but this session did not verify any of them.
- I could not confirm whether mlx-swift-lm's `GrammarConstraint` performs true token-level JSON-schema masking (an outlines/xgrammar-like matcher) or a lighter check. The release note only says the schema is "in prompt" plus a `freshMatcher()` API.
- I found no current documentation on a native Swift API for LiteRT-LM / MediaPipe LLM Inference on iOS.
- I could not confirm a tool-calling method in Cactus's Swift wrapper.
- The llama.cpp C-level `json_schema` → grammar API was not verified from primary docs (only via Liquid's docs and LLM.swift).

## 2. Performance on iPhone (tok/s, TTFT, memory, thermals)

### Takeaway
On an iPhone 17 Pro, 1–2B 4-bit models decode at roughly **40–70 tok/s**. MLX beats llama.cpp by about 25–55%, and LiteRT-LM is fastest on Gemma 4 E2B. Decode speed falls as context grows and **under sustained load (about 40–45% drop over 10 minutes)**. I found **no published iPhone numbers for 3B/4B/8B models, and none for TTFT at 2–3K token prompts**.

### Cited Findings
- **iPhone 17 Pro, iOS 26.4.2, decode tok/s (median of 3 cold runs, 128 tokens; post 2026-06-02, updated 2026-09-01)**: Gemma 4 E2B: LiteRT-LM 55.4, MLX 47.5, llama.cpp 37.8, Core ML/ANE 33.4. Qwen 3.5 2B: MLX 61.2, llama.cpp 39.1, Core ML/ANE 27.9. **Peak memory**: Gemma 4 E2B: MLX 2,900 MB, llama.cpp 3,156 MB, LiteRT-LM 641 MB, Core ML 1,187 MB. Qwen 3.5 2B: MLX 1,279 MB, llama.cpp 1,479 MB. — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)
- **iPhone 17 Pro, July 2026 sessions (warm medians unless noted)**: Gemma 4 E2B: LiteRT-LM 61.1 (497 MB), MLX 4-bit PTQ 49.1 (3,010 MB, GSM8K 84%), MLX QAT int4 36.0 (GSM8K 91%), Core AI int4 47.1, llama.cpp Q4_K_M 38.8 (191 MB mmap, GSM8K 76%), Cactus CQ4 50.6 cold. **Qwen3-1.7B (2026-07-13)**: Core AI 67.6, MLX 65.1, LiteRT-LM 49.3 tok/s. — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)
- **Thermal / sustained load (10-minute runs, unplugged, July 2026)**: LiteRT-LM dropped from 57.1 to 35.4 tok/s, and MLX 4-bit from 45.7 to 25.1 tok/s (first 5 s vs last 10%). — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)
- **iPhone 17 Pro, iOS 26.3 RC, MLX (2026-02-08), medium prompt (~279 in / 256 out), p50**: Qwen3 0.6B 62.2 tok/s (TTFT 163 ms); LFM2.5 1.2B 4-bit 59.7 (244 ms); Llama 3.2 1B 4-bit 58.1 (253 ms); Gemma 3 1B QAT 37.1 (693 ms); **Qwen3 1.7B 4-bit 39.5 tok/s (TTFT 360 ms)**. — [Ricky Takkar blog](https://rickytakkar.com/blog_russet_mlx_benchmark.html)
- In the same study, TTFT for LFM2.5 4-bit went from 90 ms (~47 tokens) to 244 ms (~279) to **606 ms (~690 tokens)**. Gemma 3 1B went from 407 ms to 1,330 ms at ~690 tokens. Qwen3 0.6B decode fell from 69.7 (short) to 43.4 (long) tok/s. "Context length hurts iPhone far more than iPad." 6-bit decoded 21–27% slower than 4-bit. The author estimates real-app throughput is 10–15% below raw TPS. — [Ricky Takkar blog](https://rickytakkar.com/blog_russet_mlx_benchmark.html)
- That study excluded Qwen3 4B and Llama 3.2 3B as too risky for jetsam limits. It reports jetsam kills at roughly **50–67% of total RAM** (on 12 GB devices, without the increased-memory entitlement as far as stated). — [Ricky Takkar blog](https://rickytakkar.com/blog_russet_mlx_benchmark.html)
- An iPhone 18 Pro (iOS 27.2) completed a run on 2026-11-12, but no numbers were published. — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)

### Inferences
- Linear extrapolation from the TTFT growth above (~0.6 s at ~690 tokens for a 1.2B model) suggests a 2–3K-token transcript prompt would take roughly **2–3 s TTFT for 1–2B models and more for 4B**. This is an estimate, not a measurement. Prefill on A19 Pro GPU is likely compute-bound and scales roughly with parameter count.
- 4B at 4-bit (~2.3–2.5 GB weights) should fit within a 12 GB iPhone's default limit, and decode probably lands around 20–30 tok/s (extrapolated, unverified). 8B 4-bit (~4.5–5 GB weights plus KV cache) is plausible only with the increased-memory entitlement and would be slow and hot.
- Thermal throttling of about 40% within 10 minutes means long agent loops should keep prompts short (prompt caching or `RotatingKVCache` prefix pinning) and avoid repeatedly re-prefilling the full transcript.

### Gaps
- I found no measured iPhone figures for 3B/4B/8B 4-bit models on MLX or llama.cpp, no prefill tok/s figures, and no TTFT at 2–3K tokens.
- I found no A17 Pro or A18 Pro numbers. A "MLX vs GGUF on an A17 Pro" post exists but I did not fetch it: [Nimbus8 blog](https://trynimbus.org/blog/mlx-vs-gguf-on-a17-pro).
- MLX's surprisingly high peak memory for Gemma 4 E2B (~3 GB vs ~0.5 GB for LiteRT-LM) is unexplained. It may come from Gemma 4's per-layer embeddings or from MLX cache defaults.

## 3. iOS constraints: memory entitlement, Personal Team, background execution, GPU in background

### Takeaway
`com.apple.developer.kernel.increased-memory-limit` raises the per-app limit only on "supported devices", and apps must degrade gracefully. Whether a **free Personal Team** can use it is **not authoritatively documented**. **Background GPU (Metal) is not available on iPhone** even with iOS 26's `BGContinuedProcessingTask`, so LLM inference with Metal must run in the foreground (or on a much slower CPU path).

### Cited Findings
- Apple's docs describe the increased-memory entitlement as "A Boolean value that indicates whether core features of your app may perform better with a higher memory limit on supported devices… make sure your app still behaves correctly if additional memory isn't available. An increased memory limit is only available on some device models. Call `os_proc_available_memory`…". Available on iOS/iPadOS 15+. — [Apple: increased-memory-limit](https://developer.apple.com/tutorials/data/documentation/bundleresources/entitlements/com.apple.developer.kernel.increased-memory-limit.md)
- An Apple Developer Forums thread asks exactly which memory entitlements an independent or free developer can use. I could not read it (HTTP 429), and search snippets showed no official answer. — [Apple Forums 858620](https://developer.apple.com/forums/thread/858620)
- Unofficial notes from one GitHub project say a Personal Team build on device works for them. They also say SideStore with a free Apple ID does not enable the entitlement by default, and that the entitlement is attached to the App ID. — [NX2Apple ENTITLEMENTS.md](https://raw.githubusercontent.com/LNPANDY/NX2Apple/master/ENTITLEMENTS.md)
- Developers have reported crashes despite having the entitlement, and that adding it did not raise the limit. — [Apple Forums 770868](https://developer.apple.com/forums/thread/770868); [Apple Forums 740831](https://developer.apple.com/forums/thread/740831)
- On the background GPU: an Apple DTS engineer said background GPU access "is not available" on iPhone. Even with the `continued-processing.gpu` entitlement, `BGTaskScheduler.supportedResources` lacks `.gpu` on an iPhone 16 Pro Max on iOS 26. — [Apple Forums 816774](https://developer.apple.com/forums/thread/816774); [Apple Forums 802789](https://developer.apple.com/forums/thread/802789); [entitlement doc](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.gpu.md)
- whisper.cpp on iOS 26.2: in-flight Metal command buffers are aborted when the app backgrounds without the BG GPU resource, which crashes the app. The workaround is CPU-only contexts in the background. — [whisper.cpp #3531](https://github.com/ggml-org/whisper.cpp/issues/3531)
- CPU/ML work in a `BGContinuedProcessingTask` ran 4–5× slower in the background. DTS said that if it's Metal, "there isn't a lot you can do". — [Apple Forums 807957](https://developer.apple.com/forums/thread/807957)
- Model storage: Gemma 4 E2B GGUF Q4_K_M mmaps about 191 MB resident, and Qwen3 1.7B MLX 4-bit is about 984 MB on disk. — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench); [Ricky Takkar blog](https://rickytakkar.com/blog_russet_mlx_benchmark.html)

### Inferences
- OpenListen should run agent and summarization jobs only while the app is in the foreground, or queue them until foreground. When the scene goes to background it should stop or cancel generation explicitly, so it doesn't crash on aborted Metal command buffers. Background summarization of transcripts would need a CPU fallback (llama.cpp CPU), which is much slower.
- Developers should check `os_proc_available_memory()` at runtime before loading a model, and choose the model size dynamically.

### Gaps
- I found no authoritative statement on whether `increased-memory-limit` or `extended-virtual-addressing` work with a free Personal Team. Test this empirically on the device with `os_proc_available_memory()`.
- I found no published default per-app memory limit for iPhone 17 Pro (12 GB) with and without the entitlement. The only figure is a community "~50–67% of RAM" jetsam estimate.

## 4. Open-source iOS apps doing local agentic tool calling, and lessons

### Takeaway
There are few open-source iPhone apps with local tool-calling agents. **PongChat** (MLX, tool calling) is the closest reference. Library-level references are mlx-swift-examples' `llm-tool`, LLM.swift, LocalLLMClient, and SwiftMCP's OpenAI-style bridge for MLX. The main lessons from benchmarks: keep contexts short on iPhone, prefer 4-bit, check quantized builds for quality (not just speed), and expect throttling.

### Cited Findings
- **PongChat (PingCompany/pong)**: an offline chat agent for iPhone, iPad, and Mac that runs MLX models with tool calling (web search, open URL via Safari). Requires iOS 18+, Xcode 16+, Swift 6. — [GitHub: PingCompany/pong](https://github.com/PingCompany/pong)
- **SwiftMCP (compiler-inc)**: an MCP client for iOS/macOS with an OpenAI-compatible function-calling bridge that supports local MLX models. — [GitHub: SwiftMCP](https://github.com/compiler-inc/SwiftMCP)
- **LocalLLMClient (tattn)**: MIT-licensed Swift package with llama.cpp and MLX backends and an example app. — [DEV: LocalLLMClient](https://dev.to/tattn/localllmclient-a-swift-package-for-local-llms-using-llamacpp-and-mlx-1bcp)
- **LocalAgent (Contexter)**: a Swift runtime for offline function-calling models on macOS and iOS, with an OpenAI function-calling-shaped endpoint. — [GitHub: LocalAgent](https://github.com/Contexter/LocalAgent)
- **mlx-swift-examples `llm-tool`**: a CLI reference for MLX Swift LLM usage. — [llm-tool README](https://fr.github.com/ml-explore/mlx-swift-examples/blob/main/Tools/llm-tool/README.md)
- Lesson: quantization or build choice can silently destroy reasoning quality (Cactus CQ4 3% vs 87% GSM8K at the same speed), and QAT beats PTQ on quality (MLX 91% vs 84%) at lower speed. — [apple-silicon-llm-bench](https://github.com/john-rocky/apple-silicon-llm-bench)
- Lesson: architecture matters more than size on mobile, and LFM2.5 1.2B was fastest overall. Prefer 4-bit over 6-bit. Manage context aggressively on iPhone. — [Ricky Takkar blog](https://rickytakkar.com/blog_russet_mlx_benchmark.html)
- Lesson: the mlx-swift-lm tool-call history ordering bug (assistant tool-call message recorded after tool results) was fixed only in 3.32.3 (30 Sep). Earlier versions can corrupt multi-turn agent transcripts. — [mlx-swift-lm releases](https://github.com/ml-explore/mlx-swift-lm/releases)
- Lesson: Swift integration pitfalls reported across runtimes: git-LFS, SwiftPM unsafe-flags, and `@preconcurrency` issues. — [john-rocky, DEV](https://dev.to/john-rocky/on-device-llm-on-iphone-which-runtime-is-fastest-mlx-vs-llamacpp-vs-litert-lm-vs-coreml-1b42)

### Inferences
- The most practical path for OpenListen is mlx-swift-lm ≥ 3.32.3 (ideally 3.33.0) with a model whose tool-call format has a dedicated parser (Qwen3/3.5 Hermes-XML, LFM2.5 Pythonic, Gemma 4). A small, fixed tool set and a strict JSON "action" schema enforced via guided generation would make up for the inability to force tool calls.

### Gaps
- I did not open PongChat, LocalAgent, or SwiftMCP to check licenses, maintenance activity, or their tool-loop reliability, and found no written post-mortems from iOS apps on local agent reliability.
