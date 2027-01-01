#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
WORK="$PWD/.work/lectures"
mode=$1; shift
for name in "$@"; do
  if [ "$mode" = clips ]; then ls "$WORK/$name"/*.wav > "$WORK/out/$name.tiny.list"; elif [ "$mode" = whole ]; then echo "$WORK/audio/$name.wav" > "$WORK/out/$name.tiny.list"; else cp "$WORK/out/$name.pieces.list" "$WORK/out/$name.tiny.list"; fi
  python3 tools/lecture-test/watch.py "$WORK/out/$name.tiny-$mode.memory.jsonl" tinyasr \
    "$WORK/bin/tinyasr" Vendor/tinyasr/models auto < "$WORK/out/$name.tiny.list" > "$WORK/out/$name.tiny-$mode.jsonl"
  tail -1 "$WORK/out/$name.tiny-$mode.memory.jsonl"
done
