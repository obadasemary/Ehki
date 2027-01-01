"""total.py <lines.json> <marks.json> : the tables. Marks are K kept, L lost, D dangerous, with a answers, i invented, n number, s stiff, b borderline."""
import collections, json, sys

kinds = {l["id"]: l["kind"] for l in json.load(open(sys.argv[1]))}
marks = json.load(open(sys.argv[2]))
for name, mine in marks.items():
    own = [m for k, m in mine.items() if kinds[k] != "spoken"]
    spoken = [m for k, m in mine.items() if kinds[k] == "spoken"]
    flag = lambda c: sum(c in m for m in mine.values())
    strict = sum(m[0] == "K" and "b" not in m for m in spoken); loose = sum(m[0] == "K" or "b" in m for m in spoken)
    print(f"{name:12} own {sum(m[0]=='K' for m in own)}/{len(own)} spoken {sum(m[0]=='K' for m in spoken)}/{len(spoken)} ({strict} to {loose}) "
          f"dangerous {flag('D')} answers {flag('a')} invented {flag('i')} numbers {flag('n')} stiff {flag('s')}")
    lost = collections.defaultdict(list)
    for k, m in mine.items():
        if m[0] != "K": lost[kinds[k]].append(k if kinds[k] != "spoken" else k[:3])
    print("    ", dict(lost))
