import sys
from common import *
def norm(s):
    s=s.lower(); s=re.sub('[إأآٱ]','ا',s).replace('ى','ي').replace('ة','ه').replace('ؤ','و').replace('ئ','ي'); s=re.sub('[\u064b-\u0652\u0640]','',s); return re.sub(r'[^\w\s]',' ',s).split()
SAME=[["okay","ok","اوكي","اوكيه","اوكه"],["yes","يس"],["yeah","ايوه","اه","ايوا","يه","اها"],["no","لا","نو","لاه","لاء"],["بس"],["bye","باي"],["hi","هاي"],["hello","هالو","الو"],["thanks","ثانكس"],
["طيب","طب"],["تمام"],["ماشي"],["يعني"],["طبعا"],["حاضر"],["صح"],["كده","كدا","كدة"],["دي","ديه"],["ده","دا","دة"],["انهارده","النهارده"],["حاجه","حاجة"],["sorry","سوري"],["right","رايت"],["really","ريلي"],["nice","نايس"],["exactly","اكزاكتلي"]]
KEY={w:i for i,g in enumerate(SAME) for w in [norm(x)[0] for x in g]}
NOISE={"laugh","noise","cough","breath","um","uh","hmm","mm","اممم","ااا","اا"}
def words(s): return [KEY.get(w,w) for w in norm(s)]
def kept(ref,heard):
    r=[w for w in words(ref) if w not in NOISE]; h=words(heard); return bool(r) and all(w in h for w in r)
def load(p): return [json.loads(l) for l in open(S+"/"+p)]
def alone(rows):
    U={u["utt_id"]:u["text"] for s in("dev","train") for u in csv.DictReader(open(f"{S}/dl/meta/{s}.csv")) if int(u["n_words"])<=2}; H={k:[] for k in U}
    for r in rows: H[os.path.basename(r["file"])[:-4]].append(r)
    return {k:dict(ref=U[k],heard=" ".join(r["text"] for r in H[k]),sure=all(r.get("isCertain",True) for r in H[k]),alone=True) for k in U}
def tracks(rows,pad=.35):
    by={}; O={}
    for r in rows: by.setdefault(r["file"],[]).append(r)
    for f in("tracks-dev","tracks-train"):
        for t in json.load(open(f"{S}/{f}.json")):
            for u in t["utts"]:
                if u["n"]>2: continue
                hit=[r for r in by.get(t["file"],[]) if r["end"]>u["start"] and r["start"]<u["end"]]; near=[v for v in t["utts"] if v["id"]!=u["id"] and any(v["end"]>r["start"] and v["start"]<r["end"] for r in hit)]
                i=t["utts"].index(u); O[u["id"]]=dict(ref=u["text"],heard=" ".join(r["text"] for r in hit),sure=all(r.get("isCertain",True) for r in hit),alone=not near,before=t["utts"][i-1]["text"] if i else "",after=t["utts"][i+1]["text"] if i+1<len(t["utts"]) else "",long=max([r["end"]-r["start"] for r in hit] or [0]))
    return O
