#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
VENDOR="$PWD/Vendor"
ASR_REV=82df8aaa266baacd80f54f80459028dd24e55b31
LLAMA_URL=https://github.com/ggml-org/llama.cpp/releases/download/b13808/llama-b13808-bin-macos-arm64.tar.gz
LLAMA_SHA=e2c3e96593d392cb60bea0dc953b2e5a6efe00d16dae13a80771da6aee1c81ae
TRANSCRIBE_URL=https://github.com/handy-computer/transcribe.cpp/releases/download/v0.6.0/TranscribeCpp.xcframework.zip
TRANSCRIBE_SHA=f28118bb9223a5165319fff039af5ba0c8d645b55840ea9644c7d9ca88363ccd
VOICE_URL=https://huggingface.co/handy-computer/silero-vad-v6.2-gguf/resolve/a9b2d61c20ae4ddf3644edb34969e8185a485448/silero-vad-v6.2-F32.gguf
VOICE_SHA=0d871a800c420fdd5d1b17a3aea4296d1c39608f0ff4a9295eb76457eb1c88e6
MODELS="ar.tzf:9d7104277ee5cb5e6e2b66ad135ea1eea841ea43b1eb4108227e1ad47bcfaf41
en-ru-uk.tzf:78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69
tinylid.bin:fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc
silero_vad.onnx:f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31
tinypar.tpar:0a1d94dd4580a67ba3a38946ff66681e2640bf02e411604410a12b6103896ac9"
LLAMA_FILES="llama-server libllama-server-impl.dylib libllama-common.1.dylib libmtmd.1.dylib libllama.1.dylib
libggml.1.dylib libggml-cpu.1.dylib libggml-blas.1.dylib libggml-metal.1.dylib libggml-rpc.1.dylib libggml-base.1.dylib LICENSE"

check() { echo "$2  $1" | shasum -a 256 -c - >/dev/null || { echo "Checksum failed: $1" >&2; exit 1; }; }

tinyasr() {
  [ -f "$VENDOR/tinyasr/.done-$ASR_REV" ] && [ -s "$VENDOR/tinyasr/Rust.html" ] && return
  command -v cargo >/dev/null || { echo "Install Rust first: https://rustup.rs" >&2; exit 1; }
  local notices; notices="$(rustc --print sysroot)/share/doc/rust/COPYRIGHT-library.html"
  [ -s "$notices" ] || { echo "This Rust has no licence page for its library. Install it from https://rustup.rs" >&2; exit 1; }
  local src="$TMP/tinyasr" out="$VENDOR/tinyasr" paths=()
  rm -rf "$out"; mkdir -p "$out/models"
  git init -q "$src"
  git -C "$src" remote add origin https://github.com/dkaraush/tinyasr.git
  git -C "$src" fetch -q --depth=1 --filter=blob:none --no-tags origin "$ASR_REV"
  for entry in $MODELS; do paths+=("models/${entry%%:*}.gz"); done
  git -C "$src" checkout -q "$ASR_REV" -- Cargo.toml LICENSE src include "${paths[@]}"
  for entry in $MODELS; do
    gunzip -c "$src/models/${entry%%:*}.gz" > "$out/models/${entry%%:*}"
    check "$out/models/${entry%%:*}" "${entry##*:}"
  done
  (cd "$src" && MACOSX_DEPLOYMENT_TARGET=15.0 cargo rustc --offline --release --features c-api --lib --crate-type staticlib)
  cp "$src/target/release/libtinyasr.a" "$src/LICENSE" "$out/"
  cp "$notices" "$out/Rust.html"
  cp "$src/LICENSE" Sources/CTinyASR/
  cp "$src/include/tinyasr.h" "$src/include/tinylid.h" Sources/CTinyASR/include/
  touch "$out/.done-$ASR_REV"
}

llama() {
  [ -f "$VENDOR/llama/.done-$LLAMA_SHA" ] && return
  local stage="$TMP/llama" out="$VENDOR/llama"
  curl -fL --proto =https --retry 4 -sS -o "$TMP/llama.tar.gz" "$LLAMA_URL"
  check "$TMP/llama.tar.gz" "$LLAMA_SHA"
  rm -rf "$out"; mkdir -p "$stage" "$out"
  tar -xzf "$TMP/llama.tar.gz" -C "$stage" --strip-components=1
  for f in $LLAMA_FILES; do cp -L "$stage/$f" "$out/$f"; done
  "$out/llama-server" --version
  touch "$out/.done-$LLAMA_SHA"
}

transcribe() {
  local out="$VENDOR/transcribe" stage="$TMP/transcribe"
  local done="$out/.done-${TRANSCRIBE_SHA:0:16}-${VOICE_SHA:0:16}"
  [ -f "$done" ] && return
  mkdir -p "$stage"
  curl -fL --proto =https --retry 4 -sS -o "$TMP/transcribe.zip" "$TRANSCRIBE_URL"
  check "$TMP/transcribe.zip" "$TRANSCRIBE_SHA"
  curl -fL --proto =https --retry 4 -sS -o "$stage/silero-vad-v6.2-F32.gguf" "$VOICE_URL"
  check "$stage/silero-vad-v6.2-F32.gguf" "$VOICE_SHA"
  ditto -xk "$TMP/transcribe.zip" "$stage"
  [ -d "$stage/TranscribeCpp.xcframework/macos-arm64_x86_64/CTranscribe.framework" ]
  rm -rf "$out"; mv "$stage" "$out"
  touch "$done"
}

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$VENDOR"
tinyasr & A=$!
llama & B=$!
transcribe & D=$!
wait $A; wait $B; wait $D
echo "Engines ready in Vendor/"
