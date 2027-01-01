#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${EHKI_TEAM:-KM569NM77P}"
APP=build/Ehki.app
C="$APP/Contents"
[ -d Vendor/llama ] && [ -d Vendor/tinyasr ] || { echo "Run make engines first." >&2; exit 1; }

identity() {
  security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application: .*('"$TEAM"')"$/\1/p' | head -1
}
ID="$(identity)"
if [ -z "$ID" ]; then
  echo "No Developer ID certificate for team $TEAM: signing for this Mac only. Permissions reset on every build." >&2
  ID=-
fi
OPTIONS=(--force)
[ "$ID" = - ] || OPTIONS+=(--options runtime)

swift build -c release --product Ehki
rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Helpers" "$C/Resources/TinyASR" "$C/Resources/Licenses"
cp "$(swift build -c release --show-bin-path)/Ehki" "$C/MacOS/"
cp Resources/Info.plist "$C/"
cp -R Resources/en.lproj Resources/ar.lproj "$C/Resources/"
cp Vendor/tinyasr/models/* "$C/Resources/TinyASR/"
cp Vendor/llama/llama-server Vendor/llama/*.dylib "$C/Helpers/"
cp Vendor/tinyasr/LICENSE "$C/Resources/Licenses/TinyASR.txt"
cp Vendor/llama/LICENSE "$C/Resources/Licenses/llama.cpp.txt"
[ -f build/Ehki.icns ] || { swift scripts/icon.swift build/Ehki.iconset && iconutil -c icns -o build/Ehki.icns build/Ehki.iconset; }
cp build/Ehki.icns "$C/Resources/"

sign() { codesign "${OPTIONS[@]}" --timestamp="${EHKI_TIMESTAMP:-none}" --sign "$ID" "$@"; }
sign "$C"/Helpers/*.dylib
sign "$C/Helpers/llama-server"
sign --entitlements Resources/Ehki.entitlements "$APP"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier"
