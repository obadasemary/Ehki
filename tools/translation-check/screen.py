"""screen.py <lines.json> <out.json>... : the checks a machine can do. chrF is against ArzEn's published English."""
import json, re, sys
import sacrebleu

lines = json.load(open(sys.argv[1]))
words = {"one":1,"two":2,"three":3,"four":4,"five":5,"six":6,"seven":7,"eight":8,"nine":9,"ten":10,"eleven":11,"twelve":12}
def norm(s):
    s = s.lower().replace(",", "")
    return re.sub(r"\b(" + "|".join(words) + r")\b", lambda m: str(words[m[1]]), s)
for path in sys.argv[2:]:
    run = json.load(open(path)); got = {k: v["out"] for k, v in run["lines"].items()}
    spoken = [l for l in lines if l["kind"] == "spoken"]
    chrf = sacrebleu.corpus_chrf([got[l["id"]] for l in spoken], [[l["ref"] for l in spoken]]).score
    missing = {l["id"]: [k for k in l["keep"] if norm(k) not in norm(got[l["id"]])] for l in lines}
    missing = {k: v for k, v in missing.items() if v}
    arabic = [l["id"] for l in lines if re.search("[\u0600-\u06ff]", got[l["id"]])]
    refused = [l["id"] for l in lines if not got[l["id"]] or len(got[l["id"]]) > 4 * len(l["text"]) + 80]
    late = [l["id"] for l in lines if run["lines"][l["id"]]["last"] > 10 + 0.005 * len(l["text"])]
    print(f"{run['name']:12} chrF {chrf:.1f} | Arabic left {arabic} | refused {refused} | late {late}\n   to look at: {missing}")
