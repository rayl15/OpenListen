# Setting up your Bee with OpenListen

The Bee only speaks Bluetooth to a phone. Replacing the official app with OpenListen cuts out Bee's
and Amazon's servers completely. There's one catch, and it takes about 15 minutes, once.

## Why there's a one-time step

Since firmware 0.6.1 the Bee encrypts its audio (AES-128-CTR) with a **per-device key that Bee's
backend sends to the band during pairing**, inside the `SetEncryptionKey` write. Nobody can make that
key up: a self-generated key unlocks the control commands, but the audio stays encrypted with the
real one (see [`PROTOCOL.md`](PROTOCOL.md#session-and-audio)). So you pair once with the official app
while recording the Bluetooth traffic, pull the key out of the recording, and never need the official
app again.

Without the key, OpenListen still shows battery, state, button presses and firmware, but it can't hear
anything.

## What you need

- Apple's **Bluetooth logging profile** on the iPhone (developer.apple.com/bug-reporting/profiles-and-logs).
- The official Bee app, installed for this one pairing.
- A Mac or a Windows PC with `uv` for the CLI (`brew install uv` on a Mac; on Windows see
  docs.astral.sh/uv). Only the sysdiagnose way works from Windows.
- For the cable method only: Xcode and **PacketLogger** from "Additional Tools for Xcode"
  (developer.apple.com/download/all).

There are two ways to record the pairing. The **sysdiagnose** way needs no cable or PacketLogger and is
how the key was captured on a Frontier; the **PacketLogger** way shows the trace live.

## Steps: sysdiagnose (no cable)

1. Install the Bluetooth logging profile on the iPhone and restart it.
2. On the iPhone, forget "Bee" in Settings → Bluetooth. Press the Bee **5 times** quickly (the light
   flashes blue-green: pairing mode).
3. In the Bee app, choose **Upgrade to a new Bee** (Pioneer or Frontier) and let it pair.
4. Right after, take a sysdiagnose: press and hold **both volume buttons and the side button** for about a
   second, until the phone vibrates. It takes about 10 minutes; then it's in Settings → Privacy &
   Security → Analytics & Improvements → Analytics Data, named `sysdiagnose_….tar.gz`.
5. AirDrop it to the Mac (from Windows: share it to iCloud Drive or OneDrive, or copy it over the cable),
   then, in a terminal:

   ```bash
   cd tools/beekit && uv sync
   uv run beekit import-key ~/Downloads/sysdiagnose_….tar.gz
   ```

   `beekit` reads the Bluetooth logs inside the archive in memory. **A sysdiagnose holds a lot of personal
   data:** keep it on your Mac, delete it (and the copy on the iPhone) once the key is imported, and never
   attach it to an issue.
6. Continue with step 6 below.

## Steps: PacketLogger (cable)

1. Install the Bluetooth logging profile on the iPhone and restart it.
2. Plug the iPhone into the Mac. In PacketLogger choose **File → New iOS Trace**.
3. On the iPhone, forget "Bee" in Settings → Bluetooth. Press the Bee **5 times** quickly (the light
   flashes blue-green: pairing mode).
4. In the Bee app, choose **Upgrade to a new Bee** (Pioneer or Frontier) and let it pair.
5. Stop and save the trace. Then:

   ```bash
   cd tools/beekit && uv sync
   uv run beekit import-key ~/path/to/trace.pklg
   ```

   The key lands in `~/.config/beekit/secrets.json` and `beekit` prints a `key#` fingerprint.
6. Delete the Bee app (or at least log out). **Decline any firmware update it offers**: an update could
   change the encryption and invalidate your key. If it forces one, keep PacketLogger running: the
   image travels over Bluetooth and ends up in the trace.
7. AirDrop `secrets.json` to the iPhone (from Windows: put it in iCloud Drive or OneDrive; on Windows it's in
   `C:\Users\<you>\.config\beekit\`) and open it with OpenListen (or import it from Files, or paste
   the `token_hex`). The key goes in the Keychain, this device only, and the AirDropped copy is deleted.
   The app shows the same `key#` fingerprint.
8. In OpenListen, set up the Bee: press it 5 times again and pick it in the pairing sheet.

## Things to know

- **One phone at a time.** Outside pairing mode the Bee only accepts the last device it paired with.
  Pairing the Mac afterwards means pairing the iPhone again.
- **The Bee keeps no audio.** It streams live; anything said while it's not connected to the phone is gone.
- **The button belongs to the Bee.** A single press toggles recording in firmware. OpenListen uses
  double press (bookmark) and hold (talk to the assistant).
- **Frontier vs Pioneer.** Both advertise service `0xD5C4`; Frontier uses company id `0xBEEF`, reports
  battery in millivolts, and numbers audio packets by AES block (see [`PROTOCOL.md`](PROTOCOL.md)).
  Confirmed on both: a Pioneer on 0.6.1 (FreeBee) and a Frontier (December 2026: pairing, key import,
  decryption, mute and unmute). Reports from other firmware versions are welcome: open an issue with
  your firmware version and `beekit info` output (it contains no key).
- **Keep the official app away.** It can hold the connection, and a firmware update from it could
  change the encryption. Pairing it again needs a new key.
- **Recording law.** Some places require everyone's consent to record a conversation. Mute is one
  press away; use it.
