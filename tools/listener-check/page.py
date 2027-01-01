import json, random, sys

folder, output = sys.argv[1:3]
NAMES = {"tinyasr": "TinyASR", "qwencleo": "QwenCleo", "cohere2b": "Cohere 2B", "nano": "Cohere Nano"}
key = json.load(open(f"{folder}/blind/key.json"))
items = {item["id"]: item for item in json.load(open(f"{folder}/items.json"))}
verdicts = json.load(open(f"{folder}/blind/verdicts.json"))
references = {}
for line in open(f"{folder}/blind/sheet.txt"):
    if line.startswith("#"):
        number, text = line[1:].strip().split(" ", 1)
        references[number] = text

pool = {}
for mark, row in key.items():
    for name in row["listeners"]:
        group = (name, items[row["item"]]["set"], verdicts[name][row["item"]])
        pool.setdefault(group, []).append((row["item"], references[mark.rstrip("abcd")], row["text"]))

rng = random.Random(20270101)
used, lines = set(), []
plan = [(name, kind, lost) for name in NAMES for kind, lost in
        [("conversational", True), ("conversational", False), ("conversational", False), ("hard", True), ("hard", False)]]
for name, kind, lost in plan:
    choices = [row for row in sorted(pool[name, kind, lost]) if row[0] not in used and row[2]]
    item, reference, text = rng.choice(choices)
    used.add(item)
    lines.append({"id": item, "said": reference, "heard": text, "by": NAMES[name], "lost": lost})
rng.shuffle(lines)
template = open(__file__.replace("page.py", "page-template.html")).read()
open(output, "w").write(template.replace("LINES_HERE", json.dumps(lines, ensure_ascii=False).replace("<", "\\u003c")))
print(len(lines), "lines,", sum(line["lost"] for line in lines), "marked lost")
