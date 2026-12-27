# Changelog

All notable changes to OpenListen. Versions follow [Semantic Versioning](https://semver.org); while the
version starts with 0, expect things to change between releases.

## [Unreleased]

### Promises that write themselves
- On an accepted promise that sounds like an email ("send Priya the tickets", "I'll email you the deck"),
  a **Draft Email** button finds the person's address in your Gmail, writes a short draft on the iPhone with
  Apple's on-device model, and saves it to your **Gmail Drafts**. It is never sent; you send it yourself.
- Anything attached or linked gets a placeholder like "[attach the tickets]". A day or number in the draft that
  nobody said is marked "Check this".
- The evening digest says how many promises can be drafted.

## [0.1.0] — 2026-12-27

The first release. OpenListen is an open-source iPhone companion for the Bee wearable: your conversations
are captured, transcribed and summarised on the phone, and nothing goes to anyone's server unless you
choose a cloud model. Tested on a Bee Frontier with an iPhone 17 Pro on iOS 27.2, built with Xcode 27.3.

### Listen and understand
- Pairs with your Bee (AccessorySetupKit), stays connected in the background, and captures and decrypts its
  audio on the phone.
- On-device transcription (Parakeet or Apple's SpeechTranscriber), speaker separation that learns voices
  you name, and a title and summary for each conversation from Apple's on-device model.
- Catches what you promised, what you were asked and what others owe you, in English and Hinglish, as
  suggestions with the words and the audio.

### Follow through and remember
- A to-do inbox, then To do, Waiting on and Done, synced to Apple Reminders. "Looks done?" when you later say
  you did it.
- An evening digest, a morning brief and a weekly review.
- Ask your conversations, with answers that cite the moments, which you can play. People pages. Export to a
  Markdown (Obsidian) vault. Forget the last 5, 15 or 60 minutes.

### Doctor visit mode
- **Visit summary:** on any conversation, ⋯ → Doctor Visit Summary. You get why you went, what was found,
  medicines (start, change, stop), tests, follow-up, warning signs and advice. Each line plays its moment,
  and the summary can be shared with family or a carer.
- **Checked against the recording:** every item must quote the transcript, and every number in a dose must
  have been said, or the line is marked "check this". Always on device.
- **Medicine reminders:** set repeating Apple Reminders from what the doctor said ("three times a day for
  five days"). You check and change the times first. Nothing is suggested for "only when needed".
- **To-dos:** tests and follow-ups become to-dos with a due date ("in one week" counts from the visit).

### Vision, the assistant
- **Hold to talk:** hold the Bee's button, ask, and let go. The words are ready about half a second later,
  even with the phone locked. A chime (or a "Heard you" notification) says it heard you, and answers can be
  read aloud in your AirPods.
- **Router first:** Apple's model sorts each command in one quick step, and code runs the email steps.
  Common commands answer in 3 to 8 seconds on the phone.
- Searches your memory, Gmail and Calendar, drafts replies, reminders and events, and asks before anything is
  saved or sent. Connects to any MCP server.
- **Your choice of model:** Apple on-device, LFM3 1.7B on the phone (MLX), Ollama / LM Studio / llama.cpp on
  your network, OpenAI-compatible APIs, or Anthropic.
- "OK Vision" hands-free is an experimental option, off by default.

### Known limits
- The Apple Watch app is parked: Xcode never detected the watch (help wanted, [#4](https://github.com/rayl15/OpenListen/pull/4), [#5](https://github.com/rayl15/OpenListen/issues/5)).
- Apple's Private Cloud Compute model needs an entitlement Apple grants only to approved developers
  (help wanted, [#10](https://github.com/rayl15/OpenListen/issues/10)).
- Doctor visit summaries sometimes put an item in the wrong list, such as a test under warning signs.
- Not on the App Store: build it yourself with Xcode (see the README).

[0.1.0]: https://github.com/rayl15/OpenListen/releases/tag/v0.1.0
