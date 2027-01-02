#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
OUT="$PWD/build/engine"
REV=82df8aaa266baacd80f54f80459028dd24e55b31
MODELS="ar.tzf:9d7104277ee5cb5e6e2b66ad135ea1eea841ea43b1eb4108227e1ad47bcfaf41
silero_vad.onnx:f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31
tinypar.tpar:0a1d94dd4580a67ba3a38946ff66681e2640bf02e411604410a12b6103896ac9"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-27.3.app/Contents/Developer}"

if [ ! -f "$OUT/.done-$REV" ]; then
  TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
  rm -rf "$OUT"; mkdir -p "$OUT/models"
  paths=()
  for entry in $MODELS; do paths+=("models/${entry%%:*}.gz"); done
  git init -q "$TMP/src"
  git -C "$TMP/src" remote add origin https://github.com/dkaraush/tinyasr.git
  git -C "$TMP/src" fetch -q --depth=1 --filter=blob:none --no-tags origin "$REV"
  git -C "$TMP/src" checkout -q "$REV" -- Cargo.toml LICENSE src include "${paths[@]}"
  for entry in $MODELS; do
    gunzip -c "$TMP/src/models/${entry%%:*}.gz" > "$OUT/models/${entry%%:*}"
    echo "${entry##*:}  $OUT/models/${entry%%:*}" | shasum -a 256 -c - >/dev/null
  done
  for target in aarch64-apple-ios aarch64-apple-ios-sim; do
    (cd "$TMP/src" && IPHONEOS_DEPLOYMENT_TARGET=26.0 cargo rustc --offline --release --features c-api --lib --crate-type staticlib --target "$target")
    mkdir -p "$OUT/$target"
    cp "$TMP/src/target/$target/release/libtinyasr.a" "$OUT/$target/"
  done
  cp "$TMP/src/LICENSE" "$OUT/"
  cp "$TMP/src/include/tinyasr.h" "$OUT/"
  touch "$OUT/.done-$REV"
fi

CLIPS="$PWD/build/clips"
mkdir -p "$CLIPS"
TEXT="النهارده عندنا meeting الساعة خمسة، وعايز أبعت ال report قبل ما نبدأ. ممكن تراجع ال email وتقولي لو فيه حاجة ناقصة؟ وبعد كده نتكلم عن ال project الجديد."
DENSE="${TEXT//[،.؟]/}"
voice() { say -v Majed -o "$CLIPS/$1.wav" --file-format=WAVE --data-format=LEI16@16000 "$2 $2 $2 $2 $2 $2 $2 $2"; }
voice long "$TEXT" & A=$!
voice dense "$DENSE" & B=$!
wait $A; wait $B
afinfo "$CLIPS/long.wav" "$CLIPS/dense.wav" | grep 'estimated duration'
