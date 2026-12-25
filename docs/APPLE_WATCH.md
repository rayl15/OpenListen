# Apple Watch

OpenListen on the Watch is a second microphone you start yourself, plus your to-dos on your wrist. It
doesn't record all day: watchOS only lets an app use the microphone after you start it (all-day
recording would need a workout session, which drains the Watch and logs fake workouts).

<p align="center">
  <img src="images/watch-record.png" width="180" alt="Record and Ask Vision on the Watch">
  <img src="images/watch-check.png" width="180" alt="Suggestions to check on the Watch">
</p>

## What it does

- **Record**: a note, or a conversation you want to keep. Tap Record, or double tap (Series 9, Ultra 2
  and later). The recording goes to your iPhone and is processed like the Bee's: transcript, notes,
  to-dos, search.
- **Ask Vision**: say a question or a command ("summarise my last email", "remind me to call Mom at 6").
  It runs on the iPhone as soon as it arrives, even with the phone locked; the answer, or a draft to
  approve, comes as a notification.
- **To-dos**: your open to-dos, soonest first, with today's digest. Tap the circle when one's done.
- **Check**: suggestions from your conversations, to add or dismiss.

Recordings wait in the Watch's outbox until the iPhone has them, so nothing is lost when the phone is
out of range. The Watch keeps no copy once one is delivered.

## How it works

| | |
|---|---|
| Audio | AAC, 16 kHz mono, re-encoded on the iPhone as ADTS like the Bee's audio (`WatchAudio`) |
| Transport | WatchConnectivity: file transfers for recordings, user-info transfers for taps, the application context for the to-do list (`WatchShared/WatchProtocol.swift`) |
| iPhone side | `App/OpenListen/Model/WatchLink.swift` |
| Watch app | `App/OpenListenWatch/` |

## Tested so far

In the simulators (December 2026): the Watch app installs with the iPhone app, the iPhone shows
"Apple Watch · Ready", to-dos, suggestions and the digest reach the Watch, and a Watch recording handed
to the iPhone is re-encoded, saved as a recording and, for Ask, passed to the assistant. File transfers
between paired simulators never arrive (the Watch reports them delivered), and Apple Speech can't install
its model in the simulator, so recording on the wrist, the transfer and the answer need a real Watch.

## Building

The iPhone app embeds the Watch app, so building it needs the watchOS platform installed in Xcode
(Settings › Components, or `xcodebuild -downloadPlatform watchOS`), even to run on an iPhone. Pick your
team for the `OpenListenWatch` target too. The Watch app installs with the iPhone app; if it doesn't
appear, open the Watch app on the iPhone and install OpenListen there.
