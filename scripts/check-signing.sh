#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:?Usage: scripts/check-signing.sh <app> <team> [timestamp]}"
TEAM="${2:?Usage: scripts/check-signing.sh <app> <team> [timestamp]}"
TIME="${3:-}"
bad=0 count=0

fail() { echo "  $1: $2" >&2; bad=1; }

while IFS= read -r -d '' file; do
  file -b "$file" | grep -q '^Mach-O' || continue
  name="${file#"$APP"/Contents/}"
  count=$((count + 1))
  about="$(codesign -dvvv "$file" 2>&1)" || { fail "$name" "not signed"; continue; }
  codesign --verify --strict "$file" 2>/dev/null || fail "$name" "signature does not hold"
  grep -q "^TeamIdentifier=$TEAM\$" <<< "$about" || fail "$name" "not signed by team $TEAM"
  grep -q '^Authority=Developer ID Application: ' <<< "$about" || fail "$name" "not a Developer ID signature"
  grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' <<< "$about" || fail "$name" "no hardened runtime"
  [ "$TIME" != timestamp ] || grep -q '^Timestamp=' <<< "$about" || fail "$name" "no secure timestamp"
  rights="$(codesign -d --entitlements - --xml "$file" 2>/dev/null)"
  ! grep -q 'get-task-allow' <<< "$rights" || fail "$name" "has the debug entitlement"
  ! strings -a "$file" | grep -F -e "$HOME/" -e "$PWD/" > /dev/null || fail "$name" "holds a path from this Mac"
  echo "  ok  $name"
done < <(find "$APP" -type f -print0)

tile="$(plutil -extract NSDockTilePlugIn raw "$APP/Contents/Info.plist")" || { tile=missing; fail Info.plist "names no Dock tile plug-in"; }
[ -x "$APP/Contents/PlugIns/$tile/Contents/MacOS/${tile%.docktileplugin}" ] || fail "PlugIns/$tile" "the Dock tile plug-in is missing"

[ "$count" -gt 0 ] || { echo "No programs found in $APP" >&2; exit 1; }
codesign --verify --deep --strict "$APP" || bad=1
[ "$bad" = 0 ] || { echo "$APP would not pass." >&2; exit 1; }
echo "$count programs checked."
