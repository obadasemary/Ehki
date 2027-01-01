"""pick.py <data> <ids.json> <lines.json> [seed] [ids to leave out]"""
import collections, csv, json, random, re, sys
import pyarrow.parquet as pq

data, out_ids, out_lines = sys.argv[1:4]
seed = int(sys.argv[4]) if len(sys.argv) > 4 else 20270102
used = json.load(open(sys.argv[5])) if len(sys.argv) > 5 else []
plain = lambda s: re.sub("[أإآ]", "ا", re.sub(r"\[[^]]*\]", "", s)).replace("ة", "ه").replace("ى", "ي")
words = lambda s: {w for w in re.findall(r"[\u0621-\u064a]+", plain(s)) if len(w) > 2}
pairs = [r for f in ("train", "test-00000-of-00001") for r in pq.read_table(f"{data}/{f}.parquet").to_pylist()]
index = collections.defaultdict(list)
for i, r in enumerate(pairs):
    for w in words(r["arz"]):
        index[w].append(i)
pool = []
for split in ("dev", "test"):
    for r in csv.DictReader(open(f"{data}/arzen-{split}.csv")):
        known = words(r["text"])
        if r["role"] != "participant" or r["has_codeswitch"] != "True" or not 7 <= int(r["n_words"]) <= 30 or len(known) < 5:
            continue
        seen = collections.Counter(i for w in known for i in index[w]).most_common(1)
        if seen and seen[0][1] / len(known) >= 0.85 and abs(len(pairs[seen[0][0]]["arz"].split()) - int(r["n_words"])) <= 6:
            pool.append({"id": r["utt_id"], "speaker": r["speaker"], "text": r["text"], "ref": pairs[seen[0][0]]["en"]})
random.Random(seed).shuffle(pool)
taken, count = [], collections.Counter()
for r in pool:
    if r["id"] not in used and count[r["speaker"]] < 5 and len(taken) < 60:
        count[r["speaker"]] += 1
        taken.append({"id": r["id"], "kind": "spoken", "text": re.sub(r"\[[^]]*\]", "", r["text"]).strip(), "ref": r["ref"], "keep": []})
json.dump([r["id"] for r in taken], open(out_ids, "w"), indent=0)
json.dump(([] if used else json.load(open("lines.json"))) + taken, open(out_lines, "w"), ensure_ascii=False, indent=1)
print(len(pool), len(taken), len(count))
