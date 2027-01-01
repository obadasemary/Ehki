import json, math, sys

lines = json.load(open(sys.argv[1]))["lines"]
for name, bad in (("marks", {"lost"}), ("borderline counted as lost", {"lost", "borderline"})):
    print(name)
    for listener in ("cohere2b", "nano", "qwencleo", "tinyasr"):
        lost = {line["id"] for line in lines if line[listener] in bad}
        nano = {line["id"] for line in lines if line["nano"] in bad}
        talk = sum(line["set"] == "conversational" for line in lines if line["id"] in lost)
        mine, other = len(lost - nano), len(nano - lost)
        total = mine + other
        chance = min(1, 2 * sum(math.comb(total, count) for count in range(min(mine, other) + 1)) / 2 ** total)
        print(f"  {listener}: kept {100 - talk} of 100 conversational, lost {len(lost)} of 200, only it {mine}, only nano {other}, p {chance:.5f}")
