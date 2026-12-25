# Extracting to-dos and commitments from all-day spoken conversation, and managing their lifecycle (OpenListen)

Research date: 2026-12-25. Scope: academic work on action items, commitments and requests; owner, recipient and time detection; dedup and completion; precision vs recall for personal tasks; prompting small models; syncing with Reminders and other task apps.
Method note: full text was read for Purver et al. 2007 (SIGDIAL), Azarbonyad et al. 2019 (WSDM, PDF extracted locally), Liu et al. 2023 (arXiv HTML), Golia & Kalita 2024 (arXiv HTML), Apple's EventKit and Foundation Models docs, and the Granola blog. Other items come from abstracts or search snippets and are flagged.

## 1. Academic work: what accuracy is achievable, which features matter, how it is evaluated

### Takeaway
Spoken action-item detection is much harder than detecting commitments in email. Utterance-level F1 is about 0.3 to 0.45 in English meetings (AMI/ICSI), against about 0.8 for single email sentences. Even human annotators agree poorly on speech (kappa 0.36 to 0.47) but well on email sentences (Krippendorff's alpha 0.73). Three things help on speech: modelling the *discourse structure* (task, owner, timeframe, agreement spread over several turns), adding neighbouring-utterance context, and working at the level of the whole conversation. No published benchmark covers all-day ambient conversation. I found no peer-reviewed numbers for LLMs on English meeting action items.

### Cited Findings
**Classic meeting work (ICSI/AMI)**
- Morgan et al. (2006) used flat utterance classification on ICSI action items. Purver et al. report their F-scores as "limited to approximately 0.3, even given manual transcripts and dialogue act tags." Gruenstein et al. (2005) measured inter-annotator agreement on that annotation "as low as κ = 0.36." — [Purver et al., SIGDIAL 2007](https://aclanthology.org/2007.sigdial-1.4) (2007)
- Why speech is hard: "the descriptions of tasks and their properties tend not to come in single sentences, but may be distributed over many utterances." These utterances play distinct roles: suggestions, commitments and (dis)agreements. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- Purver's fix was hierarchical. Separate sub-classifiers detect four utterance roles: **task description, timeframe, ownership, agreement**. A super-classifier then finds the subdialogue where an action item is proposed and committed to. Per-utterance F stayed below 0.3, but subdialogue "overlap f-scores [were] near 0.5." This was significantly better than flat classification on manual transcripts. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4); earlier scheme in [Purver, Ehlen & Niekrasz, MLMI 2006](https://dblp.org/rec/conf/mlmi/PurverEN06)
- Features in Purver 2007: "Words were the most useful feature, with no improvement gained by increasing n-gram length above 1; prosodic features give no improvement." Dialogue-act and TIMEX features gave small sub-classifier gains. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- ASR robustness: real ASR output cut overlap F by 8 to 9 points absolute (17 to 20% relative). Sub-classifier F dropped about 35% on average. Word confusion networks gained 1 to 2 points over 1-best. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- Extracting timeframe phrases reached F 0.51 (precision 0.62). Task-description phrase ranking also performed modestly (Tables 8 and 9). — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- The CALO Meeting Assistant used these detectors to show action items in a browser for user review, and it learned from user corrections. — [Ehlen, Purver & Niekrasz, AAAI Spring Symposium 2007](https://cdn.aaai.org/Symposia/Spring/2007/SS-07-04/SS07-04-006.pdf) (abstract-level)
- Liu et al. (2023) give modern transformer numbers. AMI has 381 action items in 80,298 utterances, about 0.47% positives (my calculation from their table). The best F1 on AMI was **43.12**, against 38.67 for a sentence-only StructBERT baseline. On their Chinese AMC-A corpus (424 meetings) the best F1 was 70.82, with annotator kappa 0.47. Adding adjacent context raised F1 on both corpora. Global context alone hurt AMI. — [Liu et al., arXiv 2303.16763](https://arxiv.org/html/2303.16763v1) (Mar 2023)
- Golia & Kalita (2023/24) fed each flagged sentence with **3 preceding and 2 following sentences** to a rewriter. They chose this window by hand: smaller windows lacked context and larger ones drifted. Pronoun antecedents usually come before the sentence. Their BERT action-item sentence classifier scored 95.4% accuracy on a 2,750-statement GitHub dataset. The authors say the field lacks evaluation metrics for action-item extraction. — [Golia & Kalita, arXiv 2312.17581](https://arxiv.org/html/2312.17581v2) (Jan 2024). Single source; the high accuracy is on a small, easy, balanced set and does not carry over to AMI.

**Email commitments and requests**
- Earlier email work (Corston-Oliver et al. 2004; Bennett & Carbonell 2005) reached sentence-level F around 0.6 and message-level F around 0.8, using n-grams, POS tags, named entities and header features. — as summarized in [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- Microsoft (Azarbonyad, Sim & White, WSDM 2019) labelled about 65K Enron and 13K Avocado sentences. The crowd question was: "Does the highlighted sentence contain a specific action that **the sender** must complete or is obliged to do? (The action must be on the sender and must not already be complete)." Agreement was Krippendorff's alpha = 0.73. Positives were sparse: 3,337 of 65,398 Enron sentences (about 5%). — [Azarbonyad et al., WSDM 2019 PDF](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf) (Feb 2019)
- In-domain logistic regression on n-grams reached P/R/F1 of 0.82/0.81/0.81 on Avocado and 0.80/0.77/0.78 on Enron. Across domains, Avocado to Enron fell to F1 0.73 and AUC 0.67. Domain adaptation with an adversarial autoencoder recovered to F1 0.80 to 0.83. — [Azarbonyad et al. 2019](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf)
- The most informative commitment n-grams were "i will", "i'll", "let you know", "call you", "i shall", "we will" and "will call". Only 43% of the top features overlapped between corpora, so commitment vocabulary depends on the domain. — [Azarbonyad et al. 2019](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf)
- Lampert et al. showed that annotating requests and commitments is hard even for humans, and that judgments in **full-message context** are easier and more accurate. Only some regions of an email matter; the rest adds noise. Cohen et al. classified email speech acts as deliver, commit, request, amend, propose and meeting. — as reviewed in [Azarbonyad et al. 2019](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf); original [Lampert, Dale & Paris, NAACL 2010](https://aclanthology.org/N10-1142/) treats request detection as speech-act classification
- Smart To-Do (Microsoft, ACL 2020) generates to-do text from commitment sentences in two stages: detect, then seq2seq rewrite. It reports BLEU 0.23 and ROUGE 0.63 on the Avocado corpus. — [Mukherjee et al., ACL 2020](https://aclanthology.org/2020.acl-main.767) (2020)

**LLM era (2023–2026)**
- A 2025 paper (Information Processing and Management) on Urdu meetings reports a fine-tuned **BLOOMZ-1b1 reaching about 0.94 average F1**, against 0.69 for a fine-tuned Llama-3.1-8B. Logistic regression reached P 0.89 / R 0.86 on action items. — [Urdu meetings action items, IP&M 2025](https://www.cle.org.pk/Publication/papers/2025/Leveraging_LLMs_for_action_item_identification_in_Urdu_meetings_Dataset_creation_and_comparative_analysis.pdf) (2025). Snippet-level only; the dataset is likely easier than AMI.
- Labelling speech acts with an LLM: agreement with humans was kappa 0.53 on 51 fine classes and **kappa 0.88 when collapsed into 5 Searle-style categories** (which include commissive). — [arXiv 2608.25359](https://arxiv.org/html/2608.25359) (2026). Snippet-level, unverified.
- "Empty Commitments" (2026) defines a commitment as "a promise, offer or pledge … to do something after this turn ends." It uses an extraction model plus deterministic rules plus a judge. It agreed poorly with DailyDialog's "commissive" label (P 0.67, R 0.20, κ=0.10), because DailyDialog's label also covers accepting and declining offers. — [arXiv 2610.01045](https://arxiv.org/html/2610.01045) (2026). Snippet-level. Lesson: off-the-shelf "commissive" labels are a poor proxy for to-dos.
- Microsoft's LLM meeting-recap study (CSCW 2024) had 7 users in real meetings. Users added, edited and deleted recap content. Fixed-length summaries did not meet their varied needs. — [Asthana et al., arXiv 2307.15793](https://arxiv.org/abs/2307.15793) (2023; v3 Mar 2025). Abstract only.
- A practitioner search found **no 2025 peer-reviewed study that measures LLM action-item hallucination on real English transcripts**. Open-source projects report optimistic numbers on synthetic data, for example P 0.92 / R 0.77 on 40 synthetic meetings. One transformer run had P 1.00 / R 0.44 because long transcripts were truncated. — [meeting-action-extractor (GitHub)](https://github.com/r1a2s3i4k5a6/meeting-action-extractor); [meeting-intelligence-platform (GitHub)](https://github.com/JDjaga/meeting-intelligence-platform). Low-credibility, single-source.

### Inferences
- A realistic quality target for OpenListen on ambient speech is well below email. Ambient talk has a lower positive rate than meetings and more ASR and diarization errors than the AMI manual transcripts. A raw LLM per-conversation list will be noisy unless a verification stage and user feedback are added.
- Purver's four roles (task, owner, timeframe, agreement) work well as fields in a guided-generation schema. Asking the model to fill each role from specific quotes mirrors the approach that beat flat classification.
- Azarbonyad's labelling question is a strong operational definition to put in the prompt: the action is on the speaker, specific, and not already complete.

### Gaps
- I found no benchmark of all-day, non-meeting ambient conversation for action items. Expect to build a small in-house labelled set (for example 50 to 100 annotated conversations from consenting users).
- I could not find published F1 for Apple's ~3B on-device model or LFM-class 1–2B models on AMI action items.
- Lampert et al.'s original kappa values were not retrieved; they are cited only through Azarbonyad's review.

## 2. Separating my commitments, requests to me, others' commitments and ideas; owner, recipient, due date and certainty; hypotheticals, media audio and third-party talk

### Takeaway
The literature treats these as separate speech acts: commissive (the speaker commits), directive (the speaker requests), and proposals or suggestions. Owner and agreement are separate signals that are often spread across turns. Speaker attribution (diarization plus "Me" identification) is the single biggest lever for "my commitments vs others'". Date normalization works best with a resolver anchored to the conversation timestamp, with the LLM only finding the phrase. I found no published method for filtering TV, podcast or media audio for to-do extraction.

### Cited Findings
- Speech-act taxonomies for email separate commit, request, propose, deliver and amend. Some systems (Kalia et al.; Lampert et al.) merge requests and commitments into one class. — [Azarbonyad et al. 2019 related work](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf)
- In meetings, ownership "may occasionally" be explicit, while "proposals of ownership usually either volunteer the speaker or" assign someone else. Explicit agreement or commitment is a distinct utterance class (A). — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
- Granola says it uses speaker diarization to attribute commitments and matches speaker labels to names from calendar invites. It claims to tell "I will handle" from "you will handle." Its stated failure modes: "hedged language, conditional agreements, and offhand remarks still need human interpretation"; attribution errors when attendees have similar roles; multi-owner commitments that must be split. — [Granola blog, "Meeting action items: How AI extracts commitments"](https://www.granola.ai/blog/meeting-action-items-ai-extraction) (May 2026, vendor claim)
- An independent benchmark of Granola, Fireflies and Otter found "the transcript itself was reliable; the interpretation layer on top of it was where errors crept in." — [DEV Community benchmark 2026](https://dev.to/pickuma/ai-meeting-notes-accuracy-granola-vs-fireflies-vs-otter-benchmarked-2026-2e9d) (2026, snippet-level, low credibility). One review site gave Granola 68% action-item accuracy, Fireflies 84% and Sembly 79%, with no methodology shown — [summarizemeeting.com](https://summarizemeeting.com/review/granola-action-item-detection-analysis) (low credibility)
- Temporal normalization:
  - LLM in-context learning with discourse-aware example selection is competitive with dedicated normalizers (TimeML DATE/TIME/DURATION/SET) across 6 domains and 7 languages. Its main gains are in non-standard text. — [Gautam, Lange & Strötgen, arXiv 2404.07775](https://arxiv.org/html/2404.07775v1) (Apr 2024)
  - Fine-tuned small open models (Mistral 7B, Llama-3 8B, Phi-2, Gemma) beat earlier LLM and rule-based normalizers on multilingual news and biomedical text. — [ECAI 2024, FAIA240940](https://ebooks.iospress.nl/doi/10.3233/FAIA240940) (2024, abstract-level)
  - Treating normalization as code generation over the SCATE framework lets LLMs output executable time expressions. — [arXiv 2507.06450](https://arxiv.org/pdf/2507.06450) (2025)
  - TIMEX-only baselines did badly for timeframe extraction in meetings, but TIMEX features helped as one input. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4)
  - A practitioner's error analysis found most extraction errors were "deadlines off by exactly one week". — [GitHub meeting-action-extractor](https://github.com/r1a2s3i4k5a6/meeting-action-extractor) (single-source, low credibility, but plausible: "next Friday" is ambiguous)

### Inferences
- Use a closed category enum in the schema, for example `myCommitment`, `requestToMe`, `myRequestToOther`, `otherCommitment`, `ideaOrSuggestion`, `notActionable`. Only promote the first two (and optionally the third as a "waiting on" list) to the to-do inbox. The literature consistently shows that merging these classes makes labels noisy.
- Have the LLM output the **verbatim time phrase** ("by Friday", "next week"). Resolve it deterministically against the conversation's recorded start time and the user's time zone, for example with Foundation's `NSDataDetector` or a SCATE- or Duckling-style rule set. Keep both the raw phrase and the resolved date. This avoids LLM arithmetic errors like the "off by one week" problem.
- Add a `certainty` enum (`firm`, `tentative`, `hypothetical`, `joking`) and a `speakerIsMe` boolean filled from diarization, not by the model. Only `firm` items with an attributed speaker should go out automatically.
- Media audio: likely heuristics include a single non-"Me" speaker talking continuously for a long time, no turn-taking with "Me", and the voice not matching enrolled contacts. These are untested. Third-party conversations where "Me" never speaks should be down-ranked for `myCommitment` by construction.

### Gaps
- I found no published work on suppressing TV, radio or podcast speech in lifelogging transcripts for task extraction. This needs experimentation; an audio-event or media classifier is a candidate.
- No study found measures LLM accuracy on hedges or hypotheticals ("I should probably…", "if I get time I'll…") specifically for to-do extraction.

## 3. Deduplication, merging, updates and completion detection

### Takeaway
I found almost no academic work on cross-conversation dedup of spoken commitments or on detecting completion from later speech. Commitment-detection datasets explicitly exclude already-completed actions. In practice products show "outstanding commitments" and leave completion to users. This is a design space where OpenListen will rely on engineering patterns: embedding similarity plus an LLM same-or-different judgment, plus an explicit "is this done?" check against open tasks.

### Cited Findings
- Microsoft's labelling instructions require that the action "must not already be complete." Completion is therefore part of the definition of a commitment, not a separate later step. — [Azarbonyad et al. 2019](https://microsoft.com/en-us/research/uploads/prod/2019/01/AzarbonyadWSDM2019.pdf)
- Outlook's Briefing email "surface[s] important reminders… such as outstanding commitments, requests, and follow-ups that might have fallen through the cracks." It looks for actionable tasks in Outlook and includes the top results. — [Microsoft Support, Briefing email](https://support.microsoft.com/help/4558259) (2020-era doc, current status uncertain)
- One open-source project runs a second-pass verifier that checks for "missing commitments, duplicate work, incorrect ownership, unsupported dates." — [meeting-intelligence-platform / similar GitHub projects](https://github.com/JDjaga/meeting-intelligence-platform) (low credibility, single source)
- EventKit's own lookup by external identifier may return "more than one item matching the external identifier." Dedup across sync systems therefore cannot rely on IDs alone. — [Apple Developer Forums / EventKit docs](https://developer.apple.com/forums/thread/6636)

### Inferences
- Suggested pipeline:
  1. Normalize each candidate to a canonical verb-object form, for example "call mom", with the person entity resolved.
  2. Retrieve open tasks with on-device embeddings (NLEmbedding or a small sentence model) above a similarity threshold.
  3. Ask the LLM a guided-generation question: `same | update(newDue/newDetail) | different`.
  4. On `same`, attach the new quote as extra evidence and bump a "mentioned N times" counter. Repeat mentions can raise priority.
- For completion, after each conversation pass the open-task titles (top-k by similarity) plus the transcript to a verifier that outputs `{taskId, status: done|progress|cancelled|none, quote}`. Never auto-close without a quote, and present it as "Looks done, confirm?" Calendar events (a call took place) and sent mail could serve as extra signals, but I found no published evaluation of this.

### Gaps
- No academic or product source found that evaluates completion detection from later speech ("I sent it"). This is a genuine research gap.
- No published data on the duplicate rate of personal tasks across all-day transcripts.

## 4. Precision vs recall for personal tasks: triage inbox, thresholds, feedback, tolerance for false positives

### Takeaway
Shipped commitment features (Cortana, Outlook Briefing) **suggest** and require one tap to accept rather than creating tasks silently. The best evidence on user tolerance (Kocielnik et al., CHI 2019) found that with accuracy held equal, a detector tuned to **avoid misses (high recall)** was perceived as more accurate and more acceptable than one tuned to avoid false alarms. This favours a high-recall *suggestion inbox* with lightweight dismiss, rather than a high-precision auto-created list. Setting expectations up front also raised acceptance significantly.

### Cited Findings
- Kocielnik, Amershi & Bennett built two versions of an email meeting-request detector with the **same 50% accuracy**. One avoided false positives, the other avoided false negatives. They "lead to vastly different subjective perceptions of accuracy and acceptance." Expectation-adjustment techniques (stating accuracy, showing examples, user control) "significantly increased acceptance." — [Microsoft Research, CHI 2019](https://www.microsoft.com/en-us/research/?p=559869) (May 2019)
- The direction of that effect: "high recall resulted in significantly higher perceptions of accuracy and acceptance compared to high precision." — [VT CS6724 reading summary of Kocielnik et al.](https://wordpress.cs.vt.edu/cs6724s20/?p=606) (Feb 2020; secondary source, since the PDF could not be retrieved; the abstract confirms an asymmetry but not its direction)
- Cortana (2017) detected commitments in sent email, but users had to tap "set reminder" so "they wouldn't be pestered by reminders they didn't intend to create." Scanning ran on-device, and no email data was stored unless the user accepted. — [Windows blog, Feb 2017](https://blogs.windows.com/windowsexperience/2017/02/09/cortana-reminds-important-stuff-even-forget-ask/); [VentureBeat, Feb 2017](https://venturebeat.com/2017/02/09/microsofts-cortana-can-now-remind-you-to-keep-your-emailed-promises)
- Granola recommends a human review of owner attribution, completeness (adding missed verbal agreements), deadlines and context. It labels AI additions in grey and user notes in black. — [Granola blog](https://www.granola.ai/blog/meeting-action-items-ai-extraction) (2026)
- CALO's meeting browser was designed around user review and learning from corrections. — [Ehlen et al. 2007](https://cdn.aaai.org/Symposia/Spring/2007/SS-07-04/SS07-04-006.pdf)
- In Microsoft's recap study, users' edits (add, edit, delete) showed "varying alignment" as a signal for improving AI output. Implicit feedback is noisy. — [Asthana et al., CSCW 2024](https://arxiv.org/abs/2307.15793)

### Inferences
- Use a two-tier design:
  - **Suggested** inbox: high recall, shown with the quote and speaker, swipe to accept or dismiss.
  - **Accepted** list: synced to Reminders.
  - Only auto-promote items that are `myCommitment`, `firm`, have a resolved date and pass verification. Everything else waits in the inbox.
- Use dismiss reasons as cheap labels, for example "not a task", "not mine", "already done", "duplicate", "from TV". Store them as few-shot negatives in the prompt (retrieved by similarity), or as per-user threshold adjustments. A fine-tuned model is not needed for this.
- At first run, say plainly that roughly 1 in N suggestions will be wrong and that dismissing teaches the app. Kocielnik's expectation-setting result supports this.

### Gaps
- I found no quantitative study of tolerable false-positive rates for *ambient* (always-on) personal task suggestion. Kocielnik's study is email meeting-requests in a lab setting.
- I could not verify Kocielnik's numeric effect sizes from the primary PDF (download blocked).

## 5. Prompting and structured output for small on-device models

### Takeaway
The evidence favours four things: windowed chunks with a few turns of left context, a candidate-then-verify (two-pass) design, verbatim quote grounding checked by string match, and constrained JSON or schema decoding. Apple's guided generation provides constrained decoding and generates properties in declaration order. Put evidence and reasoning fields *before* the decision fields. Published small-model results exist only for fine-tuned 1–4B models on narrow or synthetic data.

### Cited Findings
- Apple's Foundation Models guided generation "uses constrained sampling … [which] prevents the model from producing malformed output." "The model generates `Generable` properties in the order they're declared." `@Guide` supports descriptions and constraints such as `.range`. Apple advises keeping descriptions "as short as possible — long descriptions take up additional context size." `DynamicGenerationSchema` allows runtime `anyOf` enums, for example the user's existing task list or project names. — [Apple, Generating Swift data structures with guided generation](https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation.md) (2025–2026 docs)
- The on-device model has a ~4K-token context, per an Apple Developer Forums thread. Apple publishes no hard limits on schema nesting or enum size. — [Apple Developer Forums thread 833642](https://developer.apple.com/forums/thread/833642) (forum, not official docs)
- Local context matters. Adjacent utterances improved action-item F1 on AMI (38.67 to 41.03), while global context alone hurt AMI (35.82). — [Liu et al. 2023](https://arxiv.org/html/2303.16763v1). A window of 3 preceding and 2 following sentences worked best for rewriting action items. — [Golia & Kalita 2024](https://arxiv.org/html/2312.17581v2)
- Detection works better when split into role sub-tasks than with one flat classifier. — [Purver et al. 2007](https://aclanthology.org/2007.sigdial-1.4). The two-stage detect-then-generate design is used in [Smart To-Do, ACL 2020](https://aclanthology.org/2020.acl-main.767).
- Truncating long transcripts collapses recall (P 1.00, R 0.44 in one practitioner run). Grounding ("evidence must be an exact transcript substring or confidence is crushed") is a common anti-hallucination tactic. — [GitHub projects found in search](https://github.com/JDjaga/meeting-intelligence-platform) (low credibility)
- Small-model results:
  - Fine-tuned BLOOMZ-1b1 reached about 0.94 F1 on Urdu meeting action items. — [IP&M 2025](https://www.cle.org.pk/Publication/papers/2025/Leveraging_LLMs_for_action_item_identification_in_Urdu_meetings_Dataset_creation_and_comparative_analysis.pdf)
  - A Qwen3.5-4B LoRA "grounded" extractor for chats, emails and transcripts reports decision F1 74.8. — [timborovkov/decision-action-extractor](https://github.com/timborovkov/decision-action-extractor) (single source)
  - A 21M-parameter model scored F1 0.94 on synthetic data but below 0.1 on real meetings. — [Jvachier/meeting-notes-en-21m](https://huggingface.co/Jvachier/meeting-notes-en-21m). This is a strong warning against trusting synthetic evals.
- A combined extractor, deterministic rules and judge pipeline is used for commitment detection in the 2026 "Empty Commitments" paper. — [arXiv 2610.01045](https://arxiv.org/html/2610.01045) (snippet-level)

### Inferences
Suggested on-device pipeline for a 4K context:
1. **Pre-filter** cheaply, without the LLM. Keep windows that contain commitment or request cues: "I'll", "I will", "let me", "can you", "remind me", "need to", "don't forget", "by Friday". Azarbonyad's top n-grams can seed the cue list. This cuts LLM calls on all-day audio.
2. **Window**: about 20 to 40 turns (about 1.5 to 2.5K tokens), with speaker labels shown as `Me:` and `S2:` or the resolved name, plus a turn index. Overlap windows by a few turns.
3. **Pass 1 (candidates)**: the `@Generable` array with fields in this order: `quote` (verbatim), `speaker`, `turnIndex`, `category` enum, `task` (short imperative), `owner` enum (`me`, `other`, `unknown`), `timePhrase` (verbatim or empty), `certainty` enum.
4. **Deterministic checks**: the quote must be a substring of the window (fuzzy match to tolerate ASR differences). Owner must agree with the diarized speaker for `myCommitment`. Resolve dates outside the model.
5. **Pass 2 (verify)**, one candidate per call with ±3 turns: `isRealActionItem: Bool`, `reason` (short, generated *before* the boolean, using declaration order), and `duplicateOf: taskId?` over a dynamic enum of open tasks.
6. Measure precision and recall on a small real labelled set. Do not tune against synthetic data.

### Gaps
- I found no published evaluation of Apple's on-device model or LFM-class models on action-item extraction or commitment F1.
- I found no study comparing single-pass and two-pass extraction for small models on this task. The two-pass design comes from engineering practice and the classic two-stage papers, not from a controlled small-model study.

## 6. Lifecycle and integration: reminders, due dates, EventKit, Things, Todoist, Google Tasks, two-way sync, grouping

### Takeaway
EventKit's `EKReminder` covers the needed fields: title, notes, url, dueDateComponents, startDateComponents, priority, isCompleted, completionDate and alarms. Observe `EKEventStoreChanged` and refetch, because objects go stale. Identifiers are not guaranteed stable or unique across sync. Store your own mapping and use a URL or notes back-link to the source quote. Todoist supports incremental sync tokens. Google Tasks is polling-heavy and has limited date/time handling. I could not verify the details of Things' API in this pass.

### Cited Findings
- `EKReminder` exposes `priority`, `startDateComponents`, `dueDateComponents` ("The date by which the reminder should be completed"), `isCompleted` and `completionDate`. — [Apple EKReminder docs](https://developer.apple.com/documentation/eventkit/ekreminder.md)
- `EKCalendarItem` (the superclass) provides `calendarItemIdentifier`, `calendarItemExternalIdentifier` ("as provided by the calendar server"), `notes`, `url`, `lastModifiedDate`, `alarms`, `recurrenceRules` and `timeZone`. — [Apple EKCalendarItem docs](https://developer.apple.com/documentation/eventkit/ekcalendaritem.md)
- `EKEventStoreChanged` is posted on any change to the database. Apple's guidance is to refetch EKEvent and EKReminder objects because they "are considered stale." `calendarItems(withExternalIdentifier:)` can return more than one item. — [Apple, Updating with notifications](https://developer.apple.com/documentation/eventkit/updating-with-notifications.md); [Apple Developer Forums 6636](https://developer.apple.com/forums/thread/6636)
- Community reports conflict on identifier stability. One developer saw no change across sync tests. Another found `calendarItemIdentifier` "more stable, but not 100% reliable" and different on another machine. A common pattern is to store both IDs and fall back. — [Apple Developer Forums 6636](https://developer.apple.com/forums/thread/6636); [cocoa-dev 2013](https://lists.apple.com/archives/cocoa-dev/2013/Jul/msg00222.html) (community, older)
- Todoist Sync API: `sync_token=*` does a full sync; passing the previous token does an incremental sync. Incremental sync does not make writes conditional, so another client can change a resource between your read and your write. — [Todoist Sync v9](https://developer.todoist.com/sync/v9); [Todoist API v1](https://developer.todoist.com/api/v1/)
- Google Tasks: a task has title, notes, due date and completed date. — [Google Tasks API concepts](https://developers.google.com/tasks/concepts). A developer reports that two-way sync is "polling-heavy," needs debouncing and local snapshots, and lacks richer due date/time handling. — [Google Developer forum](https://discuss.google.dev/t/google-tasks-api-two-way-sync-is-harder-than-i-expected-how-are-others-handling-polling-and-quota-limits/357552) (single developer report)
- Otter detects and assigns action items and lets users edit or reassign them. Granola extracts owner-labelled action-item text with transcript citations but doesn't create native assigned tasks. — [Circleback comparison](https://circleback.ai/compare/granola-vs-otter-ai) (competitor-authored, bias likely)

### Inferences
- Treat OpenListen's database as the source of truth, with its own task UUID, evidence quotes, conversation IDs, person and project links, and a mention count. Push accepted items one way to Reminders. Store `calendarItemIdentifier`, plus the external ID as a fallback, and a `openlisten://task/<uuid>` URL in `EKCalendarItem.url` so the source quote is one tap away.
- On `EKEventStoreChanged`, refetch mapped reminders. Mirror back only `isCompleted`, `completionDate`, title and due edits, and let the user's edits in Reminders win. Completion in Reminders is a strong positive label for the extractor.
- Use date-only `dueDateComponents` when only a day was said ("Friday"). Avoid inventing times. Set an alarm only when a time was explicitly stated.
- Group by person (the resolved speaker or mentioned contact) and by project (a dynamic enum of existing projects in guided generation). Purver's ownership role and Granola's calendar-invite matching both support person-centric grouping.

### Gaps
- Things 3 (URL scheme / AppleScript) and Google Tasks incremental-sync specifics (`updatedMin`, `showCompleted`) were not verified in this pass.
- iOS 17+ Reminders permission APIs (full access versus write-only) were not re-verified here. Check the current EventKit docs.
- No published evidence was found on how users of auto-created reminders react to wrong or duplicate reminders landing in Apple Reminders, compared with an in-app inbox.
