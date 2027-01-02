#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
DEVICE="${1:?Give the device identifier.}"
KEEP="${2:-}"
ID=io.github.obadasemary.ehki.trial
APPS=build/cohere-device
MODEL="${EHKI_MODEL:-$HOME/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf}"
RUN="paced-$(date +%H%M%S)"
OUT="build/results"; mkdir -p "$OUT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode-27.3.app/Contents/Developer}"
[ -d "$APPS/cohere.app" ] && [ -d "$APPS/cover.app" ] || ./cohere.sh device

tell() { echo "$(date +%T) $*"; }
control() { xcrun devicectl -q -t "${LIMIT:-60}" "$@"; }
data() { control device "$@" --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$ID.cohere"; }
fetch() {
  rm -f "$OUT/$RUN.part"
  data copy from --source "Documents/$RUN.jsonl" --destination "$OUT/$RUN.part" >/dev/null 2>&1 && mv "$OUT/$RUN.part" "$OUT/$RUN.jsonl" || true
}
reports() { (xcrun devicectl -t 60 device info files --device "$DEVICE" --domain-type systemCrashLogs 2>/dev/null || true) | awk '/EhkiCohereTrial/{print $1}' | sort; }
happened() { [ -f "$OUT/$RUN.jsonl" ] && grep -q "\"event\":\"$1\"" "$OUT/$RUN.jsonl"; }
await() {
  local end=$((SECONDS + $2))
  while [ $SECONDS -lt $end ]; do
    fetch
    happened "$1" && return 0
    happened finished && return 1
    sleep 5
  done
  return 1
}

lock="$(xcrun devicectl -t 30 device info lockState --device "$DEVICE")"
grep -q "passcodeRequired: false" <<<"$lock" || { echo "Unlock the device first, then run this again. Nothing was started."; exit 1; }

control device install app --device "$DEVICE" "$APPS/cohere.app" >/dev/null
control device install app --device "$DEVICE" "$APPS/cover.app" >/dev/null
files="$(xcrun devicectl -t 60 device info files --device "$DEVICE" --domain-type appDataContainer --domain-identifier "$ID.cohere" --subdirectory Library/Caches 2>/dev/null || true)"
if ! grep -q "model.gguf" <<<"$files"; then
  tell "Copying the model"
  LIMIT=3000 data copy to --source "$MODEL" --destination Library/Caches/model.gguf >/dev/null
fi

before="$(reports)"
tell "Loading on the graphics chip"
control device process launch --device "$DEVICE" --terminate-existing "$ID.cohere" --name "$RUN" --run metal-pace >/dev/null
await "ready for background" 120 || { echo "It did not get ready. See $OUT/$RUN.jsonl"; exit 1; }
tell "Another app in front for about 8 minutes"
control device process launch --device "$DEVICE" --terminate-existing "$ID" --name cover --hold 720 --clear >/dev/null
if await "background done" 700; then
  happened "came front" || control device process launch --device "$DEVICE" "$ID.cohere" >/dev/null
  await finished 90 || true
  tell "Finished"
else
  tell "The app stopped in the background before the end"
fi
reports | comm -13 <(echo "$before") - > "$OUT/$RUN-reports.txt"
tell "New system reports about the trial: $(grep -c . "$OUT/$RUN-reports.txt" || true)"

python3 -I - "$OUT/$RUN.jsonl" <<'P'
import json, sys
for line in open(sys.argv[1], encoding="utf-8"):
    row = json.loads(line)
    if row["event"] in ("beat", "hearing", "engine"):
        continue
    keys = ("kind", "backend", "place", "clip", "turn", "first", "second", "seconds", "warm", "status", "statusArabic", "heat", "peak", "free", "limit", "battery")
    print(row["t"], row["event"], *(f"{key}={row[key]}" for key in keys if key in row))
P

if [ "$KEEP" = --keep ]; then exit; fi
control device uninstall app --device "$DEVICE" "$ID.cohere" >/dev/null
control device uninstall app --device "$DEVICE" "$ID" >/dev/null
left="$(xcrun devicectl -t 60 device info apps --device "$DEVICE" | grep -c "$ID" || true)"
tell "Removed from the device; $left trial apps left"
