import array, json, os, random, sys
from common import *

APP = ROOT + "/.build/debug/EhkiListener"
VOICE = ROOT + "/Vendor/transcribe/silero-vad-v6.2-F32.gguf"
chosen = random.Random(20270102)
sources = {"en": "english", "ar": "arabic"}
spans = {"en": (60, 7180), "ar": (150, 7190)}


def chances(name):
    saved = f"{WORK}/out/{name}.voice.json"
    if not os.path.exists(saved):
        helper = Helper(APP, VOICE, "/nowhere")
        samples, found = read(f"{WORK}/audio/{name}.wav"), []
        for start in range(0, len(samples), RATE * 30):
            found += helper.voice(samples[start:start + RATE * 30])
        found += helper.voice(samples[:0])
        helper.close()
        json.dump(found, open(saved, "w"))
    return json.load(open(saved))


def pauses(found):
    middles, start = [], None
    for index, chance in enumerate(found + [1]):
        if chance < 0.35:
            start = index if start is None else start
        else:
            if start is not None and (index - start) * FRAME >= 0.4 * RATE:
                middles.append((start + index) / 2 * FRAME / RATE)
            start = None
    return middles


def loudness(samples):
    return (sum(value * value for value in samples[::7]) / max(1, len(samples[::7]))) ** 0.5


quiet = {language: pauses(chances(name)) for language, name in sources.items()}
lengths = [(8, 15)] * 14 + [(40, 75)] * 10 + [(180, 300)] * 4
chosen.shuffle(lengths)
half = len(lengths) // 2
slots = {language: [low + (high - low) * index / half for index in range(half)] for language, (low, high) in spans.items()}
mixed, blocks = array.array("h"), []
for index, limits in enumerate(lengths):
    language = "en" if index % 2 == 0 else "ar"
    near = slots[language][index // 2]
    wanted = chosen.uniform(*limits)
    start = min((time for time in quiet[language] if time >= near), default=None)
    end = min((time for time in quiet[language] if time > start + 4), key=lambda time: abs(time - start - wanted))
    samples = read(f"{WORK}/audio/{sources[language]}.wav", start, end)
    gain = 2300 / loudness(samples)
    samples = array.array("h", (max(-32768, min(32767, int(value * gain))) for value in samples))
    wide = index % 4 in (2, 3)
    if wide:
        mixed.extend(array.array("h", (chosen.randint(-3, 3) for _ in range(2 * RATE))))
    at = len(mixed) / RATE
    mixed.extend(samples)
    blocks.append({"language": language, "at": at, "until": len(mixed) / RATE, "source": sources[language], "from": start, "to": end, "wide": wide})
write(f"{WORK}/audio/mixed.wav", mixed)
json.dump(blocks, open(f"{WORK}/out/mixed.blocks.json", "w"), indent=1)
for block in blocks:
    print(clock(block["at"]), block["language"], round(block["until"] - block["at"], 1), "s from", clock(block["from"]), "after 2 s of quiet" if block["wide"] else "")
print(round(len(mixed) / RATE), "s")
os.makedirs(f"{WORK}/blocks", exist_ok=True)
for index, block in enumerate(blocks):
    write(f"{WORK}/blocks/{index:02d}.wav", mixed[int(block["at"] * RATE):int(block["until"] * RATE)])
