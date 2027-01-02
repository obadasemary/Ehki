#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
WHERE="${1:-simulator}"
case "$WHERE" in
  simulator) PLACE="generic/platform=iOS Simulator"; FOLDER=iphonesimulator CONFIG="${CONFIG:-Debug}" ;;
  device) PLACE="generic/platform=iOS"; FOLDER=iphoneos CONFIG="${CONFIG:-Release}" ;;
  *) echo "Use simulator or device." >&2; exit 1 ;;
esac
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode-27.3.app ]; then export DEVELOPER_DIR=/Applications/Xcode-27.3.app/Contents/Developer; fi
OUT="$PWD/../build/phone"
mkdir -p "$OUT"
./engine.sh
if [ "$WHERE" = simulator ] && [ ! -f "$OUT/clip.wav" ]; then
  say -v Majed -o "$OUT/clip.wav" --file-format=WAVE --data-format=LEI16@16000 "صباح الخير، عايز أبعت الريبورت قبل الميتينج، وبعد كده نعمل ميرج للبرانش."
fi
if [ ! -f App/Assets.xcassets/AppIcon.appiconset/icon.png ]; then
  swiftc -parse-as-library -o "$OUT/icon" icon.swift ../Sources/Ehki/{MarkShape,ThemeIcon,ThemeName}.swift
  "$OUT/icon" App/Assets.xcassets/AppIcon.appiconset/icon.png
fi
/usr/bin/python3 -B project.py
xcodebuild -project Ehki.xcodeproj -scheme Ehki -configuration "$CONFIG" -destination "$PLACE" -derivedDataPath "$OUT/derived" -quiet build
echo "Built build/phone/derived/Build/Products/$CONFIG-$FOLDER/Ehki.app"
