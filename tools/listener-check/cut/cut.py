from common import *
FR=512
def cut(pr,n,peak=.94,frames=4,plain=False):
    on,off=.5,.35; segs=[]; cur=None; quiet=None; i=0
    need=300*16//FR+1
    for i,p in enumerate(pr):
        if p>=on:
            if cur is None: cur=i
            quiet=None
        elif cur is not None and p<off:
            if quiet is None: quiet=i
            if i-quiet>=need: segs.append([cur,quiet]); cur=None; quiet=None
    if cur is not None: segs.append([cur,len(pr)])
    o=[]
    for a,b in segs:
        q=pr[a:b]
        if plain:
            if (b-a)*FR<=250*16: continue
        elif (b-a)*FR<=250*16 and (max(q)<peak or sum(x>=on for x in q)<frames): continue
        while (b-a)*FR>29*RATE:
            lim=a+29*RATE//FR; k=min(range(a+(lim-a)//2,lim),key=lambda j:sum(pr[max(a,j-3):j+4])); o.append([a*FR,k*FR]); a=k
        o.append([a*FR,min(n,b*FR)])
    pad=200*16
    for j,s in enumerate(o):
        nx=o[j+1][0] if j+1<len(o) else None
        if j==0: s[0]=max(0,s[0]-pad)
        if nx is None: s[1]=min(n,s[1]+pad)
        elif nx-s[1]<2*pad: h=(nx-s[1])//2; s[1]+=h; o[j+1][0]-=h
        else: s[1]+=pad; o[j+1][0]-=pad
    P=[]
    for s,e in o:
        if P and e-P[-1][0]<=30*RATE and (s-P[-1][1]<1.5*RATE or P[-1][1]-P[-1][0]<4*RATE and s-P[-1][1]<5*RATE): P[-1][1]=e
        else: P.append([s,e])
    return P if plain else [x for x in P if strong(pr[x[0]//FR:x[1]//FR+1],peak,frames)]
def strong(q,peak,frames): return max(q)>=peak and sum(x>=.5 for x in q)>=frames
