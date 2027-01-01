import sys
from common import *; from cut import cut
import transcribe_cpp as t
which=sys.argv[2]; P=json.load(open(S+"/"+sys.argv[3])); out=open(S+"/"+sys.argv[4],"w")
T={x["file"]:[u for u in x["utts"] if u["n"]<=2] for f in("tracks-dev","tracks-train") for x in json.load(open(f"{S}/{f}.json"))} if which=="tracks" else None
m=t.Model(os.environ["MODEL"]).session(); n=0
for p,v in P.items():
    if which not in p: continue
    a=read(p)
    for s,e in cut(v,len(a),plain=True):
        if T is not None and not any(e/RATE>u["start"] and s/RATE<u["end"] for u in T[p]): continue
        try: r=m.run(f32(a[s:e]))
        except t.OutputTruncated as x: r=x.partial_result
        n+=1; out.write(json.dumps(dict(file=p,start=s/RATE,end=e/RATE,text=r.text,words=[(w.text,s/RATE+w.t0_ms/1000,s/RATE+w.t1_ms/1000) for w in r.words]),ensure_ascii=False)+"\n"); out.flush()
print(n)
