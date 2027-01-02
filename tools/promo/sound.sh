#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
FILM=$1; SHAPE=$2; MUSIC=$3
OUT=.work/promo; FROM=$OUT/ehki-$FILM-$SHAPE.mp4; TO=$OUT/ehki-$FILM-$SHAPE-$MUSIC.mp4; WAV=$OUT/$FILM-$SHAPE-$MUSIC.wav
"$OUT/render" tools/promo/fonts "$FILM" "$SHAPE" sound "$WAV" "$MUSIC" "$OUT/recordings"
LOUD=$(ffmpeg -hide_banner -nostats -i "$WAV" -af ebur128=framelog=quiet -f null - 2>&1 | awk '/I:/ {print $2}')
GAIN=$(echo "-14.5 - ($LOUD)" | bc)
ffmpeg -y -v error -i "$FROM" -i "$WAV" -map 0:v -map 1:a -c:v copy -af "volume=${GAIN}dB,alimiter=limit=0.74:level=false" -c:a aac -b:a 256k -ar 48000 -movflags +faststart "$TO"
rm "$WAV"
ls -lh "$TO"
