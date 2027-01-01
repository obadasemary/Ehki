import json
from score import *

first, last = 3000, 3900
words, _, _ = reference()
words = [word for word in words if first <= word[1] < last]
found = json.load(open(f"{OUT}/remedies.english.json"))
for way, rows in found.items():
    guess, right, swapped, dropped, added = compare(words, [(text, start, end) for start, end, text in rows])
    print(f"english {way}: swapped {len(swapped)} dropped {len(dropped)} added {len(added)} of {len(words)}, {100 * (len(swapped) + len(dropped) + len(added)) / len(words):.1f}%")
found = json.load(open(f"{OUT}/remedies.arabic.json"))
today = [(word, 0) for *_, text in found["today"] for word in plain(text)]
for way, rows in found.items():
    other = [word for *_, text in rows for word in plain(text)]
    changes = Levenshtein.distance([word for word, _ in today], other)
    print(f"arabic {way}: {len(other)} words, {100 * changes / len(today):.1f}% differ from today, {sum(map(is_latin, other))} in Latin letters")
