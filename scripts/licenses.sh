#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?Usage: scripts/licenses.sh <folder>}"
TAG="$(sed -n 's|^LLAMA_URL=.*/download/\([^/]*\)/.*|\1|p' scripts/engines.sh)"
TRANSCRIBE=Vendor/transcribe/TranscribeCpp.xcframework

LIST="Ehki.txt|LICENSE|MIT License
TinyASR.txt|Vendor/tinyasr/LICENSE|Apache License
Rust.html|Vendor/tinyasr/Rust.html|Apache License
Whisper.txt|Licenses/Whisper.txt|OpenAI
Silero VAD.txt|Licenses/Silero VAD.txt|Silero Team
llama.cpp.txt|Vendor/llama/LICENSE|The ggml authors
llama.cpp parts.txt|Licenses/llama.cpp parts.txt|$TAG
llama.cpp web page.txt|Licenses/llama.cpp web page.txt|$TAG
ggml parts.txt|Licenses/ggml parts.txt|$TAG
transcribe.cpp.txt|$TRANSCRIBE/LICENSE|The transcribe.cpp authors
ggml.txt|$TRANSCRIBE/LICENSE.ggml|The ggml authors
miniz.txt|$TRANSCRIBE/LICENSE.miniz|RAD Game Tools
Sparkle.txt|.build/artifacts/sparkle/Sparkle/LICENSE|EXTERNAL LICENSES
QwenCleo-ASR.txt|Licenses/QwenCleo-ASR.txt|Apache License
Cohere Transcribe 2.txt|Licenses/Cohere Transcribe 2.txt|Apache License
Gemma 4.txt|Licenses/Gemma 4.txt|Apache License
Anarlog.txt|Licenses/Anarlog.txt|Fastrepl"

rm -rf "$OUT"
mkdir -p "$OUT"
while IFS='|' read -r name source words; do
  [ -s "$source" ] || { echo "Licence missing: $source, for $name. Run make engines, or see THIRD-PARTY.md." >&2; exit 1; }
  grep -qiF "$words" "$source" || { echo "Licence out of date: $source does not say \"$words\". See THIRD-PARTY.md." >&2; exit 1; }
  cp "$source" "$OUT/$name"
done <<< "$LIST"
