import json, re, sys
from rapidfuzz.distance import Levenshtein
from whisper_normalizer.english import EnglishTextNormalizer
from common import *

english = EnglishTextNormalizer()
name = "english"
OUT = WORK + "/out"


def cues(path, offset):
    found = []
    for block in re.split(r"\n\s*\n(?=\d+\n)", open(path, encoding="utf-8-sig").read()):
        rows = block.strip().split("\n")
        if len(rows) < 3 or "-->" not in rows[1]:
            continue
        start, end = (sum(float(part.replace(",", ".")) * scale for part, scale in zip(time.strip().split(":"), (3600, 60, 1))) for time in rows[1].split("-->"))
        found.append((start + offset, end + offset, " ".join(rows[2:])))
    return found


def reference():
    with wave.open(f"{WORK}/source/en/S1P1.wav") as file:
        first = file.getnframes() / RATE
    words, tags, spans = [], [], []
    for part, offset in (("S1P1", 0), ("S1P2", first)):
        for start, end, text in cues(f"{WORK}/source/en/{part}.srt", offset):
            tags += [(start, tag) for tag in re.findall(r"\[[^\]]*\]", text)]
            text = re.sub(r"\[\?|\?\]", "", text)
            text = re.sub(r"\[[^\]]*\]|^\s*[A-Z][A-Z .'-]{2,}:", "", text)
            if not text.strip():
                continue
            spans.append((start, end))
            mine = english(text).split()
            words += [(word, start + (end - start) * (index + 0.5) / len(mine)) for index, word in enumerate(mine)]
    return words, tags, spans


def heard(which):
    if which == "cohere":
        rows = lines(f"{OUT}/{name}.cohere.jsonl")
        return [(row["text"], row["start"], row["end"]) for row in rows]
    if which == "tiny-whole":
        row = lines(f"{OUT}/{name}.tiny-whole.jsonl")[0]
        return [(" ".join(word["text"] for word in part if word["text"].strip()), part[0]["start"], part[-1]["end"]) for part in row["pieces"] if part]
    pieces = json.load(open(f"{OUT}/{name}.pieces.json"))
    return [(" ".join(word["text"] for part in row["pieces"] for word in part if word["text"].strip()), *span) for row, span in zip(lines(f"{OUT}/{name}.{which}.jsonl"), pieces)]


def compare(words, parts):
    guess = [(word, start + (end - start) * (index + 0.5) / len(mine)) for text, start, end in parts for mine in [english(text).split()] for index, word in enumerate(mine)]
    right, swapped, dropped, added = [], [], [], []
    for step in Levenshtein.opcodes([word for word, _ in words], [word for word, _ in guess]):
        if step.tag == "equal":
            right += range(step.src_start, step.src_end)
        elif step.tag == "replace":
            swapped += range(step.src_start, step.src_end)
        elif step.tag == "delete":
            dropped += range(step.src_start, step.src_end)
        else:
            added += range(step.dest_start, step.dest_end)
    return guess, right, swapped, dropped, added


def runs(indices, shortest):
    found = []
    for index in indices:
        if found and index == found[-1][-1] + 1:
            found[-1].append(index)
        else:
            found.append([index])
    return [run for run in found if len(run) >= shortest]


if __name__ == "__main__":
    words, tags, spans = reference()
    pieces = json.load(open(f"{OUT}/{name}.pieces.json"))
    outside = [time for _, time in words if not any(start - 0.5 <= time <= end + 0.5 for start, end in pieces)]
    print("reference words", len(words), "outside every piece", len(outside))
    print("tags", [(clock(time), tag) for time, tag in tags])
    for which in sys.argv[1:]:
        guess, right, swapped, dropped, added = compare(words, heard(which))
        print(f"\n== {which}: errors {100 * (len(swapped) + len(dropped) + len(added)) / len(words):.1f}%  swapped {len(swapped)} dropped {len(dropped)} added {len(added)} written {len(guess)}")
        by = {}
        for kind, times in (("words", [time for _, time in words]), ("wrong", [words[index][1] for index in swapped + dropped] + [guess[index][1] for index in added])):
            for time in times:
                by.setdefault(int(time // 600), {"words": 0, "wrong": 0})[kind] += 1
        print("by 10 minutes", " ".join(f"{bucket * 10}:{100 * row['wrong'] / max(1, row['words']):.0f}%" for bucket, row in sorted(by.items())))
        print("arabic words written", sum(is_arabic(word) for word, _ in guess))
        print("dropped together, 10 or more:")
        for run in runs(dropped, 10):
            print("  ", clock(words[run[0]][1]), len(run), "|", " ".join(words[index][0] for index in run)[:160])
        print("added together, 8 or more:")
        for run in runs(added, 8):
            print("  ", clock(guess[run[0]][1]), len(run), "|", " ".join(guess[index][0] for index in run)[:160])
