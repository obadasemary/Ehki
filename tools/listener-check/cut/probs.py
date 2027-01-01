import sys
from common import *
import transcribe_cpp as t
vad=t.Model(S+"/dl/rt/vad.gguf").vad_session(); O={}
for l in sys.argv[3:]:
    for p in open(f"{S}/list-{l}.txt").read().split(): O[p]=[round(x,4) for x in vad.run(f32(read(p))).probs]
json.dump(O,open(f"{S}/{sys.argv[2]}","w"))
