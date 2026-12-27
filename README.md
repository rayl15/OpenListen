<p align="center">
  <img src="docs/images/banner.webp" width="100%" alt="OpenListen: your private second brain, on your iPhone. A Bee wearable sends what it hears to an iPhone that turns it into notes and to-dos.">
</p>

# OpenListen

[![CI](https://github.com/rayl15/OpenListen/actions/workflows/ci.yml/badge.svg)](https://github.com/rayl15/OpenListen/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/rayl15/OpenListen?include_prereleases)](https://github.com/rayl15/OpenListen/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform: iOS 26+](https://img.shields.io/badge/platform-iOS%2026%2B-lightgrey.svg)](App/README.md)
[![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)](https://swift.org)
[![On-device AI](https://img.shields.io/badge/AI-on--device-green.svg)](docs/ARCHITECTURE.md)

**A private, open-source second brain for the Bee AI wearable, running on your iPhone.** On-device
transcription, conversation notes, to-dos and memory, and a voice assistant that reads your email and
drafts replies, with no account and no cloud.

An open-source iPhone companion for the **Bee** wearable (Pioneer and Frontier) that keeps everything
on your phone. It listens all day, writes notes on your conversations, builds a searchable second brain,
and does things when you ask: hold the Bee's button and say *"check my email from Priya and draft a reply."* It drafts;
you confirm.

No Bee account, no Amazon servers. Models run on the iPhone by default. You can point any task at a model on
your own Mac (Ollama, LM Studio) or, if you choose, a cloud model.

<p align="center">
  <img src="docs/images/bee.png" width="200" alt="The Bee tab: the Bee recording, with its battery and today's recording time">
  <img src="docs/images/conversations.png" width="200" alt="Conversations as cards with filter chips">
  <img src="docs/images/todos.png" width="200" alt="To-dos to check, each with the quote it came from">
</p>
<p align="center">
  <img src="docs/images/ask.png" width="200" alt="Asking who is coming for Diwali: the answer cites the moment, which you can play">
  <img src="docs/images/weekly-review.png" width="200" alt="The weekly review">
  <img src="docs/images/bee-dark.png" width="200" alt="The Bee tab in dark mode">
</p>
<p align="center"><sub>In the simulator with sample conversations: the Bee, conversations, to-dos with their quotes, an answer that cites the moment, the weekly review, and dark mode.</sub></p>

## What it does

<p align="center">
  <img src="docs/images/how-it-works.webp" width="100%" alt="How it works: 1 Listen, your Bee records the day. 2 Transcribe, speech to text on device. 3 Understand, notes, to-dos and people. 4 Remember, ask anything and hear the moment. 5 Act, hold the button and ask; it drafts, you approve. All on your iPhone, no cloud, no account.">
</p>

| | |
|---|---|
| **Listen** | Pairs with your Bee, stays connected in the background, captures the encrypted audio stream and stores it on the phone. |
| **Understand** | Transcribes on device (Parakeet or Apple's SpeechTranscriber), tells your voice from others, and writes a title and summary. Catches what you promised, what you were asked and what others owe you, in English and Hinglish, as suggestions with the words and the audio. |
| **Follow through** | A to-do inbox you check, then To do, Waiting on and Done, synced to Apple Reminders. "Looks done?" when you later say you did it. An evening digest, a morning brief and a weekly review, never a ping per conversation. |
| **Remember** | Ask "what did Priya say about the tickets?" and get an answer that cites the moments, which you can play. People pages with what each of you owes the other. Export it all as a linked Markdown (Obsidian) vault. **Doctor visit summaries**: medicines with doses, tests, follow-up and warning signs, each one playable, with anything not clearly heard marked "check this"; medicine reminders and follow-up to-dos in a tap. |
| **Act** | Hold the Bee's button, ask, and let go: a chime says it heard you, and the answer arrives in seconds, even with the phone locked, read aloud in your AirPods if you like. (Saying "OK Vision" hands-free is an experimental option.) The assistant searches your memory, email and calendar, drafts replies, reminders and events, and asks before anything is saved or sent. **Promises that write themselves**: "I'll send you the deck" becomes a Gmail draft to the right person in a tap, written on the phone and never sent for you. |
| **Extend** | Connectors for Gmail, Calendar & Reminders, and **any MCP server**, so Slack, Notion, Linear, Home Assistant or your own tools plug in without an app update. |
| **Your models** | Per-task privacy: e.g. summaries stay on the phone, commands may use Claude. Apple on-device, open models on the phone through MLX (LFM3 1.7B), Ollama / LM Studio / llama.cpp on your network, OpenAI-compatible APIs, Anthropic. |

## Status

Early, and working day to day on a Bee **Frontier**: pairing, capture, on-device transcription and notes,
and the Vision assistant. Hold the Bee's button and say "summarise my last email" or "draft a reply to Priya": Apple Speech has the words half a second after you let go, and they run on the
phone with LFM3 1.7B or Apple's model, drafts wait for your approval, and they work on a locked phone.
The second brain (to-dos, recall, people, reviews) is measured on an evaluation set:
[`docs/EVAL.md`](docs/EVAL.md). After a doctor's appointment, a visit summary lists medicines, tests and warning
signs checked against the recording, and sets medicine reminders. See [`docs/ROADMAP.md`](docs/ROADMAP.md).

**Latest release: [v0.1.0](https://github.com/rayl15/OpenListen/releases/tag/v0.1.0)**. What's in it, and its
known limits, are in [`CHANGELOG.md`](CHANGELOG.md). OpenListen isn't on the App Store: build it with Xcode
as below, or [install it without a Mac](#install-without-a-mac).

## Getting started

**Requirements:** Xcode 27 (recommended; Xcode 26 still builds) and an iPhone on iOS 26 or later (Apple
Intelligence-capable for on-device notes). Built with Xcode 27, the app also uses iOS 27's newer APIs when
they're available (Foundation Models error details, `AnalyzerInputConverter`, Swift MetricKit); developed
and tested on Xcode 27.3 with an iPhone on iOS 27.2.

1. **Get your Bee's audio key, once.** Bee encrypts audio with a per-device key from its servers, so you
   capture it during one pairing with the official app. Walkthrough: [`docs/BEE_SETUP.md`](docs/BEE_SETUP.md).
2. **Build the app.** Open `App/OpenListen.xcodeproj`, set `BEE_APP_BUNDLE_ID` in the project's build
   settings to an identifier you own (default `dev.openlisten.app`), pick your team for the `OpenListen`,
   `BeeWidgetExtension` and `BeeUITests` targets, and run on your iPhone. In the simulator, use **Try the Demo**.
3. **Pair.** Press the Bee 5 times (light flashes blue-green) and pick it in the sheet.

```bash
# the brain, on any Mac
cd Packages/OpenListenKit && swift test

# the Bee protocol, capture and pipeline
cd App/BeeKit && swift test
```

### Install without a Mac

Each release has an unsigned `OpenListen-<version>-unsigned.ipa` under **Assets** on the
[releases page](https://github.com/rayl15/OpenListen/releases/latest), built by GitHub Actions from the tagged
source. A sideloading tool signs it with your own Apple ID, on Windows or a Mac:

1. Install [Sideloadly](https://sideloadly.io) (or AltStore) on your PC and connect the iPhone by cable.
2. Drag the `.ipa` into Sideloadly, sign in with your Apple ID, and start. Turn on **Developer Mode** on the
   iPhone if asked (Settings → Privacy & Security), then trust your Apple ID under Settings → General →
   VPN & Device Management.
3. Get your Bee's key as in [`docs/BEE_SETUP.md`](docs/BEE_SETUP.md); the `beekit` step is plain Python and its tests run on Windows in CI.

Limits of a free Apple ID: the app stops opening after **7 days** and has to be installed again (your data
stays), and the home-screen widget can't share data with the app. Gmail needs your own Google client ID,
entered in Settings ([`docs/GMAIL_SETUP.md`](docs/GMAIL_SETUP.md)). A TestFlight build would remove the
7-day limit; it isn't available yet.

## How it's built

[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) covers the design. In short: `App/BeeKit` is the ear
(Bluetooth, decrypt, capture, transcription), `Packages/OpenListenKit` is the brain (models, memory, agent,
connectors), and `App/OpenListen` is the SwiftUI app that joins them. The Bee protocol is in
[`docs/PROTOCOL.md`](docs/PROTOCOL.md).

## Privacy

Audio never leaves your phone. Every task has a privacy ceiling (on device → your network → cloud),
and the default is on device. Anything that writes to another app or reaches other people needs your
explicit yes. Keys live in the Keychain. Mute is always one press away, and a Live Activity shows when
it's recording. Some places require everyone's consent to record; know the rules where you are.

## Contributing

Issues and PRs welcome, especially Bee **Frontier** reports (firmware version + `beekit info` output),
new connectors, and on-device measurements (battery, reconnects, latency). Never attach Bluetooth traces,
captures or `secrets.json`: they contain your conversations and your Bee's key.

## Credits and license

MIT. OpenListen builds on [FreeBee](https://github.com/lucataco/beefree) by lucataco and the protocol work
in [jkmills/bee-wearable-ble](https://github.com/jkmills/bee-wearable-ble). See [`NOTICE.md`](NOTICE.md).
Not affiliated with Bee or Amazon.
