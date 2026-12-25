# Memory architectures for a personal lifelogging AI, and how to build one on an iPhone with small models

Researcher notes for OpenListen (iPhone 17 Pro, 12 GB RAM, iOS 26–27; today: SQLite FTS5 keyword store over conversations/facts/people/notes/to-dos, Apple Foundation Model ~3B / 4K context, LFM 1.7B via MLX 32K context foreground only). Date of research: 25 Dec 2026. Tool budget was about 15 calls, so some items rest on primary-source abstracts or my prior knowledge of the papers. Those are marked **[not re-verified this session]** and the writer should treat them as lower confidence.

## Q1. Open-source memory systems: data model, consolidation, contradictions, forgetting, retrieval, benchmarks, cloud dependence

### Takeaway
Every leading system works the same basic way. An LLM extracts short facts from the raw conversation, compares each new fact with the top-k similar existing memories, and then chooses ADD, UPDATE, DELETE or NOOP. The temporal-graph variants (Zep/Graphiti, Mem0g) mark old facts invalid instead of deleting them. Retrieval is hybrid (vector + BM25 + graph), followed by reranking. All published numbers come from GPT-4o-mini/GPT-4o pipelines, and vendors dispute each other's benchmark comparisons. No system has published results for a 1–3B on-device extractor.

### Cited Findings

**Mem0 / Mem0g (paper arXiv 2504.19413, submitted 28 Apr 2025)**
- Extraction input is a global conversation summary (refreshed asynchronously), the last m=10 messages, and the new message pair. The LLM outputs candidate "salient facts" — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- Update step: for each candidate fact, retrieve the top s=10 similar memories by embedding. The LLM then picks ADD / UPDATE / DELETE / NOOP through a tool call, with no separate classifier — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- Mem0g (graph variant): an LLM extracts typed entities and (source, relation, destination) triplets. Nodes are matched by embedding similarity above a threshold. A conflict resolver **marks outdated relations invalid rather than deleting them**. Retrieval combines entity-centric subgraph traversal with semantic matching against triplets. Stored in Neo4j — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- All LLM operations use GPT-4o-mini. Mem0's own embedding model is not named; the baselines use OpenAI text-embedding-3-small — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- LoCoMo LLM-as-Judge (J), mean of 10 runs: **Full-context 72.90%**, Mem0g 68.44%, Mem0 66.88%, Zep 65.99%, best RAG (k=2, 256-token chunks) 60.97%, LangMem 58.10%, OpenAI memory 52.90%, A-Mem 48.38%. p95 total latency: Mem0 1.44 s, Mem0g 2.59 s, Zep 2.93 s, LangMem 60.4 s, full-context 17.1 s. Tokens: Mem0 ~1.8k, Mem0g ~3.6k, full-context ~26k — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- The abstract claims "26% relative improvement over OpenAI" and "91% lower p95 latency"; Section 4.3 says 92%, an internal inconsistency — [Mem0 abstract](https://arxiv.org/abs/2504.19413); [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- Memory footprint: ~7k tokens (Mem0), ~14k (Mem0g), >600k (Zep) — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- **DISPUTED:** Zep says Mem0 ran Zep incorrectly. Both speakers were labelled as "user", timestamps were appended to the message text instead of set in `created_at`, and searches ran sequentially. Zep's own rerun gives **75.14% ± 0.17 J** (vs 65.99% reported by Mem0) and p95 search latency of 0.632 s. Zep's post is dated 6 May 2025 — [Zep blog](https://www.getzep.com/blog/lies-damn-lies-statistics-is-mem0-really-sota-in-agent-memory/)
- Zep's criticisms of LoCoMo itself: conversations are only ~16k–26k tokens, so full-context (~73%) beats every memory system. There are no knowledge-update questions, category 5 has no ground truth, some questions attribute statements to the wrong speaker, and some are ambiguous — [Zep blog](https://www.getzep.com/blog/lies-damn-lies-statistics-is-mem0-really-sota-in-agent-memory/)

**Zep / Graphiti (paper arXiv 2501.13956, submitted 20 Jan 2025)**
- The graph has three tiers. **Episode subgraph:** raw messages/text/JSON, kept as a non-lossy source. **Semantic entity subgraph:** entities and fact edges extracted from episodes. **Community subgraph:** clusters of entities with summaries, built with label propagation — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- **Bi-temporal edges** carry four timestamps. `t'created` and `t'expired` record when the system learned or retired the fact. `t_valid` and `t_invalid` record when the fact was true in the world — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Contradictions: an LLM compares a new edge with semantically related existing edges. On a temporally overlapping contradiction it sets the old edge's `t_invalid` to the new edge's `t_valid`, so new information wins and history is kept — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Entity resolution: entity names are embedded (1024-d) and searched by cosine similarity plus full-text search, then an LLM decides whether two entities are duplicates. Fact dedup only compares edges between the same entity pair. Extraction uses the current message plus the last 4 messages — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Retrieval: cosine, BM25 (Lucene) and n-hop BFS, then a reranker: RRF, MMR, episode-mentions frequency, node distance, or cross-encoder (the most expensive) — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Models: BGE-m3 for embeddings and reranking, gpt-4o-mini for graph construction — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- LongMemEval_S (~115k-token histories): gpt-4o-mini goes from 55.4% (full context, 31.3 s) to **63.8%** (Zep, 3.2 s, 1.6k context tokens); gpt-4o goes from 60.2% to **71.2%**. DMR: 94.8% vs MemGPT 93.4% — [Zep paper HTML](https://arxiv.org/html/2501.13956); [Zep abstract](https://arxiv.org/abs/2501.13956)
- Zep **does worse** on single-session-assistant questions (gpt-4o 94.6% → 80.4%; gpt-4o-mini 81.8% → 75.0%) and on knowledge-update with gpt-4o-mini (76.9% → 74.4%). The paper says weaker models may struggle with the temporal data. The "18.5%" headline is ~18.3% computed from the table — [Zep paper HTML](https://arxiv.org/html/2501.13956)

**Letta / MemGPT**
- Memory tiers: in-context "core" memory (system prompt, read-write memory blocks, recent messages) and out-of-context memory. **Recall** memory holds the raw history (persisted automatically). **Archival** memory is long-term semantic storage searched with the `archival_memory_search` tool — [Letta docs, MemGPT architecture](https://docs.letta.com/guides/agents/architectures/memgpt); [Letta blog: agent memory](https://www.letta.com/blog/agent-memory)
- **Sleep-time agents** (Apr 2025): Letta creates a primary agent plus a sleep-time agent that rewrites the in-context memory blocks asynchronously, outside the user's turn. The sleep-time compute paper reports ~5× less test-time compute at matched accuracy on modified benchmarks — [Letta blog: sleep-time compute, 21 Apr 2025](https://letta.com/blog/sleep-time-compute)
- `memgpt_v2_agent` is now deprecated in favour of a newer default architecture with a unified recall tool. Secondary sources mention a move toward a git-backed "MemFS" (not confirmed in primary docs this session) — [Letta legacy docs](https://docs.letta.com/guides/legacy/memgpt-agents-legacy); [Latent Space wiki](https://latent.space/wiki/letta-ai-558a42a5/)

**A-MEM (arXiv 2502.12110) and MemoryOS (arXiv 2506.06326)**
- A-MEM is Zettelkasten-inspired. Each memory is an atomic note with LLM-generated keywords, tags and context, and the LLM creates links to related notes. When a new note arrives, the LLM can rewrite ("evolve") the attributes of older linked notes. It reports LoCoMo F1/BLEU-1 across several foundation models, including small open models — [A-MEM HTML v9](https://arxiv.org/html/2502.12110v9). A third-party survey says A-MEM beats MemGPT and other baselines on LoCoMo for every non-GPT model — [survey arXiv 2606.24937](https://arxiv.org/pdf/2606.24937). **Contradicted by** Mem0's rerun, where A-Mem scored the lowest J (48.38%) — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- MemoryOS: hierarchical short-, mid- and long-term storage with segmented paging, **heat-based eviction** from the mid tier, and a persona module. It reports +49.11% F1 and +46.18% BLEU-1 on average over baselines on LoCoMo with gpt-4o-mini. Its authors say A-MEM's multi-step link generation adds latency and error accumulation. Self-reported; some baseline numbers are their own reruns — [MemoryOS PDF](https://arxiv.org/pdf/2506.06326)

**Omi (open-source wearable, closest analogue to OpenListen)**
- After each conversation, the backend generates a title, overview and category, then extracts "memories" about the user. It skips mundane details and near-duplicates. Each memory is short (~15 words) and keeps a link to its source conversation — [Omi docs: storing conversations](https://docs.omi.me/doc/developer/backend/StoringConversations); [Omi docs index](https://docs.omi.me/llms.txt)
- The backend is Python/FastAPI with LangChain/LangGraph, running server-side after cloud transcription. The apps, backend, firmware and hardware are open source — [DeepWiki summary of basedhardware/omi](https://deepwiki.com/basedhardware/omi) (secondary)
- Apps can import raw text (Omi extracts memories from it) or explicit memory objects — [Omi Import docs](https://docs.omi.me/doc/developer/apps/Import.md)

**Not verified this session:** LangMem, Cognee, Supermemory (see Gaps).

### Inferences
- **Core pattern for OpenListen:** episodes (transcript segments with conversation id + audio time span) are the ground truth. Facts, entities and edges are derived records that always point back to episodes. This is Graphiti's "non-lossy episode subgraph" and Omi's "memory keeps a link to its conversation". It is what makes cited answers possible.
- **Invalidate rather than delete.** Mem0g and Graphiti both keep history with validity intervals. For a lifelog ("where did I work in March?") this matters more than for a chatbot. A `valid_from / valid_to / superseded_by` set of columns in SQLite captures most of the benefit without a graph database.
- **Mem0's update loop works for small models.** "Retrieve top-10 similar facts, then pick one of 4 operations" is a constrained classification task with short context. It fits Apple's 4K-context model with guided generation (`@Generable` enum output) far better than Graphiti's multi-call entity/edge/community pipeline.
- **Keep raw history.** Full-context beat every memory system on LoCoMo, and Zep lost on "what did the assistant say" questions. Extracted facts lose information, so the store must keep the raw transcript and search it directly. Facts are an index, not a replacement.
- **Consolidate offline.** Letta's sleep-time agent is the right shape for an iPhone: run consolidation on charger/overnight in a BGProcessingTask, not inline while recording.

### Gaps
- **LangMem, Cognee, Supermemory:** no primary-source data model or benchmark gathered this session (budget). LangMem's LoCoMo J of 58.10% and 60 s p95 come only from Mem0's paper.
- **Licenses not verified this session.** My understanding is that mem0, Graphiti and Letta are Apache-2.0 and Omi is MIT. Check the GitHub LICENSE files before relying on this.
- **Small models:** no system publishes results with a ≤3B on-device model as the extractor/updater. Every number above uses GPT-4o-class models.
- **Forgetting/decay:** I found no explicit time-decay mechanism in Mem0, Zep or Letta. MemoryOS uses heat-based eviction.

## Q2. Papers and benchmarks: what retrieval strategies win, and how small models fare

### Takeaway
LongMemEval is the benchmark that best matches a lifelog. Its main findings: index at round/turn granularity, add extracted facts to the retrieval *keys* (not as a replacement for values), expand queries with a time range, and have the reader take notes before answering. Each step gave several points of recall or accuracy. Small (8B) readers lose more from long contexts and degrade sharply above ~3k retrieved tokens, and an 8B model used for time-range query expansion actually *hurt* recall.

### Cited Findings

**LongMemEval (arXiv 2410.10813, ICLR 2025)**
- 500 questions testing five abilities: information extraction, multi-session reasoning, temporal reasoning, knowledge updates, and abstention — [LongMemEval abstract](https://arxiv.org/abs/2410.10813)
- GPT-4o long-context: oracle 0.870 vs LongMemEval_S 0.606 (−30%). Llama 3.1 8B: oracle 0.710 vs S 0.454 (−36%), or 0.420 with Chain-of-Note (−41%). The paper reports long-context LLMs dropping 30–60% overall — [LongMemEval HTML](https://arxiv.org/html/2410.10813)
- **Value granularity:** splitting sessions into rounds improves reading. Replacing raw values with summaries or facts *hurts* QA through information loss, except for multi-session reasoning, where fact decomposition helps — [LongMemEval HTML](https://arxiv.org/html/2410.10813)
- **Fact-augmented keys:** index each value under key = value + extracted user facts. This gives on average +9.4% recall@k and +5.4% final accuracy. Example, Recall@5: rounds 0.582 → 0.644, sessions 0.706 → 0.732 — [LongMemEval HTML](https://arxiv.org/html/2410.10813)
- **Time-aware query expansion:** an LLM infers a time range from the question and filters candidates. This gives +11.3% recall (rounds) and +6.8% (sessions); round Recall@10 goes 0.550 → 0.722 with GPT-4o as the expander. **With Llama 3.1 8B as the expander, Recall@5 fell from 0.421 to 0.384** — [LongMemEval HTML](https://arxiv.org/html/2410.10813)
- Retriever: Stella V5 1.5B dense, chosen for MTEB performance. (BM25/Contriever comparisons are in an appendix not read this session) — [LongMemEval HTML](https://arxiv.org/html/2410.10813)
- **Reading strategy:** Chain-of-Note plus JSON-formatted retrieved items improves accuracy by up to ~10 absolute points under oracle retrieval. CoN is not uniformly helpful (Llama 3.1 70B full-history fell 0.334 → 0.286). Llama 3.1 8B "drops sharply beyond 3k retrieved tokens" — [LongMemEval HTML](https://arxiv.org/html/2410.10813)

**LoCoMo (arXiv 2402.17753)** — very long two-person, multi-session dialogues with QA categories (single-hop, multi-hop, temporal, open-domain, adversarial), event summarization and multimodal dialogue tasks **[details not re-verified this session]** — [LoCoMo abstract](https://arxiv.org/abs/2402.17753). Weaknesses (short enough to fit in context, no knowledge-update questions, unanswerable category 5, speaker misattribution) — [Zep blog, 6 May 2025](https://www.getzep.com/blog/lies-damn-lies-statistics-is-mem0-really-sota-in-agent-memory/)

**Generative Agents (arXiv 2304.03442)** — every observation goes into a timestamped memory stream. Retrieval scores each memory as a weighted sum of recency (exponential decay since last access), importance (LLM-rated 1–10 when written) and relevance (embedding cosine). When the summed importance of recent events passes a threshold, the agent writes "reflections" (higher-level inferences that cite the memories they came from) back into the stream **[from my knowledge of the paper; not re-fetched]** — [Generative Agents](https://arxiv.org/abs/2304.03442)

**MemoryBank (arXiv 2305.10250)** — Ebbinghaus-style forgetting: retention R = e^(−t/S). Memory strength S increases each time a memory is recalled, so frequently used memories persist. Also builds daily/global event summaries and a user-personality profile **[from my knowledge of the paper; not re-fetched]** — [MemoryBank](https://arxiv.org/abs/2305.10250)

**EgoLife (arXiv 2503.03803, CVPR 2025)** — six people wore Meta Aria glasses for a week of shared living. EgoLifeQA asks long-horizon life-assistant questions, and the EgoButler system pairs a captioning model (EgoGPT) with a retrieval module (EgoRAG) over the day-scale log **[from my knowledge; not re-fetched]** — [EgoLife](https://arxiv.org/abs/2503.03803)

### Inferences
- **Indexing recipe for OpenListen:**
  - Index each transcript turn/segment (round granularity) with its speaker and audio timestamps.
  - Store a second key that concatenates the segment with the facts extracted from it (fact-augmented keys).
  - Index the conversation-level summary separately for coarse recall.
  - Never answer from facts alone; always pull the underlying segments.
- **Time handling should be mostly deterministic, not LLM-driven.** The 8B expander made LongMemEval recall worse, so a 3B model would likely be no better. Parse dates in Swift ("last Tuesday", "in March", "yesterday morning") using `NSDataDetector` and the user's calendar, and use the LLM only as a fallback. Then filter by `started_at` in SQL. This inference is mine and is untested.
- **Context budget:** the 8B cliff above ~3k retrieved tokens suggests keeping the Apple 3B model's retrieved context to roughly 1.5–2.5k tokens of compact, JSON-formatted snippets. LFM 1.7B's 32K window does not mean it can *use* 32K well.
- Generative Agents' importance score and MemoryBank's reinforcement-on-recall give a cheap decay signal for ranking. In a lifelog, nothing should actually be deleted.

### Gaps
- 2025–2026 lifelog QA work beyond EgoLife (Ego4D Episodic Memory NLQ, newer personal-memory benchmarks such as MemoryAgentBench or LoCoMo successors) was not researched this session.
- No benchmark numbers for 1–3B readers or extractors on LongMemEval/LoCoMo were found. Llama 3.1 8B is the smallest model with figures.
- BM25 vs dense vs hybrid comparisons inside LongMemEval (its Appendix E.2) were not read.

## Q3. People/entity memory: diarization, voice-to-contact linking, name merging, relationship context

### Takeaway
Graphiti's entity-resolution recipe (embed the name, also do a full-text match, then let the LLM decide if it is a duplicate, scoped to candidates) is the best-documented pattern and ports directly. I found no primary sources this session on linking a diarized voice to a contact. That part has to be designed from first principles.

### Cited Findings
- Graphiti dedups entities by searching embedded names (cosine) plus full-text, then asking an LLM whether the new node is a duplicate. Fact dedup is restricted to edges between the same two entities — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Mem0g matches entities to existing nodes by embedding similarity above a threshold. Relationships are triplets, and outdated ones are marked invalid — [Mem0 paper HTML](https://arxiv.org/html/2504.19413)
- MemoryOS keeps a persona module (user profile plus user knowledge, and agent traits) separate from episodic memory — [MemoryOS PDF](https://arxiv.org/pdf/2506.06326)
- LoCoMo contains questions that attribute statements to the wrong speaker, which shows how much speaker attribution matters in multi-party memory QA — [Zep blog](https://www.getzep.com/blog/lies-damn-lies-statistics-is-mem0-really-sota-in-agent-memory/)

### Inferences
- **Proposed person model** (my design, not sourced):
  - `person` table: canonical name, contact identifier, aliases[], voiceprint centroid(s), first/last seen.
  - `mention` table: person ↔ segment, with role (speaker / mentioned).
  - Relationship edges with validity intervals, e.g. "Priya — manager of user — valid 2026-03 →".
- **Alias merging:** use a cheap candidate step (normalised string, nickname table, phonetic key, plus embedding of "name + context"), then a small-model yes/no with guided generation over at most 5 candidates. That is Graphiti's pattern shrunk down.
- **Voice-to-contact linking:**
  - Keep speaker-embedding centroids per diarized cluster.
  - Have the user confirm once ("Is this Priya?").
  - Then auto-link future clusters above a cosine threshold.
  - Never auto-merge two named people without confirmation.

### Gaps
- No primary sources gathered this session on on-device speaker embedding models for iOS (e.g. pyannote or WeSpeaker ports to Core ML, or Apple's own diarization in SpeechAnalyzer), nor on voice-to-contact linking accuracy. A separate follow-up is needed.

## Q4. On-device implementation: embeddings, vector search in SQLite, hybrid ranking, background limits

### Takeaway
EmbeddingGemma-300M (768-d with Matryoshka truncation to 128–512, 2K context, quantized checkpoints) is the best-documented small embedder for on-device use. Apple's NLContextualEmbedding is free and built in, but it outputs per-token vectors (512-d on iOS) that you must pool yourself, and Apple publishes no retrieval benchmark for it. At lifelog scale (a few hundred thousand segments), brute-force search over int8 or Matryoshka-truncated vectors in SQLite is fast enough, so ANN is optional. Fuse FTS5 BM25 and vector results with RRF. Background GPU access is an entitlement that iPhones did not actually receive on iOS 26, so plan for CPU-only background embedding or charger-time foreground/BGProcessing work.

### Cited Findings

**Embedding models**
- **EmbeddingGemma-300M:**
  - ~300M params, 768-d with MRL truncation to 512/256/128, max 2048 tokens.
  - MTEB English v2 69.67 at 768d, 68.37 at 256d, 66.66 at 128d; Multilingual v2 61.15.
  - QAT Q4_0 and Q8_0 checkpoints lose ≤0.5 points (English v2: 69.31 for Q4_0).
  - Needs task prefixes (`task: search result | query: …` and `title: none | text: …`).
  - **Does not support float16 activations** (use fp32 or bf16), which matters for ANE/Core ML conversion.
  - Gemma license, not OSI. The paper is dated 24 Sep 2025.
  - Source: [HF model card](https://huggingface.co/google/embeddinggemma-300m)
- **Qwen3-Embedding-0.6B:**
  - Up to 1024-d, with user-defined dimensions from 32 to 1024. Multilingual MTEB mean about 64.33 per a third-party catalog; the 70.58 headline belongs to the 8B model — [Qwen model card](https://huggingface.co/Qwen/Qwen3-Embedding-0.6B); [Accenture catalog](https://sdk.airefinery.accenture.com/distiller/model_catalog/Embedding/Qwen/Qwen3-Embedding-0.6B/)
  - Community MLX ports report fidelity problems at 4-bit and 6-bit; 8-bit passed — [TiGa-RCE oQ6](https://huggingface.co/TiGa-RCE/Qwen3-Embedding-0.6B-MLX-oQ6); [TiGa-RCE Q4](https://huggingface.co/TiGa-RCE/Qwen3-Embedding-0.6B-MLX-Q4)
  - A Mac MLX server claims 44K tok/s (unverified; not iPhone) — [qwen3-embeddings-mlx](https://github.com/jakedahn/qwen3-embeddings-mlx)
- **Apple NLContextualEmbedding:**
  - Available since iOS 17. You must call `requestAssets` first. It produces **per-token** vectors, so a sentence vector requires mean pooling — [Apple docs](https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding); [Callstack blog](https://callstack.com/blog/on-device-ai-introducing-apple-embeddings-in-react-native)
  - Third parties report 512-d on iOS and 768-d on macOS — [NaturalLanguageEmbeddings package](https://swiftpackageregistry.com/buh/NaturalLanguageEmbeddings)
  - No Apple retrieval benchmark found. A package author's P@1 = 1.00 / MRR 0.83 claim is anecdotal — [NaturalLanguageEmbeddings package](https://swiftpackageregistry.com/buh/NaturalLanguageEmbeddings)

**Vector search in SQLite**
- sqlite-vec: SQLite extension, v0.1.10-alpha.4, MIT/Apache-2.0. Uses a `vec0` virtual table with `float[N]` columns, and KNN via `MATCH … ORDER BY distance LIMIT k`. Runs on "mobile devices", WASM and so on. The docs page does not mention iOS/Swift bindings — [sqlite-vec docs](https://alexgarcia.xyz/sqlite-vec/)
- **[Not re-verified this session; check the repo]** My understanding of sqlite-vec, unconfirmed here:
  - vec0 does exact brute-force KNN (ANN indexes were planned, not shipped, as of my knowledge).
  - It supports int8 and binary (`bit[N]`) vectors and metadata/partition columns.
  - It is a single C file that can be compiled into an iOS app statically (iOS blocks dynamic `load_extension` of arbitrary dylibs).
  - Its author has published an FTS5 + vec0 hybrid search recipe using RRF.
  - Repo: [sqlite-vec GitHub](https://github.com/asg017/sqlite-vec)
- Graphiti uses RRF as one of its rerankers over cosine + BM25 + BFS results — [Zep paper HTML](https://arxiv.org/html/2501.13956)

**Background execution on iPhone**
- iOS 26 added `BGContinuedProcessingTask` and a `com.apple.developer.background-tasks.continued-processing.gpu` entitlement — [Apple entitlement docs](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.gpu)
- Not all devices support background GPU. An iPhone 16 Pro Max on iOS 26 did not list `.gpu` in `BGTaskScheduler.supportedResources` even with the entitlement, and Apple DTS confirmed that availability varies by device — [Apple forums 816774](https://developer.apple.com/forums/thread/816774); [Apple forums 802789](https://developer.apple.com/forums/thread/802789)
- Developers report CPU/ML jobs running 4–5× slower in background `BGContinuedProcessingTask` — [Apple forums 807957](https://developer.apple.com/forums/thread/807957)
- If an app is backgrounded while GPU work is in flight without a GPU grant, it can crash (whisper.cpp on iOS 26.2) — [whisper.cpp issue 3531](https://github.com/ggml-org/whisper.cpp/issues/3531)

### Inferences
- **Storage math** (my arithmetic, not sourced):
  - 300k segments × 768-d float32 ≈ 0.92 GB, which is too big to scan comfortably.
  - At 256-d MRL + int8: 300k × 256 B ≈ 77 MB.
  - At binary 768-bit: ≈ 29 MB.
  - A brute-force scan of 77 MB with Accelerate/SIMD on an A19-class CPU should take tens of milliseconds. Use binary or int8 for a first pass, then rescore the top 200 with float vectors.
  - Exact KNN at this scale makes USearch/FAISS unnecessary at first.
- **Recommended embedder:**
  - EmbeddingGemma-300M at 256-d for retrieval, run via MLX in the foreground or Core ML in fp32/bf16 on CPU in the background (no fp16, so the ANE path is uncertain).
  - NLContextualEmbedding as a zero-download fallback.
  - Tag every vector with a model id + dimension so the index can be re-embedded later.
- **Hybrid ranking:** FTS5 BM25 (names, numbers, rare words, which dense models miss) + vector KNN, fused with RRF (k≈60), then a time filter, then optional small-model rerank of the top ~20. This mirrors Graphiti's cosine + BM25 + RRF pipeline.
- **Indexing schedule:**
  - Embed each new segment on the CPU during recording, since a 300M model on short segments is cheap.
  - Defer LLM fact extraction and consolidation (Mem0-style ADD/UPDATE/DELETE/NOOP and alias merging) to a charger-time `BGProcessingTask` or the next foreground session, where MLX/GPU is allowed.
  - Always check `supportedResources.contains(.gpu)` and never leave Metal work in flight when backgrounding.

### Gaps
- No measured iPhone 17 Pro embedding throughput for EmbeddingGemma, Qwen3-Embedding, bge-small, gte-small or nomic-embed. bge-small, gte-small and nomic-embed were not researched this session.
- sqlite-vec's ANN, quantization and iOS build specifics, and the sqlite-vss status (my belief: deprecated in favour of sqlite-vec), need confirming in the repo.
- Whether iOS 27 changes background GPU/ANE policy for iPhone was not found. The newest signal is iOS 26.x forum threads.

## Q5. Grounded answers: citing sources and verifying with small models

### Takeaway
The systems surveyed preserve provenance (Graphiti episodes, Omi's conversation link, Generative Agents reflections that cite their source memories). I found no system that verifies answers with a small model. The practical design is: retrieve segments that carry (conversation_id, start_ms, end_ms), have the model answer in a structured format that must cite segment ids, then check those citations deterministically and with a cheap entailment pass.

### Cited Findings
- Graphiti keeps the raw episode as a "non-lossy" source from which entities and facts are derived, so every fact traces back to its episode — [Zep paper HTML](https://arxiv.org/html/2501.13956)
- Omi memories keep a link to their source conversation — [Omi docs](https://docs.omi.me/doc/developer/backend/StoringConversations)
- LongMemEval: Chain-of-Note (the reader first writes notes on each retrieved item) plus JSON-structured items improves accuracy by up to ~10 points. Abstention is one of the five abilities tested — [LongMemEval HTML](https://arxiv.org/html/2410.10813); [LongMemEval abstract](https://arxiv.org/abs/2410.10813)
- Extracted summaries and facts lose information compared with raw rounds — [LongMemEval HTML](https://arxiv.org/html/2410.10813)

### Inferences
- **Answer contract:** have Apple FM's guided generation (`@Generable`) produce `{answer, citations:[segment_id], confidence, unanswerable:Bool}`. Feed it JSON items `{id, when, speaker, text}`, which is LongMemEval's JSON+CoN format. Then:
  - Reject any citation id that was not in the retrieved set.
  - Check that key entities and numbers in the answer appear in the cited text (string/number match).
  - Optionally ask a second short yes/no prompt, "Does segment X support claim Y?".
  - If verification fails, respond "I couldn't find that" (abstention).
  - Render citations as tappable chips that seek the audio player to `start_ms`.
- Keep the retrieved context under ~2k tokens for the 3B model (see the Q2 cliff) and rely on citations instead of long quotes.

### Gaps
- No published accuracy for 1–3B models doing citation-grounded QA or self-verification over personal memory was found this session.
