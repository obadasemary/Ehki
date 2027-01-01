import sys
from align import *
A={}
for n,f in(("new","c-confirm-alone.jsonl"),("plain","b-alone.jsonl")):
    for k,v in alone(load(f)).items(): A[("alone",n,k)]=dict(v,ok=kept(v["ref"],v["heard"]))
for n,f in(("new","c-tracks.jsonl"),("plain","b-tracks.jsonl")):
    for k,v in tracks(load(f)).items(): A[("tracks",n,k)]=v
json.dump([[*k,v] for k,v in A.items()],open(S+"/scored.json","w"),ensure_ascii=False)
Q={}
for k,v in A.items():
    if not v["ok"] and v["heard"].strip(): Q.setdefault((k[0],v["ref"],v["heard"],v.get("before",""),v.get("after","")),[]).append(k)
q=sorted(Q); random.Random(20270102).shuffle(q); json.dump([[list(x),[list(k) for k in Q[x]]] for x in q],open(S+"/sheet.json","w"),ensure_ascii=False)
import collections; C=collections.Counter((k[0],k[1],"fixed table" if v["ok"] else "nothing heard" if not v["heard"].strip() else "to mark") for k,v in A.items())
for c in sorted(C.items()): print(*c)
print("to mark",len(q))
