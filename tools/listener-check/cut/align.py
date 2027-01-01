from score import *
def align(ref,hyp):
    n,m=len(ref),len(hyp); D=[[0]*(m+1) for _ in range(n+1)]
    for i in range(n+1): D[i][0]=i
    for j in range(m+1): D[0][j]=j
    for i in range(1,n+1):
        for j in range(1,m+1): D[i][j]=min(D[i-1][j-1]+(0 if ref[i-1]==hyp[j-1] else 1.2),D[i-1][j]+1,D[i][j-1]+1)
    i,j=n,m; M={}; at={}
    while i or j:
        if i and j and abs(D[i][j]-D[i-1][j-1]-(0 if ref[i-1]==hyp[j-1] else 1.2))<1e-6: i-=1;j-=1; M[i]=ref[i]==hyp[j]; at[i]=j
        elif i and abs(D[i][j]-D[i-1][j]-1)<1e-6: i-=1; M[i]=False; at[i]=j
        else: j-=1
    return M,at
def tracks(rows):
    by={}; O={}
    for r in rows: by.setdefault(r["file"],[]).append(r)
    for f in("tracks-dev","tracks-train"):
        for t in json.load(open(f"{S}/{f}.json")):
            R=by.get(t["file"],[]); best={}
            for r in R:
                us=[u for u in t["utts"] if min(u["end"],r["end"])-max(u["start"],r["start"])>.1]; ref=[];own=[]
                for k,u in enumerate(us):
                    w=[x for x in words(u["text"]) if x not in NOISE]; ref+=w; own+=[k]*len(w)
                raw=r["text"].split(); hw=[(x,i) for i,q in enumerate(raw) for x in words(q)]
                if not ref: continue
                M,at=align(ref,[x for x,_ in hw])
                for k,u in enumerate(us):
                    if u["n"]>2: continue
                    ix=[i for i,o in enumerate(own) if o==k]; ok=bool(ix) and all(M[i] for i in ix)
                    c=hw[min(at[ix[0]],len(hw)-1)][1] if ix and hw else 0; e=dict(ok=ok,ref=u["text"],sure=r.get("isCertain",True),alone=len(us)==1,before=us[k-1]["text"][-60:] if k else "",after=us[k+1]["text"][:60] if k+1<len(us) else "",heard=" ".join(raw) if len(us)==1 else " ".join(raw[max(0,c-9):c+10]))
                    if u["id"] not in best or ok>best[u["id"]]["ok"]: best[u["id"]]=e
            for u in t["utts"]:
                if u["n"]<=2: O[u["id"]]=best.get(u["id"],dict(ok=False,ref=u["text"],sure=True,alone=True,before="",after="",heard=""))
    return O
