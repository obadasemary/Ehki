import json, os, subprocess, sys
from rapidfuzz.distance import Levenshtein
from common import *
from cut import cut, strong

name, first, last = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
OUT = WORK + "/out"
home = os.path.expanduser("~/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf")
samples = read(f"{WORK}/audio/{name}.wav", first, last)
helper = Helper(ROOT + "/.build/debug/EhkiListener", ROOT + "/Vendor/transcribe/silero-vad-v6.2-F32.gguf", home)


def listen(sound):
    return [chance for at in range(0, len(sound), 10 * RATE) for chance in helper.voice(sound[at:at + 10 * RATE])] + helper.voice(sound[:0])


chances = listen(samples)
folder = f"{WORK}/pieces/remedies"
os.makedirs(folder, exist_ok=True)


def quietest(start, end):
    return min(range(start // FRAME, end // FRAME), key=lambda at: sum(chances[max(0, at - 3):at + 4])) * FRAME


def shorter(pieces, most):
    for start, end in pieces:
        while end - start > most * RATE:
            middle = quietest(start + int(most * RATE) // 2, start + int(most * RATE))
            yield [start, middle]
            start = middle
        yield [start, end]


def languages(pieces):
    windows = [(index, at) for index, (start, end) in enumerate(pieces) for at in range(start, max(start + 1, end - 3 * RATE + 1), int(1.5 * RATE))]
    paths = []
    for number, (index, at) in enumerate(windows):
        paths.append(f"{folder}/{number:05d}.wav")
        write(paths[-1], samples[at:min(at + 3 * RATE, pieces[index][1])])
    answer = subprocess.run([f"{WORK}/bin/tinyasr", ROOT + "/Vendor/tinyasr/models", "auto"], input="\n".join(paths) + "\n", capture_output=True, text=True)
    for path in paths:
        os.remove(path)
    found = {}
    for (index, at), line in zip(windows, answer.stdout.splitlines(), strict=True):
        found.setdefault(index, []).append((at, json.loads(line)["language"]))
    return found


def by_language(pieces):
    for index, heard in languages(pieces).items():
        start, end = pieces[index]
        settled = [language for _, language in heard]
        for place in range(1, len(settled) - 1):
            if settled[place - 1] == settled[place + 1]:
                settled[place] = settled[place - 1]
        for place in range(1, len(settled)):
            if settled[place] != settled[place - 1]:
                middle = quietest(heard[place][0], heard[place][0] + 2 * RATE)
                if middle - start > RATE and end - middle > RATE:
                    yield [start, middle]
                    start = middle
        yield [start, end]


def hear(pieces):
    return [(start, end, helper.hear(samples[start:end])[0]) for start, end in pieces]


today = cut(chances, len(samples))
quiet = cut(chances, len(samples), plain=True)
ways = {"today": today, "keep quiet voices": quiet, "pieces up to 12 s": list(shorter(quiet, 12)), "up to 12 s, strict rule": [piece for piece in shorter(quiet, 12) if strong(chances[piece[0] // FRAME:piece[1] // FRAME + 1], 0.94, 4)], "split by language": list(by_language(quiet))}
results = {way: hear(pieces) for way, pieces in ways.items()}
json.dump({way: [(first + start / RATE, first + end / RATE, text) for start, end, text in rows] for way, rows in results.items()},
          open(f"{OUT}/remedies.{name}.json", "w"), ensure_ascii=False)
for way, rows in results.items():
    words = [word for *_, text in rows for word in plain(text)]
    print(f"{way}: {len(rows)} pieces, {len(words)} words, {sum(map(is_arabic, words))} Arabic")
if name == "mixed":
    blocks = [block for block in json.load(open(OUT + "/mixed.blocks.json")) if first <= block["at"] and block["until"] <= first + len(samples) / RATE + 0.1]
    own = []
    for block in blocks:
        sound = samples[int((block["at"] - first) * RATE):int((block["until"] - first) * RATE)]
        voices = listen(sound)
        pieces = cut(voices, len(sound), plain=True) or [[0, len(sound)]]
        own.append(" ".join(helper.hear(sound[start:end], block["language"])[0] for start, end in pieces))
    words = [(word, index) for index, text in enumerate(own) for word in plain(text)]
    for way, rows in results.items():
        same = [0] * len(blocks)
        for step in Levenshtein.opcodes([word for word, _ in words], [word for *_, text in rows for word in plain(text)]):
            if step.tag == "equal":
                for number in range(step.src_start, step.src_end):
                    same[words[number][1]] += 1
        total = [sum(index == number for _, index in words) for number in range(len(blocks))]
        poor = [f"{clock(block['at'])} {block['language']} {good}/{count}" for block, good, count in zip(blocks, same, total) if good < count * 0.5]
        print(f"{way}: kept {100 * sum(same) / len(words):.1f}% of {len(words)}; turns with less than half kept: {len(poor)} {poor}")
helper.close()
