import json, os, random
from common import *

chosen = random.Random(20270102)
picked = []
for name, count in (("arabic", 24), ("podcast", 12)):
    with wave.open(f"{WORK}/audio/{name}.wav") as file:
        length = file.getnframes() / RATE
    for index in range(count):
        low, high = length * index / count, length * (index + 1) / count - 60
        start = round(chosen.uniform(low, max(low, high)), 1)
        path = f"{WORK}/minutes/{name}-{index + 1:02d}.wav"
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write(path, read(f"{WORK}/audio/{name}.wav", start, start + 60))
        picked.append({"name": name, "start": start, "end": start + 60, "path": path})
json.dump(picked, open(f"{WORK}/out/minutes.json", "w"), indent=1)
print([(row["name"], clock(row["start"])) for row in picked])
