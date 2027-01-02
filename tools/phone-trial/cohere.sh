#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
TEAM="${EHKI_TEAM:-KM569NM77P}"
ID=io.github.obadasemary.ehki.trial
ENGINE="${EHKI_ENGINE:?Set the folder that holds TranscribeCpp.xcframework.}/TranscribeCpp.xcframework"
OUT="build/cohere-${1:-device}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-27.3.app/Contents/Developer}"
[ -f build/clips/s60.wav ] || ./clips.sh
rm -rf "$OUT"; mkdir -p "$OUT"

if [ "${1:-device}" = mac ]; then
  F="$ENGINE/macos-arm64_x86_64"
  xcrun -sdk macosx swiftc -O -swift-version 5 -parse-as-library -suppress-warnings -target arm64-apple-macos26.0 -F "$F" -framework CTranscribe \
    -Xlinker -rpath -Xlinker "$F" Cohere/Runner.swift Cohere/Mac.swift Shared/Memory.swift Shared/Store.swift -o "$OUT/listen"
  echo "Built $OUT/listen"
  exit
fi

: "${TRIAL_IDENTITY:?Set the SHA-1 of the Apple Development certificate to sign with.}"
: "${TRIAL_PROFILE:?Set the path of the development profile to embed.}"
subject="$(security find-certificate -a -Z -p | awk -v want="$TRIAL_IDENTITY" '/^SHA-1/{on=($3==want)} on&&/BEGIN/{p=1} p{print} /END/{p=0}' | openssl x509 -noout -subject)"
grep -q "OU *= *$TEAM" <<<"$subject" || { echo "That certificate does not belong to team $TEAM." >&2; exit 1; }

F="$ENGINE/ios-arm64"
xcrun -sdk iphoneos swiftc -O -swift-version 5 -parse-as-library -suppress-warnings -target arm64-apple-ios27.0 -module-name EhkiCohereTrial -F "$F" -framework CTranscribe \
  -Xlinker -rpath -Xlinker @executable_path/Frameworks Cohere/Runner.swift Cohere/App.swift Shared/Memory.swift Shared/Store.swift -o "$OUT/EhkiCohereTrial"

for entry in "cohere:$ID.cohere:Ehki Cohere Trial" "cover:$ID:Ehki Trial"; do
  IFS=: read -r name bundle title <<<"$entry"
  APP="$OUT/$name.app"
  mkdir -p "$APP/Frameworks"
  cp "$OUT/EhkiCohereTrial" "$APP/"
  cp -R "$F/CTranscribe.framework" "$APP/Frameworks/"
  cp build/clips/s5.wav build/clips/s10.wav build/clips/s30.wav build/clips/s60.wav "$APP/"
  cp Cohere/Info.plist "$APP/Info.plist"
  plutil -insert CFBundleIdentifier -string "$bundle" "$APP/Info.plist"
  plutil -insert CFBundleDisplayName -string "$title" "$APP/Info.plist"
  plutil -insert TrialGroup -string "$TEAM.$ID" "$APP/Info.plist"
  plutil -insert MinimumOSVersion -string 27.0 "$APP/Info.plist"
  plutil -insert UIDeviceFamily -json '[1,2]' "$APP/Info.plist"
  plutil -insert CFBundleSupportedPlatforms -json '["iPhoneOS"]' "$APP/Info.plist"
  cp "$TRIAL_PROFILE" "$APP/embedded.mobileprovision"
  cat > "$OUT/$name.entitlements" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>$TEAM.$bundle</string>
<key>com.apple.developer.team-identifier</key><string>$TEAM</string>
<key>get-task-allow</key><true/>
<key>keychain-access-groups</key><array><string>$TEAM.$ID</string></array>
</dict></plist>
P
  codesign --force -s "$TRIAL_IDENTITY" --timestamp=none "$APP/Frameworks/CTranscribe.framework"
  codesign --force -s "$TRIAL_IDENTITY" --entitlements "$OUT/$name.entitlements" --generate-entitlement-der --timestamp=none "$APP"
  for signed in "$APP/Frameworks/CTranscribe.framework" "$APP"; do
    codesign --verify --strict "$signed"
    details="$(codesign -dvv "$signed" 2>&1)"
    grep -qx "TeamIdentifier=$TEAM" <<<"$details" || { echo "Wrong team on $signed" >&2; exit 1; }
  done
  echo "Built $APP for team $TEAM"
done
