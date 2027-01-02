#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
FILM=$1; SHAPE=$2; shift 2
OUT=.work/promo/stills/$FILM-$SHAPE
rm -rf "$OUT"; mkdir -p "$OUT"
.work/promo/render tools/promo/fonts "$FILM" "$SHAPE" still "$OUT" "$@"
INPUTS=(); for t in "$@"; do INPUTS+=(-i "$OUT/$t.png"); done
WIDTH=$([ "$SHAPE" = wide ] && echo 800 || echo 330)
ffmpeg -y -v error "${INPUTS[@]}" -filter_complex "$(for i in $(seq 0 $(($#-1))); do printf '[%d]scale=%d:-2:flags=lanczos[v%d];' "$i" "$WIDTH" "$i"; done)$(for i in $(seq 0 $(($#-1))); do printf '[v%d]' "$i"; done)concat=n=$#:v=1:a=0,tile=${COLUMNS_WANTED:-6}x$(( ($# + ${COLUMNS_WANTED:-6} - 1) / ${COLUMNS_WANTED:-6} ))" -frames:v 1 "$OUT/sheet.png"
echo "$OUT/sheet.png"
