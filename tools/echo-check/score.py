import json, re, sys, unicodedata
from pathlib import Path

NEAR = 4


def plain(text):
    text = "".join(letter for letter in unicodedata.normalize("NFKD", text.lower()) if not unicodedata.combining(letter))
    text = re.sub("[أإآٱ]", "ا", text).replace("ة", "ه").replace("ى", "ي").replace("ـ", "")
    return re.findall(r"[^\W_]+", text)


def words(lines, track=None):
    return [(word, line["start"], line["end"]) for line in lines if track is None or line["track"] == track for word in plain(line["text"])]


def alike(one, two):
    if one == two:
        return True
    if min(len(one), len(two)) < 4:
        return False
    row = list(range(len(two) + 1))
    for place, letter in enumerate(one, 1):
        last, row[0] = row[0], place
        for index, other in enumerate(two, 1):
            last, row[index] = row[index], min(row[index] + 1, row[index - 1] + 1, last + (letter != other))
    return row[-1] <= max(len(one), len(two)) // 4


def matched(found, wanted):
    table = [[0] * (len(wanted) + 1) for _ in range(len(found) + 1)]
    def same(i, j):
        return found[i][1] < wanted[j][2] + NEAR and wanted[j][1] < found[i][2] + NEAR and alike(found[i][0], wanted[j][0])
    for i in reversed(range(len(found))):
        for j in reversed(range(len(wanted))):
            table[i][j] = table[i + 1][j + 1] + 1 if same(i, j) else max(table[i + 1][j], table[i][j + 1])
    i = j = 0
    pairs = []
    while i < len(found) and j < len(wanted):
        if same(i, j) and table[i][j] == table[i + 1][j + 1] + 1:
            pairs.append((i, j))
            i, j = i + 1, j + 1
        elif table[i + 1][j] >= table[i][j + 1]:
            i += 1
        else:
            j += 1
    return pairs


def score(scene, name):
    def read(file):
        return json.loads((scene / f"{file}.json").read_text())
    notes = json.loads((scene / "scene.json").read_text())["notes"]
    lines = [line for line in read(name) if line["track"] == "me"]
    own, theirs, found = words(read("alone"), "me"), words(read("theirs"), None), words(lines)
    kept = matched(found, own)
    used = {i for i, _ in kept}
    left = [word for index, word in enumerate(found) if index not in used]
    leaked = len(matched(left, theirs))
    def said(kind):
        wanted = [(word, n["start"], n["end"]) for n in notes if n["kind"] == kind for word in plain(n["text"])]
        return len(matched(found, wanted)), len(wanted)
    return dict(own=len(own), theirs=len(theirs), leaked=leaked, lost=len(own) - len(kept), other=len(left) - leaked, replies=said("reply"), repeats=said("repeat"))


if __name__ == "__main__":
    scenes, names = sorted(Path(sys.argv[1]).glob("scenes/*")), sys.argv[2].split(",")
    print("leaked words / own words lost / words from neither")
    print(f"{'':14}{'theirs':>7}{'own':>5}" + "".join(f"{name:>16}" for name in names))
    total = {name: [] for name in names}
    for scene in scenes:
        found = [score(scene, name) for name in names]
        print(f"{scene.name:14}{found[0]['theirs']:7}{found[0]['own']:5}" + "".join(f"{f['leaked']:>8}/{f['lost']:>3}/{f['other']:>3}" for f in found))
        for name, one in zip(names, found):
            total[name].append(one)
    def add(name, key):
        return sum(one[key] for one in total[name])
    print(f"{'all':14}{add(names[0], 'theirs'):7}{add(names[0], 'own'):5}" + "".join(f"{add(n, 'leaked'):>8}/{add(n, 'lost'):>3}/{add(n, 'other'):>3}" for n in names))
    for key in ("replies", "repeats"):
        print(f"{key + ' written':26}" + "".join(f"{sum(o[key][0] for o in total[n]):>12}/{sum(o[key][1] for o in total[n]):>3}" for n in names))
