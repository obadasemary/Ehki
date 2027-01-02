#!/bin/bash
set -euo pipefail
[ $# -ge 2 ] || { echo "Usage: scripts/check-download.sh <Ehki.zip or Ehki.dmg> <team> [stapled]" >&2; exit 1; }
FILE="$1" TEAM="$2" STAPLED="${3:-}"
PLACE="$(mktemp -d)"
leave() { [[ "$FILE" != *.dmg ]] || hdiutil detach -quiet "$PLACE" 2> /dev/null || hdiutil detach -quiet -force "$PLACE" 2> /dev/null || true; rm -rf "$PLACE"; }
trap leave EXIT
case "$FILE" in
  *.zip) ditto -x -k "$FILE" "$PLACE" ;;
  *.dmg) hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$PLACE" "$FILE" ;;
  *) echo "Not a zip or a disk image: $FILE" >&2; exit 1 ;;
esac
codesign --verify --deep --strict "$PLACE/Ehki.app"
[ -z "$STAPLED" ] || xcrun stapler validate "$PLACE/Ehki.app"
/usr/bin/python3 -B "$(dirname "$0")/check_icloud.py" "$PLACE/Ehki.app" "$TEAM"
echo "  ok  the app inside $(basename "$FILE")"
