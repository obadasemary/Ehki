#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${TEAM:-}" PROFILE="${PROFILE:-}" VERSION="${VERSION:-}" ICLOUD="${ICLOUD:-}" DRY_RUN="${DRY_RUN:-}" TIMESTAMP="${TIMESTAMP:-}"
REPO=https://github.com/obadasemary/Ehki
APP=build/Ehki.app
TOOLS=.build/artifacts/sparkle/Sparkle/bin
OUT=build/release; [ -z "$DRY_RUN" ] || OUT=build/release-dry-run
ZIP="$OUT/Ehki-$VERSION.zip"
DMG="$OUT/Ehki-$VERSION.dmg"

stop() { echo "$1" >&2; exit 1; }
step() { printf '\n== %s\n' "$1"; }
limited() { perl -e 'alarm 60; exec @ARGV or die' "$@"; }

notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait --output-format json > "$OUT/notary.json" || { cat "$OUT/notary.json" >&2; stop "Notarizing failed."; }
  [ "$(plutil -extract status raw "$OUT/notary.json")" != Accepted ] || return 0
  xcrun notarytool log "$(plutil -extract id raw "$OUT/notary.json")" --keychain-profile "$PROFILE" >&2
  stop "Apple did not accept it."
}

step "Checking"
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || stop "Give the signing team: TEAM=<team ID>"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "Give the version: VERSION=1.2.3"
[ -n "$DRY_RUN" ] || [ -n "$PROFILE" ] || stop "Give the notary profile: PROFILE=<keychain profile>, or try DRY_RUN=1"
[ -n "$ICLOUD" ] || stop "Give the iCloud profile: ICLOUD=<file>.provisionprofile, or ICLOUD=none for a release without iCloud"
[ "$ICLOUD" = none ] || [ -f "$ICLOUD" ] || stop "No iCloud profile at $ICLOUD"
NOTES="docs/releases/$VERSION"
[ -s "$NOTES.md" ] && [ -s "$NOTES.ar.md" ] || stop "Write what is new in $NOTES.md and $NOTES.ar.md"
[ -z "$(git status --porcelain)" ] || stop "There are uncommitted changes. Commit them or set them aside first."
[ "$(git rev-parse --is-shallow-repository)" = false ] || stop "This is a shallow copy, so the build number would be wrong. Run git fetch --unshallow."
[ -n "$DRY_RUN" ] || [ "$(git branch --show-current)" = main ] || stop "Release from main."
[ -z "$(git tag -l "v$VERSION")" ] || stop "v$VERSION already exists."
BUILD="$(git rev-list --count HEAD)"
/usr/bin/python3 - "$VERSION" "$BUILD" <<'PY'
import sys
import xml.etree.ElementTree as tree
space = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
number = lambda text: tuple(int(part) for part in text.split("."))
for item in tree.parse("appcast.xml").iter("item"):
    version, build = item.findtext(space + "shortVersionString"), item.findtext(space + "version")
    if number(sys.argv[1]) <= number(version) or int(sys.argv[2]) <= int(build):
        sys.exit(f"{sys.argv[1]} ({sys.argv[2]}) is not newer than {version} ({build}), which is already out.")
PY
IDS="$(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application: .*('"$TEAM"')"$/\1/p' | sort -u)"
[ "$(grep -c . <<< "$IDS")" = 1 ] || stop "Expected one Developer ID Application certificate for team $TEAM."
[ -n "$DRY_RUN" ] || xcrun notarytool history --keychain-profile "$PROFILE" > /dev/null || stop "The notary profile $PROFILE does not work."
command -v uv > /dev/null || stop "Making the disk image needs uv: https://docs.astral.sh/uv"
[ -x "$TOOLS/generate_keys" ] || swift package resolve
ACCOUNT="$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)"
KEY="$(limited "$TOOLS/generate_keys" --account "$ACCOUNT" -p)" || stop "The update key could not be read from the Keychain."
[ "$KEY" = "$(plutil -extract SUPublicEDKey raw Resources/Info.plist)" ] || stop "The update key in the Keychain is not the one Ehki trusts."
echo "Ehki $VERSION ($BUILD), from $(git rev-parse --short HEAD)"

step "Building"
STAMP=none
[ -n "$DRY_RUN" ] && [ -z "$TIMESTAMP" ] || STAMP=http://timestamp.apple.com/ts01
CLOUD="$ICLOUD"; [ "$CLOUD" != none ] || CLOUD=
EHKI_ICLOUD_PROFILE="$CLOUD" EHKI_TEAM="$TEAM" EHKI_IDENTITY="$IDS" EHKI_VERSION="$VERSION" EHKI_BUILD="$BUILD" EHKI_TIMESTAMP="$STAMP" ./scripts/app.sh
[ -z "$(git status --porcelain)" ] || stop "The build changed files in the repository."

step "Checking every program inside"
if [ "$STAMP" = none ]; then ./scripts/check-signing.sh "$APP" "$TEAM"; else ./scripts/check-signing.sh "$APP" "$TEAM" timestamp; fi
/usr/bin/python3 -B scripts/check_icloud.py "$APP" "$TEAM"

rm -rf "$OUT"; mkdir -p "$OUT"
if [ -n "$DRY_RUN" ]; then
  step "Skipped: notarizing and stapling, because this is a dry run"
else
  step "Notarizing"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/to-notarize.zip"
  notarize "$OUT/to-notarize.zip"
  rm "$OUT/to-notarize.zip"
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  spctl --assess --type execute --verbose "$APP"
fi

step "Making the download"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
if [ -n "$DRY_RUN" ]; then ./scripts/check-download.sh "$ZIP" "$TEAM"; else ./scripts/check-download.sh "$ZIP" "$TEAM" stapled; fi
ls -lh "$ZIP" | awk '{ print $9, $5 }'

step "Making the disk image"
./scripts/dmg.sh "$APP" "$DMG"
if [ "$STAMP" = none ]; then codesign --force --sign "$IDS" --timestamp=none "$DMG"; else codesign --force --sign "$IDS" --timestamp="$STAMP" "$DMG"; fi
if [ -z "$DRY_RUN" ]; then
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi
hdiutil verify -quiet "$DMG"
if [ -n "$DRY_RUN" ]; then ./scripts/check-download.sh "$DMG" "$TEAM"; else ./scripts/check-download.sh "$DMG" "$TEAM" stapled; fi
ls -lh "$DMG" | awk '{ print $9, $5 }'

step "Signing the update"
SIGNATURE="$(limited "$TOOLS/sign_update" --account "$ACCOUNT" -p "$ZIP")" || stop "The update could not be signed."
limited "$TOOLS/sign_update" --account "$ACCOUNT" --verify "$ZIP" "$SIGNATURE" || stop "The update signature does not hold."
echo "Signed, and the signature holds."

step "Writing the update entry"
/usr/bin/python3 - "$OUT/appcast.xml" "$VERSION" "$BUILD" "$REPO" "$ZIP" "$SIGNATURE" "$(plutil -extract LSMinimumSystemVersion raw "$APP/Contents/Info.plist")" "$NOTES" <<'PY'
import os
import sys
import xml.etree.ElementTree as tree
from email.utils import formatdate
from xml.sax.saxutils import escape
out, version, build, repo, archive, signature, system, notes = sys.argv[1:]
news = {language: escape(open(notes + end, encoding="utf-8").read().strip()) for language, end in (("en", ".md"), ("ar", ".ar.md"))}
item = f"""    <item>
      <title>Ehki {version}</title>
      <link>{repo}/releases/tag/v{version}</link>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{system}</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description xml:lang="en" sparkle:format="markdown">{news["en"]}</description>
      <description xml:lang="ar" sparkle:format="markdown">{news["ar"]}</description>
      <pubDate>{formatdate(localtime=False, usegmt=False)}</pubDate>
      <enclosure url="{repo}/releases/download/v{version}/{os.path.basename(archive)}" sparkle:edSignature="{signature}" length="{os.path.getsize(archive)}" type="application/octet-stream" />
    </item>
"""
text = open("appcast.xml", encoding="utf-8").read()
at = text.find("    <item>")
if at < 0:
    at = text.index("  </channel>")
text = text[:at] + item + text[at:]
tree.fromstring(text.encode())
open(out, "w", encoding="utf-8").write(text)
print(item, end="")
PY

step "Done"
if [ -n "$DRY_RUN" ]; then
  [ -n "$TIMESTAMP" ] && echo "Apple's clock was asked to date each signature. Nothing else left this Mac." || echo "Nothing left this Mac. The signatures have no Apple date, which a real release needs and checks."
  echo "Look in $OUT. Do not hand out this copy: Apple has not checked it."
else
  echo "Nothing is published yet. Next steps: docs/releasing.md, from \"Publish\"."
fi
