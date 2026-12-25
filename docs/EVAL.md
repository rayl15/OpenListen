# Measuring OpenListen's second brain

To-dos, memory and reviews are only worth building if they're right more often than they're noise.
The [research](research/second-brain/README.md) found that the best published action-item detection
on meeting audio is about F1 0.43, and that a model scoring 0.94 on synthetic meetings fell below 0.1
on real ones. So every change to extraction is measured on **real conversations**, labelled by hand.

## Two sets

| Set | Where | In git |
|---|---|---|
| Synthetic: fictional conversations, each aimed at one known failure (TV, hypotheticals, tasks already done, Hinglish, other people's promises) | `tools/eval/synthetic/` (14) | yes |
| Synthetic, written by a separate agent that never saw the extractor: everyday Indian and international settings, long chats, Hinglish | `tools/eval/synthetic-holdout/` (24) | yes |
| Synthetic, written blind (no access to the extractor or the other sets), with phrasings rules tend to miss ("consider it done", "count me in", "ho jayega") | `tools/eval/synthetic-blind/` (30) | yes |
| Real: your own conversations exported from the phone | `eval/device/` | **never**: it's your life and other people's words (`eval/` is git-ignored) |

## Run it

```bash
cd App/BeeKit
swift run openlisten-eval ../../tools/eval/synthetic          # --verbose: every item; --trace: every step
swift run openlisten-eval ../../tools/eval/synthetic ../../eval/device
```

It runs the same extractor as the phone (Apple's on-device model, so it needs a Mac with Apple
Intelligence on) and prints precision, recall, F1, how often the owner (you or someone else) is
right, and to-dos made from TV or other media.

## Add your conversations

1. Copy the app's database off the phone (`default.store` plus its `-wal` and `-shm`):
   `xcrun devicectl device copy from --device <udid> --domain-type appDataContainer --domain-identifier <bundle id> --source "Library/Application Support/default.store" --destination /tmp/db/default.store`
2. `python3 tools/eval/export_conversations.py /tmp/db/default.store` writes one file per conversation
   to `eval/device/`. Files already there keep their labels.
3. Label each file: replace `"labels": null` with what *should* come out. `appItems` shows what the app
   produced, as a starting point. Delete the copy of the database afterwards.

## Labels

```json
"labels": {
  "media": false,
  "items": [
    { "task": "Send Sam the deck", "owner": "me", "quote": "I'll send you the deck by Friday", "due": "Friday" },
    { "task": "Arjun emails the client", "owner": "other", "quote": "I'll email them tomorrow morning" }
  ]
}
```

- **An item** is something that should land on a list: a promise you made, a request you accepted, a
  note to yourself (`"owner": "me"`), or something someone else agreed to do for you (`"owner": "other"`,
  the "waiting on" list).
- **Not an item:** hypotheticals ("if we ever…"), vague intentions ("we should catch up sometime"),
  things already done, requests you turned down, advice from TV or podcasts, promises reported second-hand.
- **`quote`**: words copied exactly from the transcript. Scoring matches on these.
- **`media`**: true if the conversation is TV, a podcast, a video or a song rather than people talking with you.

## Baseline (25 December 2026)

Today's extractor (`NoteTaker` in `BeePipeline`, Apple's model with 4,096 tokens on macOS 26.6), synthetic set, two runs:

| | Run 1 | Run 2 |
|---|---|---|
| Precision | 40% | 39% |
| Recall | 75% | 88% |
| Owner right | 83% | 86% |
| TV/media flag right | 11/13 | 12/13 |

What goes wrong:
- It copies the example in its own instructions: "Send the slides" appears in conversations with no slides.
- It turns hypotheticals, tasks already done, vague intentions, second-hand reports and podcast advice into to-dos.
- Hinglish is refused outright: Apple's model reports the language as unsupported.
- Results vary between runs of the same input.

## The commitment extractor (December 2026)

`CommitmentExtractor` in `BeePipeline` replaced the to-dos the notes model wrote. Code picks candidate
turns (promises, reminders, requests the other side accepted) and decides whose they are from who
spoke; Apple's model judges one candidate at a time with three turns before and two after, reason
first; code resolves "by Friday" to a date. An item is **firm** only when the words and the model agree
and there is an action, an accepted request or a stated day; everything else is a *maybe* in the inbox,
never a notification.

| Set | | Precision | Recall | F1 | Firm precision | Owner right | To-dos from TV |
|---|---|---|---|---|---|---|---|
| Synthetic + holdout (38) | old notes model | 45% (with blind) | 75% | 56% | – | 71% | 14 (with blind) |
| | extractor | 82% | 98% | 89% | 97% | 98% | 0 |
| Blind (30), first and only untuned run | old notes model | 41% | 75% | 53% | – | 67% | 10 |
| | extractor | 87% | 59% | 70% | 100% | 96% | 0 |
| | extractor after fixing what that run showed* | 87% | 87% | 87% | 92% | 100% | 0 |

\* The blind set is no longer blind after this: the fixes were general (more ways to say "I'll do it",
a reply that is itself a promise, the model refusing medical talk), but treat 70% as the honest
out-of-sample number until real conversations are labelled. Synthetic sets are easier than life: the
research saw a model fall from 0.94 to under 0.1 on real meetings.

What still goes wrong: the model sometimes describes a nearby line instead of the marked one (code
catches it when they share no words); Hinglish the model refuses falls back to rules, so the task is
the line itself; trivial "I'll take one" can still be a *maybe*.

## Recall and "looks done?"

```bash
swift run openlisten-eval recall ../../tools/eval/recall-questions.json ../../tools/eval/synthetic ../../tools/eval/synthetic-holdout
swift run openlisten-eval completion ../../tools/eval/completion.json
```

| | Result (December 2026) |
|---|---|
| Recall search: right moment in the top 5 | 13 of 16 questions |
| Recall answers: right and citing that moment | 12 of 16; declined both unanswerable questions; 0 confidently wrong |
| Looks done: cases right | 8 of 8; none wrongly marked done (tuned on these 8: small and not independent) |

Recall prefers "I couldn't find that" to a guess: the answer has to cite lines that were shown, the
question's own words have to be in them, and the model checks the cited lines answer it.

## Trying it without a Bee

Debug builds read these when launched in the simulator:

```bash
xcrun simctl spawn booted defaults write <bundle id> demo -bool YES
SIMCTL_CHILD_OL_SAMPLES=$PWD/tools/eval/synthetic-holdout xcrun simctl launch booted <bundle id>   # load and process them
SIMCTL_CHILD_OL_TAB=todos SIMCTL_CHILD_OL_REVIEW=1 xcrun simctl launch booted <bundle id>         # open a tab, the review
SIMCTL_CHILD_OL_TAB=conversations SIMCTL_CHILD_OL_ASK="When is the plumber coming?" xcrun simctl launch booted <bundle id>
```
