#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
TEAM="${CAPTURE_CHECK_TEAM:-KM569NM77P}"
ROOT=../..
APP="build/Capture Check.app"
C="$APP/Contents"

ID="$(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application: .*('"$TEAM"')"$/\1/p' | head -1)"
[ -n "$ID" ] || { echo "No Developer ID certificate for team $TEAM." >&2; exit 1; }

export CAPTURE_CHECK_LISTENER=0
if [ -f "$ROOT/Vendor/tinyasr/libtinyasr.a" ]; then
  rm -rf Vendor
  mkdir -p Vendor/include
  cp "$ROOT"/Vendor/tinyasr/{libtinyasr.a,LICENSE,models/ar.tzf,models/silero_vad.onnx} Vendor/
  cp "$ROOT"/Sources/CTinyASR/include/tinyasr.h Vendor/include/
  export CAPTURE_CHECK_LISTENER=1
fi
if ! swift build -c release --product CaptureCheck; then
  [ "$CAPTURE_CHECK_LISTENER" = 1 ] || exit 1
  echo "Building without TinyASR: the words will not be judged." >&2
  export CAPTURE_CHECK_LISTENER=0
  swift build -c release --product CaptureCheck
fi

rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Resources/Licenses"
cp "$(swift build -c release --show-bin-path)/CaptureCheck" "$C/MacOS/"
cp Resources/Info.plist "$C/"
cp Resources/THIRD-PARTY.txt "$C/Resources/Licenses/"
if [ "$CAPTURE_CHECK_LISTENER" = 1 ]; then
  mkdir -p "$C/Resources/Listener"
  cp Vendor/ar.tzf Vendor/silero_vad.onnx "$C/Resources/Listener/"
  cp Vendor/LICENSE "$C/Resources/Licenses/TinyASR.txt"
fi
codesign --force --options runtime --timestamp=none --sign "$ID" --entitlements Resources/CaptureCheck.entitlements "$APP"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E "^(Identifier|TeamIdentifier)"
echo "$PWD/$APP"
