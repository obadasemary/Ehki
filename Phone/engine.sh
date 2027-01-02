#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/Vendor/tinyasr-ios"
REV="$(sed -n 's/^ASR_REV=//p' scripts/engines.sh)"
[ -d Vendor/tinyasr/models ] || { echo "Run make engines first." >&2; exit 1; }
[ -f "$OUT/.done-$REV" ] && exit
command -v cargo >/dev/null || { echo "Install Rust first: https://rustup.rs" >&2; exit 1; }
for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  [ -d "$(rustc --print sysroot)/lib/rustlib/$target" ] || { echo "Run: rustup target add $target" >&2; exit 1; }
done
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
git init -q "$TMP"
git -C "$TMP" remote add origin https://github.com/dkaraush/tinyasr.git
git -C "$TMP" fetch -q --depth=1 --filter=blob:none --no-tags origin "$REV"
git -C "$TMP" checkout -q "$REV" -- Cargo.toml src include
rm -rf "$OUT"
for pair in aarch64-apple-ios:iphoneos aarch64-apple-ios-sim:iphonesimulator; do
  (cd "$TMP" && IPHONEOS_DEPLOYMENT_TARGET=26.0 cargo rustc --offline --release --features c-api --lib --crate-type staticlib --target "${pair%%:*}")
  mkdir -p "$OUT/${pair##*:}"
  cp "$TMP/target/${pair%%:*}/release/libtinyasr.a" "$OUT/${pair##*:}/"
done
touch "$OUT/.done-$REV"
echo "TinyASR for iPhone and iPad is ready in Vendor/"
