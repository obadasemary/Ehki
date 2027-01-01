import json, os, sys
from common import *
from cut import cut

model = os.path.expanduser("~/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf")
helper = Helper(ROOT + "/.build/debug/EhkiListener", ROOT + "/Vendor/transcribe/silero-vad-v6.2-F32.gguf", model)
for name in sys.argv[1:]:
    saved = f"{WORK}/out/{name}.voice.json"
    samples = read(f"{WORK}/audio/{name}.wav")
    if not os.path.exists(saved):
        found = []
        for start in range(0, len(samples), RATE * 30):
            found += helper.voice(samples[start:start + RATE * 30])
        json.dump(found + helper.voice(samples[:0]), open(saved, "w"))
    chances = json.load(open(saved))
    kept = cut(chances, len(samples))
    shipped = json.load(open(f"{WORK}/out/{name}.pieces.json"))
    free = cut(chances, len(samples), plain=True)
    print(f"== {name}: {len(shipped)} pieces shipped, {len(kept)} here, {len(free)} with no protection")
    covered = [[start * RATE, end * RATE] for start, end in shipped]
    stretches = [[start, end] for start, end in zip([0] + [end for _, end in covered], [start for start, _ in covered] + [len(samples)]) if end - start > 2 * RATE]
    for start, end in stretches:
        start, end = int(start), int(end)
        part = chances[start // FRAME:end // FRAME + 1]
        text, status = helper.hear(samples[start:min(end, start + 30 * RATE)])
        print(clock(start / RATE), f"{(end - start) / RATE:.1f} s", f"highest {max(part):.2f}", "REMOVED BY THE PROTECTION" if any(low < end and high > start and min(high, end) - max(low, start) > RATE for low, high in free) else "", "|", text[:230])
helper.close()
