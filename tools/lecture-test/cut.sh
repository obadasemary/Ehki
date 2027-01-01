#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$PWD/.work/lectures/out"
for name in "$@"; do echo "$PWD/.work/lectures/audio/$name.wav"; done > "$OUT/cut.list"
EHKI_LISTEN_TO="$OUT/cut.list" EHKI_WRITE_TO="$OUT/cut.$1.jsonl" EHKI_CUT_ONLY=1 \
EHKI_COHERE="$HOME/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf" \
  swift test --skip-build --filter ListenToFiles > "$OUT/cut.log" 2>&1
python3 - "$OUT/cut.$1.jsonl" <<'P'
import json, os, sys
sys.path.insert(0, "tools/lecture-test")
from common import WORK, lines, read, write
by = {}
for line in lines(sys.argv[1]):
    by.setdefault(os.path.basename(line["file"])[:-4], []).append((line["start"], line["end"]))
for name, pieces in by.items():
    folder = f"{WORK}/pieces/{name}"
    os.makedirs(folder, exist_ok=True)
    with open(f"{WORK}/out/{name}.pieces.list", "w") as listing:
        for index, (start, end) in enumerate(pieces):
            path = f"{folder}/{index:04d}.wav"
            write(path, read(f"{WORK}/audio/{name}.wav", start, end))
            listing.write(path + "\n")
    json.dump(pieces, open(f"{WORK}/out/{name}.pieces.json", "w"))
    print(name, len(pieces), "pieces", round(sum(end - start for start, end in pieces)), "s of speech")
P
