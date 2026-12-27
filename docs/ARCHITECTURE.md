# Architecture

OpenListen has two halves. The **ear** (`App/BeeKit`) keeps a Bluetooth link to the Bee alive all day and
writes what it hears to disk. The **brain** (`Packages/OpenListenKit`) turns that into notes, a searchable
memory and an assistant you can talk to. They meet in the app.

```
 Bee ──BLE──▶ BeeKit ──▶ 15-min ADTS segments on disk
 (mic,        (pair, session,        │
  button)      decrypt, reassemble)  ▼
                               BeePipeline (Silero VAD → Parakeet ASR → pyannote speakers)
                                     │ transcript with "Me" and named speakers
                                     ▼
                          OpenListenAI.TranscriptSummarizer ──▶ OpenListenMemory (SQLite FTS5)
                          (or Apple's @Generable NoteTaker)      conversations · facts · to-dos ·
                                                                  people · notes · commands
                                                                        ▲
 Bee button hold / "OK Vision" ──▶ OpenListenAgent.Assistant ──tools──┤
                                     │  ModelRouter picks a model       ├─ MemoryConnector
                                     │  per task and privacy ceiling    ├─ GmailConnector
                                     ▼                                  ├─ AppleCalendarConnector
                               ConfirmationHandler (draft → you confirm)└─ MCPConnector (anything)
```

## Layout

| Path | What's in it |
|---|---|
| `App/OpenListen.xcodeproj` | The iOS app, widget and UI tests. iOS 26+, Xcode 26+ (uses iOS 27 APIs when built with Xcode 27). |
| `App/OpenListen/` | SwiftUI app: `Model/BeeStore.swift` runs the connection, `Model/Processor.swift` runs the pipeline, `Views/` the screens. |
| `App/BeeKit/` | Swift package: `BeeProtocol` (framing, commands, CBOR, SMP, AES-CTR + ADTS), `BeeKit` (CoreBluetooth central, request client, recorder, simulated Bee), `BeePipeline` (VAD, ASR, diarization, notes). |
| `App/BeeWidget/`, `App/Shared/` | Home/Lock Screen widget, Live Activity (the recording light) and the snapshot they share with the app. |
| `Packages/OpenListenKit/` | Swift package, iOS 26 / macOS 26, testable on a Mac with `swift test`. |
| `tools/beekit/` | Python CLI for the Mac: protocol debugging and the one-time key extraction. |
| `docs/` | Protocol, setup, this file, roadmap, research. |

## The ear: capture first, think later

The whole design follows from three facts (details in [`research/local-audio-pipeline.md`](research/local-audio-pipeline.md)):

1. **The Bee keeps no audio.** Every second the phone isn't connected is lost. The link *is* the product:
   pending `connect()` on every drop, AccessorySetupKit so iOS relaunches the app, a session that's only
   "ready" once decrypted frames arrive, a watchdog.
2. **iOS limits background compute.** Neural Engine access in the background needs a special entitlement,
   there's no background GPU, and a CPU monitor kills busy apps. So the Bluetooth wake path only
   decrypts and appends AAC to disk (~14 MB/hour). Transcription and summaries run in the foreground,
   on "Process Now", or overnight on the charger.
3. **Apple's on-device model has a ~4K-token window.** Summaries are map-reduced: notes per chunk,
   then notes merged.

## The brain: OpenListenKit

### `OpenListenAI`: any model, with a privacy ceiling per task

`LanguageModelProvider` is one small protocol: messages + tools in, text + tool calls out. Implementations:

| Provider | Locality | Notes |
|---|---|---|
| `AppleOnDeviceProvider` | on device | Foundation Models. Free, private, small. Never Private Cloud Compute. |
| `OpenAICompatibleProvider.ollama/.lmStudio` | local network | A Mac on your Wi-Fi running Ollama, LM Studio or llama.cpp. Big models, nothing leaves home. |
| `OpenAICompatibleProvider.openAI/.openRouter` | cloud | Also Groq, Together, Mistral... anything OpenAI-compatible. |
| `AnthropicProvider` | cloud | Claude via the Messages API. |
| MLX on device | on device | Planned (Qwen-class 4B for foreground daily rollups). |

`ModelRouter` decides which provider handles each `ModelTask` (`summarize`, `remember`, `assistant`).
Each task has a **ceiling** (`onDevice` < `localNetwork` < `cloud`), defaulting to on-device. So
"summaries of everything I hear stay on the phone, but voice commands can use Claude" is two settings,
and the router refuses rather than quietly sending data further than you allowed.

`PromptedToolsProvider` gives tool calling to models without it (Apple's model, small Ollama models): the
tools are described in the prompt and the model answers in JSON.

`TranscriptSummarizer` is the provider-agnostic version of BeePipeline's `NoteTaker`: title, summary, to-dos
with quotes, topics, **facts** and **people** (for the second brain), and a media flag.

### `OpenListenMemory`: the second brain

`MemoryStore` is an actor over SQLite with an FTS5 index (porter stemming, BM25 ranking). Kinds:
`conversation`, `fact`, `todo`, `note`, `person`, `command`. Every memory keeps a `sourceID` back to its
conversation, so an answer can always link to the words and the audio, and deleting a conversation
deletes everything learned from it. Semantic search (embeddings, hybrid ranking) comes later as a
second index keyed by the same ids.

### `OpenListenAgent`: commands, draft, confirm

- **`WakePhraseDetector`**: finds "OK/Okay/Hey Vision" in transcribed text despite recognition variants
  ("o.k. vision", "ok visions"), and splits a transcript with several commands.
- **`Agent`**: the tool loop. Ask the model → run the tools it picks → feed results back → repeat until
  it answers (with a step limit).
- **`ToolRisk`**: `read` and `local` run straight away; `write` (a draft, a reminder) and `send` (an email)
  stop at the **`ConfirmationHandler`**. You see the exact draft and can approve, edit or decline. A
  decline goes back to the model as a result, so it can adjust; nothing runs without your yes.
- **`Assistant`**: wires it together. It picks the model through the router, strips the wake phrase, runs the
  agent with the enabled connectors, and logs what happened as a `command` memory.

How a command arrives (`CommandSource`):

| Source | How | Status |
|---|---|---|
| `buttonHold` | Hold the Bee's button, speak, release (`A002` pressed/released). The Bee mutes on the press, turns its microphone on for the hold and mutes on release, so the words arrive as their own recording; `HoldToTalk` transcribes it with Apple Speech and runs it. The app turns recording back on if the hold interrupted it. | **The main way to ask.** Working on a Frontier: words in 0.3–0.6 s after release, answers in 3–22 s |
| `lockedPhone` | "OK Vision" in a short recording, checked with Apple Speech as it ends while the app isn't on screen (`LockedListener`) | Experimental, off for new installs |
| `transcript` | "OK Vision, remind me..." found when the day is processed | Experimental, off for new installs: found commands wait with a Run button |
| `wakePhrase` | Live transcription (SpeechTranscriber) watches for "OK Vision" | Not built: background live ASR is unproven on iOS 27 |
| `app` | Typed or dictated in the app | Easy |

### `OpenListenConnectors`

| Connector | Tools | Confirm? |
|---|---|---|
| `MemoryConnector` | `search_memory`, `remember` | no (local) |
| `GmailConnector` | `gmail_search`, `gmail_read`, `gmail_draft_reply`, `gmail_send_draft` | draft and send |
| `AppleCalendarConnector` | `calendar_events`, `calendar_add_event`, `reminders_add` | adding |
| `MCPConnector` | whatever the server publishes, prefixed with its name | everything not marked read-only |

`MCPConnector` is the extension point. Any [Model Context Protocol](https://modelcontextprotocol.io)
server (Slack, Notion, Linear, GitHub, Home Assistant, your own on a Mac) becomes a connector without
an app update. To add a native connector, implement `Connector` and return `AgentTool`s with honest
`ToolRisk`s. The tests show the pattern with a mocked network.

## Privacy rules (non-negotiable)

1. Audio never leaves the phone. Only text (transcripts, notes, commands) can go to a model, and only up
   to the task's ceiling.
2. Default ceilings are on-device. Cloud is opt-in per task, and the UI shows where each answer came from.
3. Anything that writes outside OpenListen or reaches other people needs an explicit yes.
4. Keys and tokens live in the Keychain. Nothing personal goes in git (`.gitignore` covers captures,
   traces and `secrets.json`).
5. The recording state is always visible (Live Activity), and mute is one action away everywhere.
