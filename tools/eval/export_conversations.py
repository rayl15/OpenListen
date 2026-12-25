#!/usr/bin/env python3
"""Export conversations from a copy of the app's database into the evaluation format (docs/EVAL.md).

The output is personal: your conversations and other people's words. It goes to eval/ (git-ignored)
by default. Never commit it or attach it to an issue.

  xcrun devicectl device copy from --device <udid> --domain-type appDataContainer \
      --domain-identifier <bundle id> --source "Library/Application Support/default.store" --destination /tmp/db/default.store
  (also default.store-wal and default.store-shm)
  python3 tools/eval/export_conversations.py /tmp/db/default.store

Already-exported conversations keep their labels: only new ones are written.
"""
import argparse
import datetime
import json
import pathlib
import sqlite3
import uuid

APPLE_EPOCH = 978307200


def iso(seconds):
    return datetime.datetime.fromtimestamp(int(seconds + APPLE_EPOCH), datetime.timezone.utc).isoformat().replace("+00:00", "Z")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("store", help="path to a copy of default.store (with its -wal and -shm next to it)")
    parser.add_argument("--out", default="eval/device", help="folder to write to (default: eval/device)")
    parser.add_argument("--min-speech", type=float, default=10, help="skip conversations with less speech, in seconds")
    args = parser.parse_args()

    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(f"file:{args.store}?mode=ro", uri=True)
    written = kept = skipped = 0
    for pk, raw_id, start, speech, speakers_blob in db.execute(
        "select Z_PK, ZID, ZSTART, ZSPEECHSECONDS, ZSPEAKERSDATA from ZCONVERSATION "
        "where ZSTAGERAW = 'summarized' order by ZSTART"
    ):
        if (speech or 0) < args.min_speech:
            skipped += 1
            continue
        conversation_id = str(uuid.UUID(bytes=raw_id)) if isinstance(raw_id, bytes) and len(raw_id) == 16 else str(pk)
        stamp = datetime.datetime.fromtimestamp(start + APPLE_EPOCH).strftime("%Y%m%d-%H%M")
        path = out / f"{stamp}-{conversation_id[:8]}.json"
        if path.exists():
            kept += 1
            continue
        names = {}
        for speaker in json.loads(speakers_blob or "[]"):
            names[speaker["label"]] = "Me" if speaker.get("isMe") else speaker.get("name") or f"Speaker {speaker['number']}"
        lines = [
            {"speaker": names.get(label, label), "start": round(line_start - start, 1), "end": round(line_end - start, 1), "text": text}
            for label, line_start, line_end, text in db.execute(
                "select ZSPEAKER, ZSTART, ZEND, ZTEXT from ZTRANSCRIPTLINE where ZCONVERSATION = ? order by ZINDEX", (pk,)
            )
        ]
        owners = {"me": "me", "someoneElse": "other"}
        app_items = [
            {"task": task, "owner": owners.get(owner, "unclear"), "quote": quote or "", **({"due": due} if due else {})}
            for task, owner, quote, due in db.execute(
                "select ZTASK, ZOWNERRAW, ZQUOTE, ZDUE from ZTODOITEM where ZCONVERSATION = ?", (pk,)
            )
        ]
        record = {"id": f"{stamp}-{conversation_id[:8]}", "source": "device", "start": iso(start),
                  "utterances": lines, "labels": None, "appItems": app_items}
        path.write_text(json.dumps(record, indent=2, ensure_ascii=False))
        written += 1
    print(f"{written} new, {kept} already exported, {skipped} skipped (under {args.min_speech:g} s of speech) → {out}")


if __name__ == "__main__":
    main()
