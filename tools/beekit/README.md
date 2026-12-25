# beekit (Mac CLI)

A Python client for the Bee, for debugging the protocol from a Mac and for the one-time job of
extracting the Bee's audio key. From FreeBee (MIT), see `NOTICE.md`.

```bash
cd tools/beekit
uv sync
uv run pytest
uv run beekit scan
```

Outside pairing mode the Bee only accepts the last device it paired with. To pair the Mac: forget "Bee"
in System Settings → Bluetooth, run `uv run beekit --wait 300 info`, then press the Bee 5 times (LED
flashes blue-green). Pairing another device later (your iPhone) bumps the Mac.

| | |
|---|---|
| `beekit scan` | Bees advertising nearby, with device id |
| `beekit info` | firmware, battery, state, codec, brightness, bitrate, sealed flag |
| `beekit fw` | firmware image slots and bootloader (read-only SMP) |
| `beekit watch` | live button, battery, charging and state events |
| `beekit set brightness 60` / `set state sleep-hw` | change settings (`state`: mute, recording, sleep-hw, sleep-sw, off) |
| `beekit import-key capture.pklg` | extract the pairing token from an iPhone/Android Bluetooth capture |
| `beekit audio --seconds 60` | stream audio; writes `captures/*.aac` when a key is on file |
| `beekit decrypt captures/X-raw.jsonl` | decrypt a raw capture after the fact |

Keys go to `~/.config/beekit/secrets.json` (mode 0600) and captures to `captures/`. Both are git-ignored.
The key-capture walkthrough is in [`docs/BEE_SETUP.md`](../../docs/BEE_SETUP.md).
