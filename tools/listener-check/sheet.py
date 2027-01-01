import json, random, re, sys

folder, output = sys.argv[1:3]
LISTENERS = ["tinyasr", "qwencleo", "cohere2b", "nano"]


def plain(text):
    return " ".join(re.sub(r"[^\w\s]", " ", re.sub("[\u064b-\u0652\u0640]", "", text)).split())


heard = {}
for name in LISTENERS:
    heard[name] = {}
    for line in open(f"{folder}/out/lines-{name}.jsonl"):
        row = json.loads(line)
        text = row["text"] if "text" in row else " ".join(word["text"] for piece in row["pieces"] for word in piece)
        heard[name][row["file"]] = plain(text)

items = [item for item in json.load(open(f"{folder}/items.json")) if item["set"] != "silence"]
rng = random.Random(77)
rng.shuffle(items)
key, sheet = {}, []
for number, item in enumerate(items, 1):
    texts = {}
    for name in LISTENERS:
        texts.setdefault(heard[name][item["wav"]], []).append(name)
    order = list(texts)
    rng.shuffle(order)
    sheet.append(f"#{number} {plain(item['ref'])}")
    for letter, text in zip("abcd", order):
        key[f"{number}{letter}"] = {"item": item["id"], "listeners": texts[text], "text": text}
        sheet.append(f"  {letter}) {text or '(nothing)'}")
json.dump(key, open(f"{output}/key.json", "w"), ensure_ascii=False)
open(f"{output}/sheet.txt", "w").write("\n".join(sheet) + "\n")
print(len(sheet) - len(items), "texts to mark")
