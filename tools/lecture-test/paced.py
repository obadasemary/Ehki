import json, os, subprocess, sys, time
from common import *
from cut import cut

listener, name, first, last, output = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
speed = float(os.environ.get("SPEED", "1"))
home = os.path.expanduser("~/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf")
common_english = {"okay", "ok", "yes", "no", "bye", "bye bye", "thanks", "thank you", "you re welcome", "sorry", "hi", "hello"}
samples = read(f"{WORK}/audio/{name}.wav", first, last)
voice = Helper(ROOT + "/.build/debug/EhkiListener", ROOT + "/Vendor/transcribe/silero-vad-v6.2-F32.gguf", home)
folder = f"{WORK}/pieces/paced"
os.makedirs(folder, exist_ok=True)
if listener == "cohere":
    voice.ask("prepare", samples[:0])
    heavy = voice.process

    def hear(piece, index):
        text, status = voice.hear(piece)
        if len(piece) < 3 * RATE and " ".join(plain(text)) not in common_english:
            text, status = voice.hear(piece, "ar")
        return {"text": text, "status": status}
else:
    heavy = subprocess.Popen([f"{WORK}/bin/tinyasr", ROOT + "/Vendor/tinyasr/models", "auto"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

    def hear(piece, index):
        path = f"{folder}/{index:04d}.wav"
        write(path, piece)
        heavy.stdin.write(path + "\n")
        heavy.stdin.flush()
        answer = json.loads(heavy.stdout.readline())
        return {"text": "".join(("" if word.get("join") else " ") + word["text"] for part in answer["pieces"] for word in part).strip(), "language": answer["language"]}

chances, offset, count = [], 0, 0
begun = time.monotonic()
with open(output, "w") as file:
    def emit(piece):
        global count
        asked = time.monotonic()
        answer = hear(samples[piece[0]:piece[1]], count)
        done = time.monotonic()
        count += 1
        file.write(json.dumps({"start": first + piece[0] / RATE, "end": first + piece[1] / RATE, **answer, "took": round(done - asked, 3),
                               "after_speech": round(done - begun - piece[1] / RATE / speed, 3), "load": os.getloadavg()[0],
                               "footprint": memory(heavy.pid)["footprint"]}, ensure_ascii=False) + "\n")
        file.flush()

    for second in range(0, len(samples), RATE):
        arrived = min(len(samples), second + RATE)
        time.sleep(max(0, begun + arrived / RATE / speed - time.monotonic()))
        chances += voice.voice(samples[second:arrived])
        if arrived == len(samples):
            chances += voice.voice(samples[:0])
        known = len(chances) * FRAME
        base = offset // FRAME
        pieces = [[start + base * FRAME, end + base * FRAME] for start, end in cut(chances[base:], known - base * FRAME)]
        for index, (start, end) in enumerate(pieces):
            settled = index + 1 < len(pieces) or known - end > (5.5 if end - start < 4 * RATE else 2) * RATE or arrived == len(samples)
            if not settled:
                break
            emit([start, end])
            offset = end
voice.close()
if listener != "cohere":
    heavy.stdin.close()
    heavy.wait()
