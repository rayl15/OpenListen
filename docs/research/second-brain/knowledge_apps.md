# Second-brain, recall and to-do features in meeting-note and knowledge apps (as of Dec 2026)

Scope note: about 25 searches and fetches. Most "user sentiment" comes from review aggregators (G2, Capterra) and from comparison blogs, many written by competitors. These are flagged inline. Dates are given where the source shows one.

## 1. Meeting tools (Granola, Otter, Fireflies, plus tl;dv, Fathom, Read.ai): action items, follow-ups, cross-meeting ask, people pages, templates, sentiment

### Takeaway
Meeting tools have converged on four layers: (1) a per-meeting summary with action items, (2) chat across all meetings with citations, (3) views that group meetings by person or company, which act as a light CRM, and (4) reusable prompt "recipes" or templates plus integrations that push tasks out. The persistent complaints are wrong or missing action-item owners, invented decisions, noise in multi-speaker or accented audio, and consent/privacy concerns about silent capture.

### Cited Findings
**Granola**
- People and Companies views (Sept 8, 2025) sit in the sidebar. Selecting a person or company gathers every note tied to them, including teammates' shared notes, with no manual tagging. The same launch added an Attio CRM integration that auto-matches each note to the right person, company or deal, plus Zapier (8,000+ apps) for post-meeting automations such as CRM updates, tasks and Slack summaries. — [Granola blog, 2025-09-08](https://www.granola.ai/blog/three-new-features-customer-relationships)
- Recipes (Sept 30, 2025) are saved prompts called with "/" in Granola Chat and grounded in your meetings, for example "Prep me" (pre-meeting prep from past calls), "Coach me" (feedback on how you show up) and "Improve our sales process" (patterns across sales calls). Users can create, share or keep their own, and outside experts such as Lenny Rachitsky wrote some of the launch set. The post gives no usage stats. — [Granola blog, 2025-09-30](https://www.granola.ai/blog/say-hello-to-recipes)
- Chat works from the home screen across all meetings, inside one meeting, or over a group (a folder or a People/Companies view). A rebuilt chat (reported as April 2026) is faster and has inline citations. A Sept 2026 release added "briefs", and a Dec 2026 release added an "agent brief": a daily snapshot of your work, written from your meetings, for other AI agents to use. — [Granola help docs](https://docs.granola.ai/help-center/getting-more-from-your-notes/chatting-with-your-meetings); [Granola version history](https://granola.ai/version-history); [Granola Chat blog](https://www.granola.ai/blog/granola-chat-just-got-smarter) (2026 dates come from the search summary of Granola's changelog. Unverified: the search also said a Recipes collection shipped with the April 2026 rebuild, while the Recipes post is dated Sept 2025.)
- Privacy model: audio is cached only during the meeting for transcription, then deleted, with no playback. Reviewers see this as a strength. Fathom, by contrast, keeps recordings for replay. — [Granola blog, "Where Granola runs"](https://www.granola.ai/blog/local-first-ai-notetaker-vs-cloud); [Voibe comparison, 2026 (competitor)](https://www.getvoibe.com/resources/fathom-vs-granola/)
- Criticism: silent, bot-free capture raises consent concerns. A proposed class action (Chamberlain v. Granola, filed July 2026, pending) alleges this violates California all-party-consent law. Reviewers also flag default training on data. — [BuildBetter review, Oct 2026 (competitor)](https://blog.buildbetter.ai/do-they-own-your-data-granola-ai-privacy-policy-reviewed/)
- Action-item owners: in a tl;dv test, Granola "got every key fact but never named a task owner correctly". This is one test, run by a competitor. — [tl;dv blog](https://tldv.io/blog/granola-review/)

**Fireflies.ai**
- AskFred answers natural-language questions about a single meeting or across many. "Global AskFred" also draws on connected apps and web search and supports custom MCP servers. Fireflies says it does not train models on customer meetings. — [Fireflies docs](https://docs.fireflies.ai/askfred/overview); [Fireflies guide](https://guide.fireflies.ai/articles/1512776728-learn-about-global-askfred)
- A third-party walkthrough says cross-meeting answers come with citations and highlight trending themes. — [GoTranscript](https://gotranscript.com/public/fireflies-fred-automate-meetings-notes-workflows) (not official)
- Sentiment: G2 reviews cite occasional misidentified action items and note that summaries need manual review in fast multi-speaker meetings. One Capterra reviewer asked for action items as sub-items. — [G2 Fireflies](https://g2.com/products/fireflies-ai/reviews?page=10); [Capterra Fireflies, 2026](https://www.capterra.com/p/197037/Fireflies/reviews/)

**Otter.ai**
- Cross-meeting search and chat across your whole meeting history arrived in Feb 2024 (older source). — [Axios, 2024-02-13](https://www.axios.com/2024/02/13/otters-ai-meeting-assistant-new-features)
- Sentiment: G2 reviews report accuracy problems with accents, background noise and overlapping speech. A CMO on Capterra gave it 3/5, said it "rarely caught real next steps", and switched to Fathom. Users also dislike Otter auto-joining every calendar event. — [G2 Otter](https://www.g2.com/products/otter-ai/reviews); [eesel.ai review roundup](https://www.eesel.ai/blog/en/otter-ai-reviews.md) (aggregator)
- A roundup of AI meeting apps (an affiliate-style source) reports summaries that include decisions never made, action items never assigned, and statements attributed to the wrong speaker. — [WisprFlow comparison, 2026](https://wisprflow.ai/notetaker/otter-vs-fireflies-how-the-ai-notetakers-compare)

**Others**
- Read.ai (a competitor) notes that Otter and Fireflies build their knowledge base from meetings alone. — [Read.ai comparison](https://www.read.ai/articles/otter-ai-vs-fireflies-ai-notetaking-transcription-accuracy-and-collaboration)
- Notion AI Meeting Notes saves every transcript, summary, decision and action item to the workspace, searchable with Notion AI. @mentions of teammates become routed next steps, and action items convert to tasks. A built-in "Notion Notetaker" was reported in Dec 2026, with speaker labels for Zoom and Meet so action items go to the right people. — [Notion product page](https://www.notion.com/product/ai-meeting-notes); [AlternativeTo, Dec 2026](https://alternativeto.net/news/2026/12/notion-launches-built-in-ai-notetaker-bringing-meeting-notes-directly-into-the-workspace/); [TechCrunch, 2025-05-13](https://techcrunch.com/2025/05/13/notion-takes-on-ai-notetakers-like-granola-with-its-own-transcription-feature)

### Inferences
- The features that differentiate are now owner attribution and context grounding (people and company rollups, recipes, cited chat), not transcription. For a single-user wearable, "per-person pages that roll up everything said with or about a person" is the closest equivalent of Granola's People view.
- Action-item owner errors are the most common trust killer. An app that cannot diarize reliably (Bee cannot tell the wearer's voice apart, see section 5) should present to-dos as suggestions with a source quote, not as assigned tasks.
- Granola's lawsuit is a warning for an always-on wearable. Consent cues and local-only storage are both a selling point and a legal hedge.

### Gaps
- No primary 2025–2026 detail found for tl;dv, Fathom or Read.ai follow-up email features, or for Otter's "Meeting Agent". Not verified.
- No independent quantitative accuracy benchmarks for action-item extraction. The available evidence is anecdotal reviews and vendor-run tests.
- No retention or usage data on Recipes or People views.

## 2. Personal knowledge and AI notes (Mem, Reflect, Tana, Notion, Obsidian/Logseq, NotebookLM): how they organize memory, auto vs manual organization, chat with citations, what users keep using

### Takeaway
The market has shifted from "organize your notes" (folders, tags, backlinks) to "don't organize, retrieve": semantic search, resurfacing ("Heads Up"), and agentic chat that can edit notes. Yet the poster child for AI-only organization, Mem, is shutting down on Jan 15, 2027. Tana has pivoted toward an agentic meeting platform. NotebookLM's lasting value is strict source grounding with clickable citations.

### Cited Findings
**Mem**
- Mem 2.0 (Oct 1, 2025) was a ground-up rebuild repositioned as an "AI Thought Partner". It is offline-first and added: Voice Mode (brain dumps and meetings without a bot), Deep Search (find by meaning), Heads Up (resurfaces relevant notes while you work or before meetings), Clean Up (reformats messy notes), Agentic Chat (creates, edits and organizes notes), and Version History. Its philosophy is that Mem does the organizing so users skip tags and categories. — [Mem blog, 2025-10-01](https://get.mem.ai/blog/mem-2-dot-0); [AlternativeTo, Oct 2025](https://alternativeto.net/news/2025/10/mem-2-0-relaunches-with-smarter-note-taking-tools-offline-support-and-a-new-agentic-chat)
- Shutdown: Mem announced in mid-Nov 2026 that the service ends Jan 15, 2027. Notes go read-only Dec 18, 2026, and billing is paused. Export is possible during the wind-down. — [Unite.ai](https://unite.ai/mem-announces-ai-note-taking-shutdown-and-pauses-customer-billing); Mem's own blog page also shows the Jan 15, 2027 shutdown notice ([Mem blog](https://get.mem.ai/blog/mem-2-dot-0)). Only one independent outlet was found.
- Sentiment: reviewers praise semantic search over folders. Complaints are an unstable iOS app with notes temporarily disappearing, tag-search bugs, no Android app, and (Mar 2026) price being "hard to justify" as competitors caught up. — [toolguide.io](https://toolguide.io/en/tool/mem/index.md); [Tooliverse, 2026](https://tooliverse.ai/tools/mem); [Saner.ai review (competitor)](https://blog.saner.ai/mem-ai-reviews)

**Tana**
- Meeting agent: a set of functions attached to a supertag, on paid plans using AI credits. After transcription it creates a summary and suggests action items, and it can be set on many supertags. — [Tana docs: meeting agent](https://tana.inc/docs/meeting-agent); [Tana meeting notetaker docs](https://tana.inc/docs/tana-meeting-notetaker)
- Tana's llms.txt now describes Tana as "an agentic meeting platform for teams" and says supertag/outliner descriptions refer to "Tana Outliner", a separate earlier product. — [tana.inc/llms.txt](https://tana.inc/llms.txt)
- Sentiment: meeting transcription and action items are rated better than many standalone tools, but the learning curve is "very steep". G2 rates it 4.5 (21 reviews) and Product Hunt 4.8 (55). — [Saner.ai Tana review, 2026 (competitor)](https://blog.saner.ai/tana-reviews); [G2](https://www.g2.com/products/tana-2025-09-29/reviews)

**Obsidian (local AI plugins)**
- Smart Connections runs a local embedding model, needs no API key, auto-indexes the vault and surfaces semantically related notes. A 2026 review calls it "a local semantic-search and link-discovery tool". Copilot for Obsidian is the chat/agent layer and can point at local Ollama or LM Studio. — [Obsidian plugin listing](https://community.obsidian.md/plugins/smart-connections); [PromptQuorum review, 2026](https://www.promptquorum.com/power-local-llm/smart-connections-review); [PromptQuorum local LLM guide, 2026](https://www.promptquorum.com/power-local-llm/local-llm-with-obsidian-2026)
- Semantic Backlinks suggests links as you type, using a local model. — [Obsidian plugin](https://community.obsidian.md/plugins/semantic-backlinks)

**NotebookLM**
- Answers are grounded only in user-uploaded sources, with clickable citations back to the passage. Paid tiers raise limits on sources, notebooks, queries and Audio/Video Overviews by 5x or more. A June 2026 blog cites 50 sources per notebook free and 300 on Plus (unverified). In March 2026 chat gained artifact creation (turning a chat into an Audio or Video Overview or a report). Audio Overviews allow interactive "Join" to ask the hosts questions. — [Google support](https://support.google.com/notebooklm/answer/16213268); [Workspace Updates, 2026-03-20](https://workspaceupdates.googleblog.com/2026/03/new-ways-to-customize-and-interact-with-your-content-in-NotebookLM.html?hl=pl); [ValueAdd VC review, 2026](https://valueaddvc.com/blog/notebooklm-review-2026-300-sources-per-notebook-audio-overviews-and-what-googles-ai-research-tool-replaces); [VentureBeat (interactive hosts)](https://venturebeat.com/ai/notebooklm-updates-business-to-plus-more-audio-all-users-interact-with-ai-hosts/)
- Unverified: one guide claims NotebookLM was renamed "Gemini Notebook". No second source was found. — [DigitalOcean, 2026](https://www.digitalocean.com/resources/articles/what-is-notebooklm)

### Inferences
- "No organization needed" sells, but Mem's shutdown suggests that auto-organization plus chat alone does not support a standalone paid business. Users praised retrieval while complaining about reliability (data vanishing). For a memory app, durability and trust in the data come before AI cleverness.
- A strong privacy-first pattern is Obsidian-style: local embeddings, related-notes suggestions, and plain, exportable storage. It maps well onto on-device iOS (Foundation Models plus local vector search).
- NotebookLM shows that tight grounding with click-through citations makes users trust AI answers over personal data. For OpenListen, the equivalent is each answer linking to a timestamped transcript moment.

### Gaps
- No 2025–2026 sources were found on Reflect's AI features (backlinks, AI chat), Logseq AI plugins, or a Notion AI review of second-brain use. Not covered.
- No hard data on which AI features users keep using (no retention or feature-usage stats published by Mem, Tana or Notion).

## 3. Apple's native intelligence and third-party APIs

### Takeaway
Apple now ships on-device, suggestion-style memory features: suggested reminders extracted from any app, auto-categorized Reminders lists, call recording with transcripts and summaries in Notes, and Journal suggestions. The personal-context Siri slipped from iOS 26.4. Third-party apps can plug in through EventKit (Reminders and Calendar), App Intents (Siri, Spotlight, Shortcuts, interactive snippets, Visual Intelligence), the Journaling Suggestions picker, and the on-device Foundation Models framework.

### Cited Findings
- Reminders in iOS 26: Apple Intelligence suggests reminders from any app, even with Reminders closed. Sharing text or a web page to Reminders extracts action items (for example from emails, or recipe ingredients). Suggestions appear in a "Siri Suggestions" section for the user to add, so they are a review queue, not auto-added. Auto-Categorize, with explicit permission, creates sections inside a list and sorts tasks into them (for example Work, Home, Health, Financial Tasks). Requires iPhone 15 Pro, 16 or later, and is labeled beta. — [Apple Support 124025](https://support.apple.com/124025); [9to5Mac, 2025-06-17](https://9to5mac.com/2025/06/17/heres-everything-new-in-reminders-with-ios-26/); [9to5Mac, 2025-08-15](https://9to5mac.com/2025/08/15/reminders-in-ios-26-has-a-powerful-new-tool-for-organizing-tasks/); [Neowin](https://www.neowin.net/news/exploring-ios-26-5-new-features-you-can-find-in-the-reminders-app/)
- Notes and call recording (iOS 18.1, Oct 2024, older source): phone and FaceTime audio calls can be recorded, with the recording and transcript saved in Notes. All participants hear an automated notice that recording has begun. Summaries require Apple Intelligence. Transcription itself is reported as not an Apple Intelligence feature (MacRumors calls it AI-powered and on-device, so sources conflict). — [Apple Support 121583](https://support.apple.com/es-us/121583); [MacRumors, 2024-07-29](https://macrumors.com/2024/07/29/ios-18-1-call-recording-and-transcribing); [Tom's Guide](https://tomsguide.com/phones/iphones/how-to-summarize-audio-recordings-on-your-iphone-with-apple-intelligence); [MacRumors how-to](https://www.macrumors.com/how-to/ios-record-your-phone-calls/)
- Journaling Suggestions API (iOS 17.2+): `JournalingSuggestionsPicker` is a SwiftUI view that runs in a separate process. The app receives only what the person selects (photos, workouts, places, and from iOS 18 State of Mind). It requires the Journaling Suggestions capability. The June 2025 update added iPadOS plus new media and State of Mind types, and apps can receive suggestions when a person taps a system notification. — [Apple docs](https://developer.apple.com/documentation/journalingsuggestions/journalingsuggestionspicker.md); [Apple doc updates](https://developer.apple.com/documentation/updates/journalingsuggestions.md); [WWDC24 session 10209](https://developer.apple.com/videos/play/wwdc2024/10209/)
- App Intents (WWDC25): app content is modeled as app entities. Interactive snippets (with buttons and live-updating info) appear in Spotlight, Siri and Shortcuts. Shortcuts actions run from Spotlight on Mac. Session 275 covers snippets and Visual Intelligence integration. — [WWDC25 session 281](https://developer.apple.com/videos/play/wwdc2025/281); [WWDC25 session 260](https://developer.apple.com/videos/play/wwdc2025/260?time=134); [WWDC25 session 275](https://developer.apple.com/videos/play/wwdc2025/275)
- Foundation Models framework (WWDC25): on-device, private and free. It is optimized for summarization, extraction, classification and tagging, with a context of about 4,000 tokens (from Apple's lab summary). WWDC26 material describes a newer version that can use other providers, plus an App Intents testing framework (details not verified). — [Apple Developer Forums, WWDC25 group lab](https://developer.apple.com/forums/thread/792763); [WWDC26 Apple Intelligence guide](https://developer.apple.com/wwdc26/guides/apple-intelligence/)
- Siri personal context, announced with on-screen awareness and cross-app actions, was to be Gemini-powered (Apple and Google confirmed this in Jan 2026). It did not ship in iOS 26.4 and was retargeted to iOS 26.5 and iOS 27 per Gurman. Whether it shipped by Dec 2026 is unverified. — [MacRumors, 2026-01-12](https://www.macrumors.com/2026/01/12/google-gemini-next-generation-siri/); [9to5Mac, 2026-03-20](https://9to5mac.com/2026/03/20/apples-gemini-powered-siri-upgrade-could-still-arrive-this-month/); [9to5Mac, 2026-02-11](https://9to5mac.com/2026/02/11/apple-reportedly-pushing-back-gemini-powered-siri-features-beyond-ios-26-4/)

### Inferences
- Apple's own design pattern is suggestions in a review section, plus opt-in auto-categorization. OpenListen can mirror this: extracted to-dos land in a "Suggested" inbox, and only confirmed ones are written to Apple Reminders through EventKit, so they show up natively on Watch, Mac and Siri.
- Exposing people, memories and to-dos as App Intents entities lets them appear in Spotlight and Siri, and in personal-context Siri if it ships, without a cloud dependency.
- The Foundation Models context of about 4K tokens (WWDC25 figure) means all-day transcripts need chunked, hierarchical summarization (segment, then conversation, then day), not single-pass prompts.
- Journaling Suggestions is input-only: your app can receive the user's moments (places, workouts, photos), but it cannot push its own suggestions into Apple Journal. Not confirmed by a source beyond the API docs' description of the picker.

### Gaps
- iOS 27 (WWDC26) changes to Reminders, Notes or Journal were not researched in detail. Not verified.
- No primary source was checked for Apple Intelligence action items in Mail or Messages, or for a Spotlight semantic-indexing API (CoreSpotlight) in iOS 26.

## 4. Microsoft Recall: design, controversy, changes, lessons for always-on capture

### Takeaway
Recall was announced as an opt-out feature that stored screenshots of everything in a locally readable database. After a security backlash it was delayed and relaunched (GA in April 2025) as opt-in, with encryption gated by biometrics, enclave isolation, and sensitive-data filtering. Even so, the filtering leaks, and third-party apps (Signal, Brave, AdGuard) actively block it.

### Cited Findings
- The Sept 2024 rework made Recall opt-in (it had been opt-out). Snapshots and the vector database are encrypted, with keys in the TPM released only after Windows Hello. Sensitive processes run in a VBS Enclave. Sensitive-info filtering (passwords, national IDs, credit cards) is on by default, with Purview integration for enterprises. Users can remove Recall entirely. — [Microsoft Windows blog, 2024-09-27](https://blogs.windows.com/windowsexperience/2024/09/27/update-on-recall-security-and-privacy-architecture/); [The Register, 2024-09-27](https://www.theregister.com/2024/09/27/microsoft_has_some_thoughts_about/); [PCWorld](https://www.pcworld.com/article/2470708/microsoft-now-confirms-you-can-opt-out-of-and-remove-windows-recall.html) (older sources)
- Filter failures: in a Tom's Hardware test the filter still captured credit card and SSN numbers, mainly in PDF forms. The author argued an AI filter cannot catch every case. — [Tom's Hardware](https://www.tomshardware.com/software/windows/microsoft-recall-screenshots-credit-cards-and-social-security-numbers-even-with-the-sensitive-information-filter-enabled)
- GA on April 25, 2025 on Copilot+ PCs. Recall excludes most private/incognito browser windows. Signal enabled "Screen security" by default (a DRM flag that blanks captures, which can interfere with accessibility tools), saying "Microsoft has simply given us no other option". Brave and AdGuard block Recall by default. — [TechRepublic, Apr 2025](https://www.techrepublic.com/article/news-microsoft-recall-expands-rollout/); [Windows Central, May 2025](https://www.windowscentral.com/software-apps/microsoft-has-simply-given-us-no-other-option-signal-blocks-windows-recall-to-secure-your-messages); [Engadget](https://engadget.com/ai/brave-and-adguard-now-block-microsoft-recall-by-default-152601475.html)

### Inferences (lessons for OpenListen)
- Always-on capture must be opt-in, with encryption at rest gated by device authentication (Face ID / Keychain with data protection) and an easy "pause" and "delete last N minutes".
- Automatic sensitive-data filters will leak. Pair them with user-facing exclusions (pause zones by place or time, "forget this") rather than claiming the filter is complete.
- Bystanders are the wearable's version of Signal's complaint. Others in the conversation never opted in, so consent cues and local-only processing matter more for audio than for screens.

### Gaps
- No 2026 Recall updates (new filters, EU changes, usage data) were found or checked.
- No data on how many users enabled Recall after it became opt-in.

## 5. Cross-cutting: noise reduction (review queues, confidence, confirmation), citations to source moments, retention evidence

### Takeaway
All-day wearables (Bee, Limitless) are judged better at "recall" than at accurate records. Their failure modes are TV/media bleed, not telling the wearer from others, and mis-ranking what matters. The working mitigations are review queues (Bee's swipe-to-verify facts, Apple's Suggested reminders), grounding answers in cited source moments (NotebookLM, Granola, Fireflies), and consent features. Hard retention data is essentially unpublished.

### Cited Findings
- Bee (The Verge review via VICE, Mar 2025): it can't tell the wearer's voice from coworkers, family or TV characters, and it logged an Abbott Elementary plot point as a fact about the user's life. Over time it generated "fanfiction-like" facts from the media she consumed. It suggested carrying Lactaid after a joke. Facts appear as swipe-to-verify cards, a good idea but poorly executed. — [VICE, 2025-03-18](https://vice.com/en/article/this-ai-memory-device-records-your-life-and-gets-most-of-it-wrong)
- Engadget's review of the Bee Eclipse (7.2/10) said summaries and suggested actions depend on good transcripts, and Bee is bad at filtering background noise like TV. TechCrunch (Jan and May 2026) found summaries relatively good but raw transcripts "a bit of a mess", and the reviewer felt "intrigued and slightly creeped out". — [Engadget](https://engadget.com/2340613/bee-eclipse-review-ai-note-taker-with-room-to-improve/); [TechCrunch, 2026-01-12](https://techcrunch.com/2026/01/12/hands-on-with-bee-amazons-latest-ai-wearable); [TechCrunch, 2026-05-24](https://techcrunch.com/2026/05/24/i-tried-amazons-bee-wearable-and-am-both-intrigued-and-slightly-creeped-out/)
- Limitless Pendant: one reviewer questioned how useful it is to query what was recorded. A 2026 review highlights a built-in consent chime and "Consent Mode" as differentiators. — [Salsop Substack](https://salsop.substack.com/p/is-limitless-pendant-the-future-of); [Layer3Labs, 2026](https://www.layer3labs.io/gear/reviews/limitless-pendant)
- Review-queue patterns in shipped products: Apple's Siri Suggestions section in Reminders (suggest, then the user adds) ([Apple Support](https://support.apple.com/124025)); Tana "suggests" action items rather than creating tasks ([Tana docs](https://tana.inc/docs/meeting-agent)); Bee's swipe-to-verify facts ([VICE](https://vice.com/en/article/this-ai-memory-device-records-your-life-and-gets-most-of-it-wrong)).
- Citations back to source: NotebookLM's clickable citations ([DigitalOcean, 2026](https://www.digitalocean.com/resources/articles/what-is-notebooklm)); Granola Chat's inline citations ([Granola version history](https://granola.ai/version-history)); Fireflies' cross-meeting answers with citations ([GoTranscript](https://gotranscript.com/public/fireflies-fred-automate-meetings-notes-workflows)).
- Proactive resurfacing as a retention hook: Mem's "Heads Up" resurfaces notes before meetings ([Mem blog](https://get.mem.ai/blog/mem-2-dot-0)); Granola's "Prep me" recipe and daily "agent brief" ([Granola blog](https://www.granola.ai/blog/say-hello-to-recipes); [Granola version history](https://granola.ai/version-history)).

### Inferences
- Recommended noise stack for OpenListen: (a) speaker/self detection and a media-audio classifier before extraction; (b) every extracted to-do, fact or person-note carries a confidence score and a source quote with a timestamp; (c) low-confidence items go to a fast triage queue (accept, edit or dismiss, ideally from a notification or the Watch); (d) dismissals are fed back as negative examples or rules ("ignore TV", "ignore this place").
- The products with the strongest ongoing engagement hooks deliver the memory to the user at the right moment (pre-meeting prep, a daily brief or review) rather than waiting for a query. A daily review that doubles as the triage queue is the natural fit for a wearable.
- Mem's shutdown and Bee's "tape recorder" verdict suggest that accuracy and trust, not feature count, decide whether a second brain survives.

### Gaps
- No published retention or DAU figures were found for any second-brain or meeting app, and no A/B evidence on whether confirmation queues raise or lower engagement. Treat retention claims as hypotheses.
- No published action-item precision/recall benchmarks from vendors or independent testers.
