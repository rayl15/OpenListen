# Roadmap

Status as of December 2026. ✅ done · 🔨 next · ⏳ later

## 0. Foundation ✅

- ✅ Builds with Xcode 26 for iOS 26+ (iOS 27 APIs behind `#if compiler(>=6.4)` + `#available`).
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
- 🔨 **Router first** (from that research): one call picks the intent and its slots, Swift runs a fixed recipe
  (fetch exactly the email, then one plain-text answer). Starts with an eval set of real spoken commands.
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

- 🔨 **Hold to talk**: on `A002 pressed`, note the time (and unmute if muted); on release, cut that span
  from the live segment, transcribe it right away (SpeechTranscriber, which is fast and doesn't need a model download),
  run `Assistant.handle(_, from: .buttonHold)`, and reply with a notification or spoken answer
  (AVSpeechSynthesizer through AirPods). Measure latency end to end.
- 🔨 Hands-free confirm: "Send it?" → hold and say yes/no.
- ⏳ **Wake phrase**: SpeechTranscriber on the live stream, `WakePhraseDetector` on its partial results.
  Behind an "experimental" switch until a locked-phone soak test shows it survives the CPU monitor and
  battery is acceptable.
- ✅ Commands found in processed transcripts go to the Vision thread.

## 3. Connectors

- ✅ Google sign-in (ASWebAuthenticationSession + PKCE, your own OAuth client) as an `AccessTokenProvider`; Gmail on.
- 🔨 Calendar & Reminders (permissions strings, settings toggle).
- 🔨 MCP servers screen: add by URL, OAuth when the server asks for it, per-tool on/off.
- ⏳ Native: Apple Notes/Contacts/Messages drafts (where iOS allows), Outlook (Microsoft Graph), Slack.
- ⏳ "Muse"-style proactive drafts: after a conversation where you promised to email someone, prepare the
  draft and put it in the inbox for one-tap confirm.

## 4. Second brain

- ⏳ Facts need two independent conversations before they're shown (avoids the official app's "25 dubious facts a day").
- ⏳ People pages: who you talked to, when, what about, open commitments both ways.
- ⏳ Semantic search: on-device embeddings + hybrid ranking with FTS5.
- ⏳ Daily and weekly rollups with a larger model (MLX on device while charging, or a Mac on the network).
- ⏳ Export everything (Markdown + JSON + audio); Obsidian-friendly.

## 5. More models

- ⏳ MLX on-device provider (Qwen-class 4B) for foreground rollups.
- ⏳ Mac companion: offload ASR and summaries to a Mac on the LAN (Bonjour, pinned key).

## Open questions to measure on hardware

From the [research](research/local-audio-pipeline.md#risks-and-open-questions):

- ~~Bee Frontier specifics~~: works. Battery events are millivolts (fixed). Firmware updates from the official app may change the protocol.
- Battery life streaming all day; whether the Bee's VAD sleep states wake on speech.
- Reconnect behaviour and percent of the day captured with the phone in a pocket.
- Whether SpeechTranscriber runs while the phone is locked (decides the wake phrase). [Research](research/apple-speech.md): undocumented either way, nobody has measured it; needs a device test.
- Hold-to-talk latency: how much of the first word is lost when unmuting on press.
