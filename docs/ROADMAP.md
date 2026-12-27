# Roadmap

Status as of December 2026. ✅ done · 🔨 next · ⏳ later

## 0. Foundation ✅

- ✅ Builds with Xcode 26 or 27 for iOS 26+ (iOS 27 APIs behind `#if compiler(>=6.4)` + `#available`).
- ✅ Bee protocol, pairing (AccessorySetupKit), background reconnect, encrypted audio capture, widget,
  Live Activity, event log, Shortcuts (from FreeBee).
- ✅ Local pipeline: Silero VAD → Parakeet v3 → pyannote speakers → Apple on-device notes, to-dos and a daily digest (from FreeBee).
- ✅ Confirmed on a **Bee Frontier** (December 2026): pairing, audio key, decryption, battery in mV.
- ✅ Processes automatically while the app is open (on open and when a recording closes); setting to turn off.
- ✅ `OpenListenKit`: model providers (Apple on-device, Ollama/LM Studio, OpenAI-compatible, Anthropic),
  privacy router, provider-agnostic summarizer, SQLite memory, agent with confirmation gate, wake-phrase
  detector, Memory/Gmail/Calendar/MCP connectors, Google sign-in. 51 tests, plus opt-in runs of the real
  Apple and LFM3 models.

## 1. Wire the brain into the app 🔨

- ✅ `Packages/OpenListenKit` is a local package of `App/OpenListen.xcodeproj`.
- ✅ **Vision** tab: a chat thread with the assistant. Type a command, or say "OK Vision, …" to the Bee:
  commands found in processed transcripts land in the thread (run automatically while the app is open,
  else waiting with a Run button). Write actions show as cards with Approve / Edit / Decline.
- ✅ Settings → Assistant: name (wake phrase), model (Apple on-device, LFM3 1.7B open model on the
  phone, Claude, Ollama/LM Studio), Gmail sign-in ([setup](GMAIL_SETUP.md)).
- ✅ **LFM3 1.7B on the phone** (MLX Swift, `OpenListenLocal`): downloaded once (~1 GB, pinned revision,
  checksummed), native tool calls. Works on the Frontier for "summarise my last email" and draft replies.
  Runs only while the app is open (no GPU in the background). Why this model: [research](research/agent-models/README.md).
- ✅ **Router first**, for every model (December 2026): Apple's model sorts each command in one constrained call
  (summarise an email, find emails, draft a reply, or other), code fetches exactly the email(s), and the chosen
  model only writes the answer. 25 of 25 real-style commands routed right; LFM3 answers held commands in 3–8 s
  with one tool call (was 8 calls, 41 s). Calendar, to-dos and memory questions still go to the agent.
- ✅ **Locked phone**: when a short recording (≤ 3 min) ends while the app isn't on screen, Apple Speech
  transcribes it at once (24 s of audio in 1.5 s, phone locked, iOS 27). An "OK Vision" command runs on
  Apple's model (LFM3 needs the GPU, which background apps don't get; on the CPU it took 6 minutes a token),
  and the answer or a draft arrives as a notification. Approve needs Face ID. Not run again when the
  recording is processed later.
- ✅ **Fixed email steps** with Apple's model: it only sorts the command (summarise an email, draft a reply,
  or other) and writes the text; code finds the email and saves the draft. 10 of 10 real commands sorted
  right. Other commands still go to the agent.
- ✅ Each processed conversation (summary + transcript) goes into `MemoryStore` for the assistant to search.
- 🔨 **Models screen**: test the connection, set the ceiling per task. Defaults: everything on-device.
- 🔨 In `Processor.summarize`, use `NoteTaker` when the summarize task routes to on-device, and
  `TranscriptSummarizer` otherwise. Write each conversation's notes, to-dos, facts and people into `MemoryStore`.
- 🔨 Answers cite the conversation and jump to the audio.
- 🔨 Confirmation as a notification action, for commands processed while the phone is locked.

## 2. Talk to it 🔨

- ✅ **Hold to talk**, the main way to ask (December 2026, Bee Frontier, iPhone 17 Pro, iOS 27.2.1). The Bee
  does push-to-talk itself: the press mutes it, the hold turns the microphone on, the release mutes it again.
  So the words arrive as their own recording; `HoldToTalk` transcribes it with Apple Speech, runs it as a
  `.buttonHold` command, and keeps it out of conversations and to-dos. Recording turns back on if the hold
  interrupted it. Measured: words 0.3–0.6 s after release, answers 3 s (LFM3, app open) to 10–22 s (email
  steps on Apple's model, phone locked).
- 🔨 Recording turned back on after a hold: built, not yet confirmed on the Bee.
- ✅ **Feedback for held commands**: a chime in headphones (a "Heard you" notification when the phone is locked
  without them; a tap and chime with the app open) as soon as the words are heard, a low tone when none were,
  and, if turned on, the answer read aloud, through headphones only. Confirmed with AirPods on a locked phone.
- 🔨 Faster email commands (most of the 10–22 s is the Gmail fetch and Apple's model).
- 🔨 Hands-free confirm: "Send it?" → hold and say yes/no.
- ⏳ **"OK Vision" (experimental, off for new installs)**: commands found when a recording is processed, and
  short recordings checked as they end while locked. Kept for hands-free use; off by default because of false
  triggers (TV, other people) and the battery cost of checking every short recording.
- ⏳ **Live wake phrase**: SpeechTranscriber on the live stream, `WakePhraseDetector` on its partial results,
  only if a locked-phone soak test shows it survives the CPU monitor and battery is acceptable.
- ✅ Commands found in processed transcripts go to the Vision thread (with a Run button when "OK Vision" is off).

## 3. Connectors

- ✅ Google sign-in (ASWebAuthenticationSession + PKCE, your own OAuth client) as an `AccessTokenProvider`; Gmail on.
- 🔨 Calendar & Reminders (permissions strings, settings toggle).
- 🔨 MCP servers screen: add by URL, OAuth when the server asks for it, per-tool on/off.
- ⏳ Native: Apple Notes/Contacts/Messages drafts (where iOS allows), Outlook (Microsoft Graph), Slack.
- ✅ **Promises that write themselves** (December 2026): an accepted promise that sounds like an email gets a
  Draft Email button. Code finds the address in Gmail (people you've emailed in the last 2 years); Apple's
  on-device model writes the draft; it is saved to Gmail Drafts only, never sent. Days and numbers nobody said
  are marked "Check this". Eval: 8 invented promises in English and Hinglish, all greeted by first name, with a
  placeholder for the attachment and nothing unsaid.
- ⏳ Next for drafts: prepare them automatically after the conversation and offer them in the inbox.

## 4. Second brain 🔨

Built from the research in [`docs/research/second-brain/`](research/second-brain/README.md) and measured
with [`docs/EVAL.md`](EVAL.md). The aim: do a few things more reliably than Bee does, on the phone.

- ✅ **Evaluation set and runner** (`openlisten-eval`): synthetic, held-out and blind conversations; your
  own exported to `eval/` (git-ignored). Scores to-dos, recall and completion.
- ✅ **Commitment extractor**: code picks candidate turns and decides whose they are, Apple's model judges
  each one, code resolves dates. Blind set: precision 87% (was 41%), no to-dos from TV (was 10).
- ✅ **Suggestion inbox**: Add or Dismiss with a reason; "Maybe" when words and model disagree; repeats
  across conversations count as mentions, not copies.
- ✅ **To do / Waiting on / Done**, edit task and date, quote plays the moment.
- ✅ **Apple Reminders**, one way, completion mirrored back.
- ✅ **Evening digest** once a day at a set hour (commitments first, from the to-dos), **morning brief**,
  **weekly review** with a Sunday reminder. No ping after every conversation.
- ✅ **Ask your conversations**: hybrid keyword + on-device vector search over every line, time words parsed
  in code, answers that cite moments you can play, "I couldn't find that" over a guess.
- ✅ **People pages**: last talked, open loops both ways, topics, quotes. Names from the speakers you named.
- ✅ **Looks done?**: a later "I sent it" suggests closing the matching to-do; you confirm.
- ✅ **Forget the last 5/15/60 minutes**; deleting a conversation clears its memory and reminders too.
- ✅ **Markdown vault export** (Obsidian): a note per conversation, person and day, linked.
- ✅ **Doctor visit summary** (December 2026): on any conversation, ⋯ → Doctor Visit Summary. Apple's on-device
  model lists why you went, findings, medicines (start, change, stop), tests, follow-up, warning signs and advice,
  each with the words it came from. Code checks every quote is in the transcript (or drops the item) and every
  number in a dose was said nearby (or marks it "check this"); a second pass catches medicines to stop. Always
  on device. Eval: 8 invented visits in English and Hinglish, all medicines found and no unsaid number shown as
  fact, on two runs (`OPENLISTEN_APPLE_MODEL=1 swift test --filter VisitLive`); about 10 s on an iPhone 17 Pro.
- ✅ **Medicine reminders** (v0.1.0): "Remind Me to Take It" on a medicine suggests times from what the doctor
  said ("three times a day" → 8, 2 and 8; "at night"; "every six hours"; "once a week"; Hinglish "subah aur
  raat") and an end date from the course ("for five days", counted from the visit). You edit, then repeating
  Apple Reminders are made in the OpenListen list. Nothing for "only when needed". Tests and follow-ups: "Add to
  To-dos" with a due date ("in one week" from the visit).
- ⏳ Doctor visit, next: "Looks like a doctor visit" suggestion, hold to talk "summarise my doctor visit", and
  better sorting between tests, warning signs and advice.
- 🔨 Label 60–100 of your own conversations; measure on them before trusting any number above.
- 🔨 Own-voice mode (keep only conversations you speak in); TV detection beyond "you never spoke".
- ⏳ Meeting prep before a Calendar event with someone you've talked to; relationship nudges (opt-in).
- ⏳ Facts as index keys, confirmed only when they'd drive an answer; consolidation while charging.
- ⏳ Recall with LFM3 when the app is open (longer context); Spotlight and Siri for people and to-dos.

## 5. More models

- ⏳ MLX on-device provider (Qwen-class 4B) for foreground rollups.
- ⏸ **Apple's Private Cloud Compute model** (iOS 27, 32K context, free, private): parked. It needs the
  `com.apple.developer.private-cloud-compute` entitlement, which Apple grants only to approved developers;
  without it every request fails (checked December 2026 with Xcode 27.3: the model reports "available", the
  request is refused). It also has per-app and per-user daily limits. Help wanted: [#10](https://github.com/rayl15/OpenListen/issues/10).
- ⏳ Mac companion: offload ASR and summaries to a Mac on the LAN (Bonjour, pinned key).

## Open questions to measure on hardware

From the [research](research/local-audio-pipeline.md#risks-and-open-questions):

- ~~Bee Frontier specifics~~: works. Battery events are millivolts (fixed). Firmware updates from the official app may change the protocol.
- Battery life streaming all day; whether the Bee's VAD sleep states wake on speech.
- Reconnect behaviour and percent of the day captured with the phone in a pocket.
- Whether SpeechTranscriber runs while the phone is locked (decides the wake phrase). [Research](research/apple-speech.md): undocumented either way, nobody has measured it; needs a device test.
- Hold-to-talk latency: how much of the first word is lost when unmuting on press.
