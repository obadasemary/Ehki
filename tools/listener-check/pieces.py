import array, json, os, sys, wave
import transcribe_cpp

RATE = 16000
WIDEN = int(os.environ.get("WIDEN", "3"))
listing, folder, output = sys.argv[1:4]
session = transcribe_cpp.Model(os.environ["VAD"]).vad_session()
os.makedirs(folder, exist_ok=True)
found = []
for path in (line.strip() for line in open(listing)):
    with wave.open(path) as file:
        pcm = array.array("h", file.readframes(file.getnframes()))
    samples = array.array("f", (value / 32768 for value in pcm))
    pieces = []
    for segment in session.run(samples, min_silence_ms=300, speech_pad_ms=200, max_speech_ms=29000).segments:
        start, end = segment.start_sample, segment.end_sample
        if pieces and end - pieces[-1][0] <= 30 * RATE and (start - pieces[-1][1] < 1.5 * RATE or pieces[-1][1] - pieces[-1][0] < 4 * RATE and start - pieces[-1][1] < 5 * RATE):
            pieces[-1][1] = end
        else:
            pieces.append([start, end])
    cuts = [list(piece) for piece in pieces]
    for index, piece in enumerate(pieces):
        before = cuts[index - 1][1] if index else 0
        after = pieces[index + 1][0] if index + 1 < len(pieces) else len(pcm)
        missing = max(0, WIDEN * RATE - (piece[1] - piece[0]))
        start = max(before, piece[0] - missing // 2)
        end = min(after, start + max(piece[1] - start, WIDEN * RATE))
        cuts[index] = [max(before, min(start, end - WIDEN * RATE)), end] if missing else piece
    for index, (start, end) in enumerate(cuts):
        name = f"{folder}/{os.path.basename(path)[:-4]}-{index:04d}.wav"
        with wave.open(name, "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(pcm[start:end].tobytes())
        found.append({"file": name, "source": path, "start": start / RATE, "end": end / RATE})
json.dump(found, open(output, "w"))
print(len(found), "pieces", round(sum(piece["end"] - piece["start"] for piece in found)), "s")
