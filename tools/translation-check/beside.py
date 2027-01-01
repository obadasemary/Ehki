"""beside.py <name> <model.gguf> <lines.json> <out.json> <EhkiListener> <voice.gguf> <cohere.gguf> [--plain] [--low]
The translator alone, then with Cohere 2B loaded, then straight after Cohere hears a clip made by `say`. Two rounds, 12 lines."""
import array, json, os, pathlib, re, statistics, struct, subprocess, sys, tempfile, time, wave

name, model, lines, out, listener, voice, cohere = sys.argv[1:8]
flags = [a for a in sys.argv if a in ("--plain", "--low")]
sys.argv = ["", name, model, lines, out] + flags
import run

lines = [l for l in json.load(open(lines)) if l["kind"] == "spoken"][:12]
with tempfile.TemporaryDirectory() as folder:
    clip = f"{folder}/clip.wav"
    subprocess.run(["say", "-o", clip, "--data-format=LEI16@16000", "We moved the meeting to Thursday because the build failed again, and I still have to review the last two pull requests before the release goes out."], check=True)
    with wave.open(clip) as sound:
        samples = array.array("h", sound.readframes(sound.getnframes()))
floats = array.array("f", (s / 32768 for s in samples))

class Cohere:
    def __init__(self):
        self.process = subprocess.Popen([listener, voice, cohere], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    def ask(self, kind, sound=array.array("f")):
        start = time.perf_counter()
        self.process.stdin.write(bytes([kind]) + struct.pack("<I", len(sound)) + sound.tobytes()); self.process.stdin.flush()
        status, size = struct.unpack("<iI", self.process.stdout.read(8))
        text = self.process.stdout.read(size).decode()
        assert status == 0, status
        return time.perf_counter() - start, text

middle = statistics.median
def translate(server):
    return [server.ask(l["text"]) for l in lines]
def show(answers):
    return {"first": round(middle(a["first"] for a in answers), 2), "last": round(middle(a["last"] for a in answers), 2), "slowest": round(max(a["last"] for a in answers), 2)}

result = {"name": name, "clip_s": round(len(floats) / 16000, 1), "busy": [os.getloadavg()[0]]}
ear = Cohere(); ear.ask(5); ear.ask(2, floats)
result["cohere_alone"] = round(middle(ear.ask(2, floats)[0] for _ in range(6)), 2)
ear.process.terminate(); ear.process.wait()
with run.Server(model, out + ".log") as server:
    translate(server)
    result["translator_alone"] = show(translate(server) + translate(server))
    ear = Cohere(); result["cohere_load"] = round(ear.ask(5)[0], 2); ear.ask(2, floats)
    result["beside_idle_cohere"] = show(translate(server) + translate(server))
    heard, answers = [], []
    for _ in range(2):
        for line in lines:
            heard.append(ear.ask(2, floats)[0]); answers.append(server.ask(line["text"]))
    result["straight_after_listening"] = show(answers)
    result["cohere_beside_translator"] = round(middle(heard), 2)
    result["memory"] = {"translator": server.footprint(), "cohere": run.footprint(ear.process.pid)}
    ear.process.terminate(); ear.process.wait()
result["busy"].append(os.getloadavg()[0])
json.dump(result, open(out, "w"), indent=1)
print(json.dumps(result))
