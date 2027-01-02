#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:?Usage: scripts/dmg.sh <app> <dmg>}"
DMG="${2:?Usage: scripts/dmg.sh <app> <dmg>}"
command -v uv > /dev/null || { echo "Making the disk image needs uv: https://docs.astral.sh/uv" >&2; exit 1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
swift scripts/dmg-background.swift "$WORK"
rm -f "$DMG"
uv run --quiet --no-project --python 3.13 --exclude-newer 2026-12-01 --with dmgbuild==1.6.7 dmgbuild -s scripts/dmg-settings.py \
  -D app="$APP" -D icon=build/Ehki.icns -D background="$WORK/background.png" "Ehki" "$DMG"
