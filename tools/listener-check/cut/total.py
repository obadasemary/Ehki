import json,collections,os
S=os.environ["S"]+"/"
mark={tuple(k.split("/")):v for k,v in json.load(open(os.path.dirname(os.path.abspath(__file__))+"/marks.json")).items()}
rows=json.load(open(S+"scored.json")); N=collections.Counter(); W=[]
YN={"لأ","لا","اه","أه","آه","ايوة","yes","Yes."}
for w,n,k,v in rows:
    ok=v["ok"] or mark.get((w,n,k),False); g=["all","interviewer" if k[0]=="I" else "interviewee"]
    if v["ref"].strip() in YN: g.append("yes/no only")
    for x in g:
        N[w,n,x,"n"]+=1; N[w,n,x,"kept"]+=ok; N[w,n,x,"kept uncertain"]+=ok and not v["sure"]; N[w,n,x,"silent"]+=not v["heard"].strip(); N[w,n,x,"wrong"]+=(not ok) and bool(v["heard"].strip()); N[w,n,x,"wrong&certain"]+=(not ok) and bool(v["heard"].strip()) and v["sure"]
for w in("alone","tracks"):
    for x in("all","interviewee","interviewer","yes/no only"):
        for n in("plain","new"): c=lambda q:N[w,n,x,q]; print(w,x,n,f"{c('kept')}/{c('n')} = {100*c('kept')/c('n'):.1f}%","uncertain",c("kept uncertain"),"silent",c("silent"),"wrong",c("wrong"),"of them certain",c("wrong&certain"))
