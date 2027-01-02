#!/bin/bash
set -euo pipefail
OUT="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
ROOT="$SRCROOT/.."
mkdir -p "$OUT"
/usr/bin/python3 -B "$SRCROOT/strings.py" "$1" "$OUT"
if [ "$1" = keyboard ]; then
  mkdir -p "$OUT/TinyASR"
  rsync -a --delete "$ROOT/Vendor/tinyasr/models/" "$OUT/TinyASR/"
else
  mkdir -p "$OUT/Licenses"
  cp "$ROOT/LICENSE" "$OUT/Licenses/Ehki.txt"
  cp "$ROOT/Vendor/tinyasr/LICENSE" "$OUT/Licenses/TinyASR.txt"
  ENGINE="$ROOT/Vendor/transcribe/TranscribeCpp.xcframework"
  cp "$ENGINE/LICENSE" "$OUT/Licenses/transcribe.cpp.txt"
  cp "$ENGINE/LICENSE.ggml" "$OUT/Licenses/ggml.txt"
  cp "$ENGINE/LICENSE.miniz" "$OUT/Licenses/miniz.txt"
  cp "$ROOT/Licenses/ggml parts.txt" "$ROOT/Licenses/Cohere Transcribe 2.txt" "$OUT/Licenses/"
  cp "$ROOT/Vendor/tinyasr/Rust.html" "$ROOT/Licenses/Whisper.txt" "$ROOT/Licenses/Silero VAD.txt" "$SRCROOT"/Licenses/* "$OUT/Licenses/"
fi
CLIP="$ROOT/build/phone/clip.wav"
if [ "$PLATFORM_NAME" = iphonesimulator ] && [ -f "$CLIP" ]; then cp "$CLIP" "$OUT/"; fi
