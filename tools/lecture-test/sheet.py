import json, os, sys
from common import *

OUT = WORK + "/out/"
whisper = {row["path"]: row["text"] for row in lines(OUT + "minutes.whisper.jsonl")}
cleo = {row["file"]: row["text"] for row in lines(OUT + "minutes.cleo.jsonl")}
first, last = int(sys.argv[1]), int(sys.argv[2])
for number, row in enumerate(json.load(open(OUT + "minutes.json"))[first:last], first + 1):
    name, start, end = row["name"], row["start"], row["end"]
    spans = json.load(open(f"{OUT}{name}.pieces.json"))
    inside = [index for index, (low, high) in enumerate(spans) if low < end and high > start]
    cohere = [part["text"] for part in lines(f"{OUT}{name}.cohere.jsonl") if part["start"] < end and part["end"] > start]
    whole = [word["text"] for part in lines(f"{OUT}{name}.tiny-whole.jsonl")[0]["pieces"] for word in part if word["text"].strip() and spans[inside[0]][0] <= word["start"] < spans[inside[-1]][1]]
    print(f"\n### {number} {name} {clock(spans[inside[0]][0])} to {clock(spans[inside[-1]][1])}")
    print("C:", " / ".join(cohere))
    print("T:", " ".join(whole))
    print("Q:", " / ".join(cleo[f"{WORK}/pieces/{name}/{index:04d}.wav"] for index in inside))
    print("W:", whisper[row["path"]].strip())
