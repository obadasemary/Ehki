#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
FILM=$1; SHAPE=$2; RATE=${RATE:-60}; PARTS=${PARTS:-6}; MUSIC=${MUSIC:-kanun}
OUT=.work/promo; WORK=$OUT/work/$FILM-$SHAPE
SIZE=$([ "$SHAPE" = wide ] && echo 1920x1080 || echo 1080x1920)
LENGTH=$($OUT/render tools/promo/fonts "$FILM" "$SHAPE" length)
FRAMES=$(echo "$LENGTH * $RATE / 1" | bc)
rm -rf "$WORK"; mkdir -p "$WORK"
STEP=$(( (FRAMES + PARTS - 1) / PARTS ))
PIDS=()
for i in $(seq 0 $((PARTS - 1))); do
  ( set -o pipefail
    nice "$OUT/render" tools/promo/fonts "$FILM" "$SHAPE" frames "$RATE" $((i * STEP)) $(((i + 1) * STEP)) |
      nice ffmpeg -y -v error -f rawvideo -pix_fmt bgra -s "$SIZE" -r "$RATE" -i - -threads 2 -c:v libx264rgb -qp 0 -preset ultrafast "$WORK/$i.mkv" ) &
  PIDS+=($!)
  echo "file '$i.mkv'" >> "$WORK/list.txt"
done
"$OUT/render" tools/promo/fonts "$FILM" "$SHAPE" sound "$WORK/sound.wav" "$MUSIC" "$OUT/recordings"
for p in "${PIDS[@]}"; do wait "$p"; done
LOUD=$(ffmpeg -hide_banner -nostats -i "$WORK/sound.wav" -af ebur128=framelog=quiet -f null - 2>&1 | awk '/I:/ {print $2}')
GAIN=$(echo "-14.5 - ($LOUD)" | bc)
nice ffmpeg -y -v error -f concat -i "$WORK/list.txt" -i "$WORK/sound.wav" \
  -vf "noise=alls=2:allf=t,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -af "volume=${GAIN}dB,alimiter=limit=0.74:level=false" \
  -c:v libx264 -preset medium -crf 15 -profile:v high -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:a aac -b:a 256k -movflags +faststart -t "$LENGTH" "$OUT/ehki-$FILM-$SHAPE.mp4"
rm -rf "$WORK"
ls -lh "$OUT/ehki-$FILM-$SHAPE.mp4"
