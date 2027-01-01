import json
from common import *

OUT = WORK + "/out"
NAMES = {"english": "1-english", "arabic": "2-arabic", "mixed": "3-mixed", "podcast": "4-podcast"}


def paragraphs(words, longest=30, pause=1.0):
    group = []
    for word in words:
        if group and (word["start"] - group[-1]["end"] > pause or word["end"] - group[0]["start"] > longest):
            yield group
            group = []
        group.append(word)
    if group:
        yield group


def save(name, listener, rows, note):
    path = f"{WORK}/{NAMES[name]}-{listener}.txt"
    with open(path, "w") as file:
        file.write(note + "\n\n")
        for start, end, text in rows:
            file.write(f"[{clock(start)} - {clock(end)}]\n{text.strip() or '(nothing written)'}\n\n")
    print(path, len(rows))


for name in NAMES:
    save(name, "cohere", [(row["start"], row["end"], row["text"]) for row in lines(f"{OUT}/{name}.cohere.jsonl")],
         "Cohere 2B, the way Ehki runs it. Language found by itself for each piece.")
    answer = lines(f"{OUT}/{name}.tiny-whole.jsonl")[0]
    words = [word for part in answer["pieces"] for word in part if word["text"].strip()]
    save(name, "tinyasr", [(group[0]["start"], group[-1]["end"], " ".join(word["text"] for word in group)) for group in paragraphs(words)],
         f"TinyASR, the way Ehki runs it. One language found for the whole recording: {answer['language']}.")
    spans = json.load(open(f"{OUT}/{name}.pieces.json"))
    save(name, "tinyasr-in-pieces", [(*span, f"({row['language']}) " + " ".join(word["text"] for part in row["pieces"] for word in part if word["text"].strip()))
                                      for span, row in zip(spans, lines(f"{OUT}/{name}.tiny-pieces.jsonl"))],
         "TinyASR given the same pieces as Cohere. Language found for each piece. Not how Ehki runs it today.")
