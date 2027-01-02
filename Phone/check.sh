#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:?Give the device identifier.}"
MODEL="${EHKI_COHERE:?Set the path of the Cohere 2B file.}"
CLIPS="${EHKI_CLIPS:?Set the folder that holds s5.wav, s10.wav, s30.wav and s60.wav, from tools/phone-trial/clips.sh.}"
APP=build/phone/derived/Build/Products/Release-iphoneos/Ehki.app
ID=com.SamuraiStudios.Ehki
HOME_ON_DEVICE=Library/Caches/EhkiCheck
OUT=build/phone/check.jsonl
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-27.3.app/Contents/Developer}"

control() { xcrun devicectl -q -t "${LIMIT:-60}" "$@"; }
data() { control device "$@" --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$ID"; }
happened() {
  data copy from --source "$HOME_ON_DEVICE/check.jsonl" --destination "$OUT" >/dev/null 2>&1 || true
  [ -f "$OUT" ] && grep -q "\"event\":\"$1\"" "$OUT"
}
await() {
  local end=$((SECONDS + $2))
  while [ $SECONDS -lt $end ]; do
    happened "$1" && return 0
    sleep 2
  done
  echo "No \"$1\" after $2 seconds. See $OUT" >&2
  return 1
}

grep -aq "Cohere is not ready" "$APP/Ehki" || { echo "Build with EHKI_CHECK=1 first." >&2; exit 1; }
grep -q "passcodeRequired: false" <<<"$(xcrun devicectl -t 30 device info lockState --device "$DEVICE")" || { echo "Unlock the device first." >&2; exit 1; }
rm -f "$OUT"
control device install app --device "$DEVICE" "$APP" >/dev/null
NAME="$(basename "$(sed -n 's/^ *name: "\(cohere-[^"]*\)".*/\1/p' Sources/EhkiCore/ModelStore.swift)")"
files="$(xcrun devicectl -t 60 device info files --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$ID" --subdirectory "$HOME_ON_DEVICE" 2>/dev/null || true)"
grep -q "$NAME" <<<"$files" || LIMIT=1500 data copy to --source "$MODEL" --destination "$HOME_ON_DEVICE/Models/Cohere/$NAME" >/dev/null
for clip in s5 s10 s30 s60; do data copy to --source "$CLIPS/$clip.wav" --destination "$HOME_ON_DEVICE/$clip.wav" >/dev/null; done
control device process launch --device "$DEVICE" --terminate-existing "$ID" --check front >/dev/null
await "ready to leave" 120
sleep "${LEAVE_AFTER:-6}"
control device process launch --device "$DEVICE" com.apple.Preferences >/dev/null
sleep 12
control device process launch --device "$DEVICE" "$ID" >/dev/null
await finished 90
cat "$OUT"
