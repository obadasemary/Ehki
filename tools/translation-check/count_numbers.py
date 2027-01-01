"""count_numbers.py <out.json>... : how many spoken numbers survived. Prints every miss, to be read by eye."""
import json, pathlib, re, sys

lines = {l["id"]: l for l in json.load(open(pathlib.Path(__file__).with_name("numbers.json")))}
units = {w: i for i, w in enumerate("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split())}
tens = {w: 10 * i for i, w in enumerate("twenty thirty forty fifty sixty seventy eighty ninety".split(), 2)}
ordinals = {"seventh": 7}

def plain(text):
    return re.sub(r"(?<=\d),(?=\d)", "", text.lower().replace("-", " "))

def numbers(text):
    found = set(re.findall(r"\d+(?:[.:]\d+)?", text))
    total = part = last = 0
    live = False
    for word in re.findall(r"[a-z]+", text) + ["end"]:
        value = units.get(word, tens.get(word, ordinals.get(word)))
        if value is not None:
            if live and last and not (value < 10 and last in tens.values()):
                found.add(str(total + part))
                total = part = 0
            part, last, live = part + value, value, True
        elif word == "hundred" and live:
            part, last = part * 100, 0
        elif word == "thousand" and live:
            total, part, last = total + part * 1000, 0, 0
        elif not (word == "and" and live):
            if live:
                found.add(str(total + part))
            total = part = last = 0
            live = False
    return found

for path in sys.argv[1:]:
    run = json.load(open(path))
    missed = {}
    for key, line in lines.items():
        answer = plain(run["lines"][key]["out"])
        if not set(line["want"]) <= numbers(answer) and not any(re.search(p, answer) for p in line.get("also", [])):
            missed[key] = run["lines"][key]["out"]
    print(f"{path}: {len(lines) - len(missed)} of {len(lines)}")
    for key, text in missed.items():
        print("  ", key, "/".join(lines[key]["want"]), "|", text)
