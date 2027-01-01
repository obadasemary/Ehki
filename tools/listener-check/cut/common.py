import array,csv,json,os,random,re,sys,wave
S=os.environ["S"]; RATE=16000
def read(p):
    with wave.open(p) as w:
        assert w.getframerate()==RATE and w.getnchannels()==1
        a=array.array("h"); a.frombytes(w.readframes(w.getnframes())); return a
def write(p,a):
    os.makedirs(os.path.dirname(p),exist_ok=True)
    with wave.open(p,"wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(a.tobytes())
def f32(a): return array.array("f",(v/32768 for v in a))
