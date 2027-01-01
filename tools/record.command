#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
mkdir -p recordings
ffmpeg=$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)
input=(-f avfoundation -i "${MIC:-none:default}")
[ -n "$FAKE_MIC" ] && input=(-re -f lavfi -i "sine=frequency=300:sample_rate=48000")
first=${1:-1}
last=${2:-5}
for ((n = first; n <= last; n++)); do
    id=$(printf '%02d' "$n")
    line=$(sed -n "s/^$n\. //p" docs/test-recordings-reading.txt)
    while true; do
        printf '\n[%s]  %s\n\n' "$id" "$line"
        read -r -p "Enter = start recording " _ || exit 1
        "$ffmpeg" -nostdin -y -v error "${input[@]}" -ac 1 -ar 16000 -c:a pcm_s16le "recordings/$id.wav" &
        pid=$!
        read -r -p "Recording... speak, then Enter = stop " _
        sleep 0.3
        kill -TERM "$pid" 2>/dev/null
        wait "$pid" 2>/dev/null
        level=$("$ffmpeg" -nostdin -i "recordings/$id.wav" -af volumedetect -f null - 2>&1 | sed -n 's/.*max_volume: \(.*\) dB/\1/p')
        if [ -z "$level" ] || [ "${level%.*}" -lt -50 ]; then
            echo "No sound was recorded. Allow Terminal in System Settings > Privacy & Security > Microphone, then try again."
            continue
        fi
        read -r -p "Saved $id.wav. Enter = next, r = record again " again
        [ "$again" = r ] || break
    done
done
printf '\nDone. Files are in %s/recordings\n' "$PWD"
