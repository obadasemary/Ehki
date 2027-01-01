"""say_numbers.py <EhkiListener> <voice.gguf> <cohere.gguf> : does the listener write numbers as words or digits?
Majed, macOS's Arabic voice, reads numbers.json."""
import array, json, pathlib, struct, subprocess, sys, tempfile, wave

lines = json.load(open(pathlib.Path(__file__).with_name("numbers.json")))
ear = subprocess.Popen(sys.argv[1:4], stdin=subprocess.PIPE, stdout=subprocess.PIPE)

def ask(kind, sound=array.array("f")):
    ear.stdin.write(bytes([kind]) + struct.pack("<I", len(sound)) + sound.tobytes())
    ear.stdin.flush()
    status, size = struct.unpack("<iI", ear.stdout.read(8))
    text = ear.stdout.read(size).decode()
    assert status == 0, (status, text)
    return text

ask(5)
with tempfile.TemporaryDirectory() as folder:
    for line in lines:
        clip = f"{folder}/clip.wav"
        subprocess.run(["say", "-v", "Majed", "-o", clip, "--data-format=LEI16@16000", line["text"]], check=True)
        with wave.open(clip) as sound:
            samples = array.array("h", sound.readframes(sound.getnframes()))
        print(line["id"], "|", line["text"], "|", ask(2, array.array("f", (s / 32768 for s in samples))))
ear.terminate()
