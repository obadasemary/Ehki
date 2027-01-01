import sys
from common import *
import collections
split,out=sys.argv[2:4]
rec=collections.OrderedDict()
for a in csv.DictReader(open(f"{S}/dl/meta/{split}.csv")): rec.setdefault(a["recording"],[]).append(a)
r=random.Random(20270102); T=[]
for name,us in rec.items():
    o=array.array("h",(r.randint(-3,3) for _ in range(RATE))); last=None; tl=[]
    for u in sorted(us,key=lambda u:float(u["start"])):
        if last is not None:
            g=max(0,min(10,float(u["start"])-last)); o.extend(r.randint(-3,3) for _ in range(int(g*RATE)))
        a=read(f"{S}/wav/arzen/{u['utt_id']}.wav"); tl.append(dict(id=u["utt_id"],start=len(o)/RATE,end=(len(o)+len(a))/RATE,text=u["text"],n=int(u["n_words"]))); o+=a; last=float(u["end"])
    o.extend(r.randint(-3,3) for _ in range(RATE)); p=f"{S}/wav/{out}/{name}.wav"; write(p,o); T.append(dict(file=p,utts=tl,sec=len(o)/RATE))
json.dump(T,open(f"{S}/{out}.json","w"),ensure_ascii=False); print(len(T),sum(t["sec"] for t in T)/3600,sum(u["n"]<=2 for t in T for u in t["utts"]))
