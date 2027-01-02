#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
WHERE="${1:-simulator}"
TEAM="${EHKI_TEAM:-KM569NM77P}"
ID=io.github.obadasemary.ehki.trial
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-27.3.app/Contents/Developer}"
[ -d build/engine/models ] && [ -f build/clips/dense.wav ] || { echo "Run ./prepare.sh first." >&2; exit 1; }

case "$WHERE" in
  simulator) SDK=iphonesimulator; TARGET=arm64-apple-ios27.0-simulator; LIB=aarch64-apple-ios-sim; PLATFORM=iPhoneSimulator ;;
  device) SDK=iphoneos; TARGET=arm64-apple-ios27.0; LIB=aarch64-apple-ios; PLATFORM=iPhoneOS ;;
  *) echo "Use simulator or device." >&2; exit 1 ;;
esac

OUT="build/$WHERE"
APP="$OUT/EhkiTrial.app"
EXT="$APP/PlugIns/EhkiTrialKeyboard.appex"
GROUP="$TEAM.$ID"
rm -rf "$OUT"; mkdir -p "$EXT"

rights() {
  cat > "$2" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>$TEAM.$1</string>
<key>com.apple.developer.team-identifier</key><string>$TEAM</string>
<key>get-task-allow</key><true/>
<key>keychain-access-groups</key><array><string>$GROUP</string></array>
</dict></plist>
P
}
rights "$ID" "$OUT/app.entitlements"
rights "$ID.keyboard" "$OUT/keyboard.entitlements"

compile() {
  local name="$1" folder="$2" output="$3" rights="$4"; shift 4
  local extra=()
  [ "$WHERE" = device ] || extra=(-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$rights")
  xcrun -sdk "$SDK" swiftc -O -swift-version 5 -parse-as-library -target "$TARGET" -module-name "$name" \
    -I build/engine -import-objc-header Shared/Bridge.h -Xcc -Ibuild/engine \
    "$folder"/*.swift Shared/*.swift "build/engine/$LIB/libtinyasr.a" -Xlinker -dead_strip "${extra[@]+"${extra[@]}"}" "$@" -suppress-warnings -o "$output"
}
compile EhkiTrial App "$APP/EhkiTrial" "$OUT/app.entitlements" & A=$!
compile EhkiTrialKeyboard Keyboard "$EXT/EhkiTrialKeyboard" "$OUT/keyboard.entitlements" -application-extension -Xlinker -e -Xlinker _NSExtensionMain & B=$!
wait $A; wait $B

for bundle in "$APP:App" "$EXT:Keyboard"; do
  plist="${bundle%%:*}/Info.plist"
  cp "${bundle##*:}/Info.plist" "$plist"
  plutil -insert TrialGroup -string "$GROUP" "$plist"
  plutil -insert MinimumOSVersion -string 27.0 "$plist"
  plutil -insert UIDeviceFamily -json '[1,2]' "$plist"
  plutil -insert CFBundleSupportedPlatforms -json "[\"$PLATFORM\"]" "$plist"
  plutil -convert binary1 "$plist"
done
cp build/engine/models/* build/clips/long.wav build/clips/dense.wav "$EXT/"

if [ "$WHERE" = simulator ]; then
  codesign --force -s - "$EXT"
  codesign --force -s - "$APP"
  echo "Built $APP"
  exit
fi

: "${TRIAL_IDENTITY:?Set the SHA-1 of the Apple Development certificate to sign with.}"
: "${TRIAL_PROFILE:?Set the path of the development profile to embed.}"
security find-certificate -a -Z -p | awk -v want="$TRIAL_IDENTITY" '/^SHA-1/{on=($3==want)} on&&/BEGIN/{p=1} p{print} /END/{p=0}' | openssl x509 -noout -subject | grep -q "OU *= *$TEAM" \
  || { echo "That certificate does not belong to team $TEAM." >&2; exit 1; }
for entry in "$EXT:keyboard" "$APP:app"; do
  bundle="${entry%%:*}"
  cp "$TRIAL_PROFILE" "$bundle/embedded.mobileprovision"
  codesign --force -s "$TRIAL_IDENTITY" --entitlements "$OUT/${entry##*:}.entitlements" --generate-entitlement-der --timestamp=none "$bundle"
done
for bundle in "$EXT" "$APP"; do
  codesign --verify --strict "$bundle"
  details="$(codesign -dvv "$bundle" 2>&1)"
  grep -qx "TeamIdentifier=$TEAM" <<<"$details" || { echo "Wrong team on $bundle" >&2; exit 1; }
done
echo "Built $APP for team $TEAM"
