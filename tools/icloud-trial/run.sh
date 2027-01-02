#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
PROFILE="${1:?Give the iCloud profile: run.sh <file>.provisionprofile}"
TEAM="${EHKI_TEAM:-KM569NM77P}"
BUNDLE="$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)"
W=build/icloud-trial
IDS="$(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application: .*('"$TEAM"')"$/\1/p')"
[ "$(grep -c . <<< "$IDS")" = 1 ] || { echo "Need exactly one Developer ID certificate for team $TEAM." >&2; exit 1; }

rm -rf "$W/Sources" "$W/Trial.app"
mkdir -p "$W/Sources/Trial" "$W/Trial.app/Contents/MacOS"
cp -R Sources/EhkiCore Sources/EhkiLibrary Sources/EhkiSync "$W/Sources/"
sed -i '' -E 's/(case (shared|history|meetings) = ")/\1Trial/' "$W/Sources/EhkiSync/Cloud.swift"
[ "$(grep -c '= "Trial' "$W/Sources/EhkiSync/Cloud.swift")" = 3 ] || { echo "The trial must never use Ehki's own zones." >&2; exit 1; }
sed '/^import Testing$/d' Tests/EhkiSyncTests/Device.swift > "$W/Sources/Trial/Device.swift"
cp tools/icloud-trial/Trial.swift "$W/Sources/Trial/"
cat > "$W/Package.swift" <<'P'
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Trial", platforms: [.macOS(.v15)],
    targets: [
        .target(name: "EhkiCore"),
        .target(name: "EhkiLibrary", dependencies: ["EhkiCore"]),
        .target(name: "EhkiSync", dependencies: ["EhkiCore", "EhkiLibrary"]),
        .executableTarget(name: "Trial", dependencies: ["EhkiCore", "EhkiLibrary", "EhkiSync"]),
    ]
)
P
swift build --package-path "$W"
C="$W/Trial.app/Contents"
cp "$(swift build --package-path "$W" --show-bin-path)/Trial" "$C/MacOS/"
plutil -create xml1 "$C/Info.plist"
plutil -insert CFBundleIdentifier -string "$BUNDLE" "$C/Info.plist"
plutil -insert CFBundleExecutable -string Trial "$C/Info.plist"
plutil -insert CFBundlePackageType -string APPL "$C/Info.plist"
plutil -insert LSUIElement -bool true "$C/Info.plist"
cp "$PROFILE" "$C/embedded.provisionprofile"
xattr -c "$C/embedded.provisionprofile"
sed -e "s/\$(TEAM)/$TEAM/g" -e "s/\$(BUNDLE)/$BUNDLE/g" Resources/Ehki.iCloud.entitlements > "$W/Trial.entitlements"
codesign --force --options runtime --timestamp=none --sign "$IDS" --entitlements "$W/Trial.entitlements" "$W/Trial.app"
"$C/MacOS/Trial"
