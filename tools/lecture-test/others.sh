#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
WORK="$PWD/.work/lectures"
python3 - <<'P'
import json, sys
sys.path.insert(0, "tools/lecture-test")
from common import WORK
paths = []
for row in json.load(open(WORK + "/out/minutes.json")):
    for index, (start, end) in enumerate(json.load(open(f"{WORK}/out/{row['name']}.pieces.json"))):
        if start < row["end"] and end > row["start"]:
            paths.append(f"{WORK}/pieces/{row['name']}/{index:04d}.wav")
open(WORK + "/out/minutes.list", "w").write("\n".join(dict.fromkeys(paths)) + "\n")
P
MODELS="$HOME/Library/Application Support/Ehki/Models/QwenCleo"
SERVER=Vendor/llama/llama-server MODEL="$MODELS/qwencleo-asr-q8_0.gguf" PROJECTOR="$MODELS/mmproj-qwencleo-asr-f16.gguf" \
  python3 tools/listener-check/listen.py qwencleo "$WORK/out/minutes.list" "$WORK/out/minutes.cleo.jsonl"
HF_HOME="$WORK/hf" HF_HUB_OFFLINE=1 uv run -q --with mlx-whisper python - <<'P'
import json, sys
sys.path.insert(0, "tools/lecture-test")
from common import WORK, clock
import mlx_whisper
with open(WORK + "/out/minutes.whisper.jsonl", "w") as file:
    for row in json.load(open(WORK + "/out/minutes.json")):
        answer = mlx_whisper.transcribe(row["path"], path_or_hf_repo="mlx-community/whisper-large-v3-turbo", language="ar", condition_on_previous_text=False)
        file.write(json.dumps({"path": row["path"], "text": answer["text"]}, ensure_ascii=False) + "\n")
        file.flush()
P
