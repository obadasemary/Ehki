import json, sys
from rapidfuzz.distance import Levenshtein
from common import *

OUT = WORK + "/out"
blocks = json.load(open(OUT + "/mixed.blocks.json"))
pieces = json.load(open(OUT + "/mixed.pieces.json"))


def joined(row):
    return " ".join(word["text"] for part in row["pieces"] for word in part if word["text"].strip())


def alone(listener):
    if listener == "cohere":
        found = {}
        for row in lines(OUT + "/blocks.cohere.jsonl"):
            found[row["file"]] = found.get(row["file"], "") + " " + row["text"]
        return [next((text for path, text in found.items() if path.endswith(f"/{index:02d}.wav")), "") for index in range(len(blocks))]
    return [joined(row) for row in lines(OUT + "/blocks.tiny-clips.jsonl")]


def together(listener):
    if listener == "cohere":
        return [(row["text"], row["start"], row["end"], None) for row in lines(OUT + "/mixed.cohere.jsonl")]
    if listener == "tiny-whole":
        return [(joined(row), 0, 0, row["language"]) for row in lines(OUT + "/mixed.tiny-whole.jsonl")]
    return [(joined(row), *span, row["language"]) for row, span in zip(lines(OUT + "/mixed.tiny-pieces.jsonl"), pieces)]


for listener in sys.argv[1:]:
    own = alone(listener)
    parts = together(listener)
    words = [(word, index, position, len(mine)) for index, text in enumerate(own) for mine in [plain(text)] for position, word in enumerate(mine)]
    guess = [word for text, *_ in parts for word in plain(text)]
    same = set()
    for step in Levenshtein.opcodes([word for word, *_ in words], guess):
        if step.tag == "equal":
            same |= set(range(step.src_start, step.src_end))
    print(f"\n== {listener}: {len(words)} words when each block is heard alone, {len(guess)} in one go, kept {100 * len(same) / len(words):.0f}%")
    edge = {"first 8 words": [0, 0], "last 8 words": [0, 0], "middle": [0, 0]}
    each = [[0, 0] for _ in blocks]
    for number, (word, index, position, count) in enumerate(words):
        good = number in same
        kind = "first 8 words" if position < 8 and index else "last 8 words" if position >= count - 8 and index + 1 < len(blocks) else "middle"
        edge[kind][0] += good
        edge[kind][1] += 1
        each[index][0] += good
        each[index][1] += 1
    print({kind: f"{100 * good / max(1, total):.0f}% of {total}" for kind, (good, total) in edge.items()})
    for block, (good, total) in zip(blocks, each):
        across = [round(end - start, 1) for start, end in pieces if start < block["at"] - 0.5 and end > block["at"] + 0.5]
        print(clock(block["at"]), block["language"], f"{block['until'] - block['at']:5.0f} s", "quiet before" if block["wide"] else "straight on  ",
              f"kept {good}/{total}", "LOST" if total and good < total / 2 else "", f"one piece of {across[0]} s covers the switch" if across else "")
