# Apple SpeechAnalyzer / SpeechTranscriber for OpenListen

Research from December 2026. **[Doc]** Apple documentation · **[Measured]** someone measured it
(including on a Mac running macOS 26.6.2) · **[Inference]** reasoning, not confirmed. The Apple Developer
Forums couldn't be read (rate-limited), so any DTS answers there are unverified.

## Background and locked phone

- **[Doc]** Neither the SpeechAnalyzer/SpeechTranscriber docs nor WWDC25 session 277 say anything about
  running in the background: no restriction, no required mode, no documented error.
- An old forum quote from Apple says "We explicitly don't support speech recognition in the
  background." That was the SFSpeechRecognizer era (error 1700); it couldn't be opened to confirm.
- **Nobody has published a measurement** of SpeechTranscriber running with the phone locked. Open-source
  apps that tried mark it "unverified, needs device" and design around it: write audio, transcribe on return.
- **[Inference]** `bluetooth-central` wakes the app per BLE event; whether a long-running analyzer keeps
  going in between is exactly the unknown.

## Runs in a separate process

- **[Doc]** WWDC25 277: the model "operates outside of your application's memory space".
- **[Measured, macOS]** Transcribing a file: about 82% CPU in `localspeechrecognition.xpc`, the calling
  app idle. The iOS process name hasn't been checked.
- **[Doc, iOS 27 notes]** Background Neural Engine access now needs an entitlement, and ANE memory is
  attributed to the app. The entitlement names Core AI, Core ML and MPSGraph, not Speech or system
  services. Whether Apple's speech service is covered is unknown.
- **[Inference]** The CPU monitor is per process, so the XPC service probably has its own budget, with
  energy charged to the app.

## Streaming and latency

- Input is an `AsyncStream<AnalyzerInput>`. Warm-up `prepareToAnalyze(in:)`, `modelRetention`,
  `finalize(through:)`, volatile (partial) results.
- **[Measured]** `bestAvailableAudioFormat` is 16 kHz mono **Int16** for en-IN; a wrong format gives no
  text and no error.
- **[Measured, others]** Without `.fastResults`, partial results only arrive at the end of input; with it,
  about 1.1–1.5 s in. Cold model load about 110 ms; 2–20 ms retained. 0.3–0.5 s warm on an iPhone 16e.
- No published iPhone battery or CPU figures.

## Languages

- **[Measured, macOS 26.6.2]** SpeechTranscriber: 30 locales, **en-IN yes, hi-IN no**.
  DictationTranscriber (the older on-device model): 54 locales **including hi-IN**, plus
  `contextualStrings` and custom vocabulary.
- Reports say macOS 27.2 lists 45 SpeechTranscriber locales; unconfirmed on iOS 27.
- Assets come through `AssetInventory`; the English one is 379 MB on macOS.

## Accuracy (word error rate, lower is better)

| Benchmark | SpeechTranscriber | Whisper | Parakeet |
|---|---|---|---|
| Argmax, earnings22 (June 2025 beta) | 14.0% | 12.8% (small.en) | 11.7% (v2) |
| Inscribe, LibriSpeech clean / other | 2.12% / 4.56% | 3.74% / 7.95% (Small) | — |

Speed (Argmax): SpeechTranscriber 70×, Whisper small 35×, Parakeet 359× real time. No Indian-English
benchmarks found.

## Wake words

- **[Doc]** No keyword-spotting API. `contextualStrings` only biases recognition (documented for
  DictationTranscriber).
- Options: Porcupine or another small keyword model on CPU; or run the transcriber only on speech
  segments (VAD) rather than always.

## App Review 2.5.14

Recording needs "a clear visual and/or audible indication". BLE audio doesn't show the orange mic dot,
so OpenListen's own indicator (Live Activity, Dynamic Island) matters.

## What this means for OpenListen

1. **Keep the design**: capture to disk in the background, transcribe when the app is open (now
   automatic) or overnight. Nothing documents live transcription behind the lock.
2. **Parakeet stays the default** for recordings: more accurate and 5× faster than SpeechTranscriber.
3. **SpeechTranscriber for short commands** (hold to talk): no 480 MB download of our own, fast warm start.
   Use `[.volatileResults, .fastResults]`, `prepareToAnalyze`, retain the model, convert to Int16.
4. **Hindi**: DictationTranscriber (hi-IN) until SpeechTranscriber gains it.

## One-day device test (iPhone 17 Pro, iOS 27)

1. Log `supportedLocales` for both transcribers.
2. Feed BLE audio to an analyzer in the foreground, lock for 30 minutes, log result timestamps and errors.
3. Repeat, creating the analyzer while locked.
4. With and without the inference entitlement (needs a paid developer account).
5. Find the iOS speech process with `log stream`; look for `cpu_resource` / jetsam reports.
6. Battery drop over 60 minutes with MetricKit.

## Sources

- [WWDC25 277](https://developer.apple.com/videos/play/wwdc2025/277/) ·
  [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) ·
  [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber) ·
  [DictationTranscriber](https://developer.apple.com/documentation/speech/dictationtranscriber) ·
  [AnalysisContext](https://developer.apple.com/documentation/speech/analysiscontext)
- [iOS 27 release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) ·
  [continued-processing inference entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.inference) ·
  [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- Locales: [Logue #41](https://github.com/bitwize-ai/Logue/issues/41) ·
  [t3code #53487](https://github.com/pingdotgg/t3code/discussions/53487) ·
  [orca #53918](https://github.com/stablyai/orca/issues/53918)
- Background attempts: [joeblau/voice #112](https://github.com/joeblau/voice/pull/112) ·
  [journal #1252](https://github.com/2002Bishwajeet/journal/issues/1252) ·
  [M1K3 #909](https://github.com/Round-Tower/M1K3/pull/909)
- Latency: [justspeaktoit #1385](https://github.com/crmitchelmore/justspeaktoit/pull/1385) ·
  [TypeWhisper #2204](https://github.com/TypeWhisper/typewhisper-mac/issues/2204) ·
  [dev.to: SpeechAnalyzer on a live mic](https://dev.to/simple_memo/ios-26s-speechanalyzer-on-a-live-mic-the-5-things-the-docs-dont-tell-you-2ng5)
- Accuracy: [Argmax](https://www.argmaxinc.com/blog/apple-and-argmax) ·
  [Gigazine](https://www.gigazine.net/gsc_news/en/20260714-apple-speech-analyzer-benchmark/) ·
  [Picovoice](https://picovoice.ai/blog/ios-speech-recognition/)
