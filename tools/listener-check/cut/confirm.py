import sys
from common import *
import subprocess,math,io,zipfile,collections
from concurrent.futures import ThreadPoolExecutor as T
import pyarrow.parquet as pq
SEED=20270102; rng=random.Random(SEED); M=S+"/dl/meta/"
hush=list(csv.DictReader(open(M+"hush.csv")))
used={re.search(r"/(?:s|sounds)/(\d+)",h["source_url"]+h["download_url"])[1] for h in hush if re.search(r"/(?:s|sounds)/(\d+)",h["source_url"]+h["download_url"])}
words=lambda s:re.sub(r"[^a-z]"," ",s.lower()).split()
authors={" ".join(words(h["author"])) for h in hush}; blob=" | ".join(" ".join(words(h["author"]+" "+h["source_title"]+" "+h["source_url"])) for h in hush)
def conv(data):
    r=subprocess.run(["ffmpeg","-v","error","-i","-","-f","s16le","-ac","1","-ar","16000","-"],input=data,capture_output=True,check=True); a=array.array("h"); a.frombytes(r.stdout); return a
rows=list(csv.DictReader(open(M+"esc50.csv"))); VOICE={"crying_baby","laughing","coughing","sneezing","breathing","snoring"}; ALL={"keyboard_typing","mouse_click"}
by=collections.defaultdict(list)
for r in rows:
    if r["src_file"] not in used: by[r["category"]].append(r)
pick=[]
for c in sorted(by): pick+=by[c] if c in ALL else rng.sample(sorted(by[c],key=lambda r:r["filename"]),10)
want={r["filename"]:r["category"] for r in pick}; items=[]
for f in("0","1"):
    for b in pq.ParquetFile(f"{S}/dl/esc/{f}.parquet").iter_batches(64):
        for r in b.to_pylist():
            if r["filename"] in want:
                c=want[r["filename"]]; p=f"{S}/wav/confirm-{'voice' if c in VOICE else 'quiet'}/esc-{c}-{r['filename']}"; write(p,conv(r["audio"]["bytes"])); items.append((c,p))
print("esc",len(items),"of",len(want),"excluded by id",len(rows)-sum(map(len,by.values())))

B="https://huggingface.co/datasets/livekit/musan-music/resolve/8cec1d8c957de7899af008b6cf9169d5e6953fc1/data/"
files=[f"test-0000{i}.parquet" for i in range(3)]+[f"other-0000{i}.parquet" for i in range(8)]
mus=[]; out=collections.Counter(); got=[]
def grab(f):
    p=f"{S}/dl/musan/{f}"
    if not os.path.exists(p): subprocess.run(["curl","-fsSL","--retry","5","-o",p+".part",B+f],check=True); os.rename(p+".part",p)
    return p
with T(3) as e: list(e.map(grab,files[:3]))
for f in files:
    if len(mus)>=100: break
    p=grab(f); got.append(f)
    for r in pq.read_table(p,columns=["name","vocals","artist"]).to_pylist():
        if str(r["vocals"]) not in("N","False"): continue
        a=" ".join(words((r["artist"] or "").replace("_"," ")))
        if a and a in blob: out[a]+=1; continue
        mus.append((r["name"],p))
print("musan shards",got,"eligible",len(mus),"left out artists",dict(out))
mus=rng.sample(sorted(mus),100); at={m:rng.random() for m,_ in mus}
for p in {p for _,p in mus}:
    for b in pq.ParquetFile(p).iter_batches(4):
        for r in b.to_pylist():
            if r["name"] in at and (r["name"],p) in mus:
                with wave.open(io.BytesIO(r["audio"]["bytes"])) as w:
                    assert w.getframerate()==RATE; n=w.getnframes(); w.setpos(int(at[r["name"]]*max(0,n-30*RATE))); a=array.array("h"); a.frombytes(w.readframes(30*RATE))
                write(f"{S}/wav/confirm-quiet/{r['name']}.wav",a)
import glob; print("music",len(glob.glob(S+"/wav/confirm-quiet/music-*")))
for i in range(60):
    n=30*RATE; k=i%3; db=rng.uniform(-75,-40); g=32768*10**(db/20); a=array.array("h")
    if k==0: a=array.array("h",bytes(2*n)) if i<15 else array.array("h",(rng.randint(-2,2) for _ in range(n)))
    elif k==1:
        y=0; col=rng.choice([0,.9,.98])
        for _ in range(n): y=col*y+rng.gauss(0,1)*(1-col*col)**.5; a.append(max(-32768,min(32767,int(y*g))))
    else:
        f=rng.choice([50,60]); a=array.array("h",(int(g*(math.sin(2*math.pi*f*j/RATE)+.4*math.sin(4*math.pi*f*j/RATE)+.2*math.sin(6*math.pi*f*j/RATE))+rng.gauss(0,2)) for j in range(n)))
    write(f"{S}/wav/confirm-quiet/made-{['silence','hiss','hum'][k]}-{i:02d}.wav",a)
for s in("dev","train"):
    z=zipfile.ZipFile(f"{S}/dl/arzen/{s}.zip"); names={os.path.basename(n):n for n in z.namelist()}; U=list(csv.DictReader(open(f"{M}{s}.csv")))
    def one(d): write(d[0],conv(d[1]))
    with T(10) as e:
        for k in range(0,len(U),400): list(e.map(one,[(f"{S}/wav/arzen/{u['utt_id']}.wav",z.read(names[u["utt_id"]+".flac"])) for u in U[k:k+400]]))
    for u in U:
        if int(u["n_words"])<=2:
            q=lambda:array.array("h",(rng.randint(-3,3) for _ in range(5*RATE))); write(f"{S}/wav/confirm-alone/{u['utt_id']}.wav",q()+read(f"{S}/wav/arzen/{u['utt_id']}.wav")+q())
    print(s,len(U))
