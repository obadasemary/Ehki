#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$PWD/.work/lectures/out"
for name in "$@"; do
  [ -d ".work/lectures/$name" ] && ls "$PWD/.work/lectures/$name"/*.wav > "$OUT/$name.list" || echo "$PWD/.work/lectures/audio/$name.wav" > "$OUT/$name.list"
  EHKI_LISTEN_TO="$OUT/$name.list" EHKI_WRITE_TO="$OUT/$name.cohere.jsonl" \
  EHKI_COHERE="$HOME/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf" \
  python3 tools/lecture-test/watch.py "$OUT/$name.cohere.memory.jsonl" EhkiListener \
    swift test --skip-build --filter ListenToFiles > "$OUT/$name.cohere.log" 2>&1
  grep -E "passed|failed" "$OUT/$name.cohere.log" | tail -1
done
