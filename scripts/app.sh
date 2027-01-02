#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${EHKI_TEAM:-KM569NM77P}"
APP=build/Ehki.app
C="$APP/Contents"
[ -d Vendor/llama ] && [ -d Vendor/tinyasr ] && [ -d Vendor/transcribe ] || { echo "Run make engines first." >&2; exit 1; }

identity() {
  security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application: .*('"$TEAM"')"$/\1/p' | head -1
}
ID="${EHKI_IDENTITY:-$(identity)}"
if [ -z "$ID" ]; then
  echo "No Developer ID certificate for team $TEAM: signing for this Mac only. Permissions reset on every build." >&2
  ID=-
fi
OPTIONS=(--force)
[ "$ID" = - ] || OPTIONS+=(--options runtime)

swift build -c release --product Ehki
swift build -c release --product EhkiListener
rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Helpers" "$C/Frameworks" "$C/Resources/TinyASR"
cp "$(swift build -c release --show-bin-path)/Ehki" "$C/MacOS/"
cp Resources/Info.plist "$C/"
[ -z "${EHKI_VERSION:-}" ] || plutil -replace CFBundleShortVersionString -string "$EHKI_VERSION" "$C/Info.plist"
[ -z "${EHKI_BUILD:-}" ] || plutil -replace CFBundleVersion -string "$EHKI_BUILD" "$C/Info.plist"
cp -R Resources/*.lproj "$C/Resources/"
SPARKLE=.build/artifacts/sparkle/Sparkle
ditto "$SPARKLE/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$C/Frameworks/Sparkle.framework"
rm -rf "$C/Frameworks/Sparkle.framework"/{Headers,PrivateHeaders,Modules,XPCServices} "$C"/Frameworks/Sparkle.framework/Versions/B/{Headers,PrivateHeaders,Modules,XPCServices}
cp Vendor/tinyasr/models/* "$C/Resources/TinyASR/"
cp Vendor/llama/llama-server Vendor/llama/*.dylib "$C/Helpers/"
cp "$(swift build -c release --show-bin-path)/EhkiListener" "$C/Helpers/"
ditto --arch arm64 Vendor/transcribe/TranscribeCpp.xcframework/macos-arm64_x86_64/CTranscribe.framework "$C/Frameworks/CTranscribe.framework"
rm -rf "$C/Frameworks/CTranscribe.framework/Headers" "$C/Frameworks/CTranscribe.framework/Modules" "$C"/Frameworks/CTranscribe.framework/Versions/A/{Headers,Modules}
cp Vendor/transcribe/silero-vad-v6.2-F32.gguf "$C/Resources/"
./scripts/licenses.sh "$C/Resources/Licenses"
if [ ! build/Ehki.icns -nt scripts/icon.swift ] || [ ! build/Ehki.icns -nt Sources/Ehki/MarkShape.swift ]; then
    swiftc -parse-as-library -o build/icon scripts/icon.swift Sources/Ehki/MarkShape.swift
    build/icon build/Ehki.iconset
    iconutil -c icns -o build/Ehki.icns build/Ehki.iconset
fi
cp build/Ehki.icns "$C/Resources/"

sign() { codesign "${OPTIONS[@]}" --timestamp="${EHKI_TIMESTAMP:-none}" --sign "$ID" "$@"; }
sign "$C"/Helpers/*.dylib
sign "$C/Helpers/llama-server"
sign "$C/Frameworks/CTranscribe.framework"
sign "$C/Helpers/EhkiListener"
sign "$C/Frameworks/Sparkle.framework/Versions/B/Autoupdate"
sign "$C/Frameworks/Sparkle.framework/Versions/B/Updater.app"
sign "$C/Frameworks/Sparkle.framework"
sign --entitlements Resources/Ehki.entitlements "$APP"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier"
