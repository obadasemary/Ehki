"""sheet.py <lines.json> <sheet.txt> <key.json> <out.json>... : one shuffled sheet without model names."""
import json, random, re, sys

lines, sheet, key = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
runs = [json.load(open(p)) for p in sys.argv[4:]]
dice, keys, text = random.Random(20270103), {}, []
for line in lines:
    told = {}
    for run in runs:
        answer = run["lines"][line["id"]]["out"]
        told.setdefault(re.sub(r"[^\w:/.%-]+", " ", answer.lower()).strip(" ."), [answer, []])[1].append(run["name"])
    choices = list(told.values()); dice.shuffle(choices)
    text.append(f"\n{line['id'][:22]} | {line['text']}\n   ref: {line['ref']}")
    for letter, (answer, names) in zip("abcdefgh", choices):
        keys[f"{line['id']}/{letter}"] = names
        text.append(f"   {letter}) {answer}")
open(sheet, "w").write("\n".join(text)); json.dump(keys, open(key, "w"), indent=0)
print(len(keys), "translations to mark")
