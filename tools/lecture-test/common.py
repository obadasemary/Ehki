import array, ctypes, json, os, re, struct, subprocess, sys, unicodedata, wave

RATE = 16000
FRAME = 512
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.path.join(ROOT, ".work", "lectures")
sys.path.insert(0, os.path.join(ROOT, "tools", "listener-check", "cut"))


def read(path, start=0.0, end=None):
    with wave.open(path) as file:
        assert file.getframerate() == RATE and file.getnchannels() == 1
        first = int(start * RATE)
        last = file.getnframes() if end is None else min(file.getnframes(), int(end * RATE))
        file.setpos(first)
        samples = array.array("h")
        samples.frombytes(file.readframes(last - first))
        return samples


def write(path, samples):
    with wave.open(path, "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(samples.tobytes())


def lines(path):
    return [json.loads(line) for line in open(path)]


class Helper:
    kinds = {"voice": 1, "auto": 2, "ar": 3, "en": 4, "prepare": 5}

    def __init__(self, program, voice, speech):
        self.process = subprocess.Popen([program, voice, speech], stdin=subprocess.PIPE, stdout=subprocess.PIPE)

    def ask(self, kind, samples):
        floats = array.array("f", (value / 32768 for value in samples))
        self.process.stdin.write(struct.pack("<BI", self.kinds[kind], len(floats)) + floats.tobytes())
        self.process.stdin.flush()
        status, size = struct.unpack("<II", self.process.stdout.read(8))
        return status, self.process.stdout.read(size)

    def voice(self, samples):
        status, data = self.ask("voice", samples)
        assert status == 0, status
        return list(array.array("f", data))

    def hear(self, samples, language="auto"):
        status, data = self.ask(language, samples)
        return data.decode("utf-8", "replace"), status

    def close(self):
        self.process.stdin.close()
        self.process.wait()


class Usage(ctypes.Structure):
    _fields_ = [("uuid", ctypes.c_uint8 * 16)] + [(name, ctypes.c_uint64) for name in (
        "user", "system", "package_wakeups", "interrupt_wakeups", "pageins", "wired", "resident", "footprint", "started", "exited")]


libproc = ctypes.CDLL("/usr/lib/libproc.dylib")


def memory(pid):
    usage = Usage()
    if libproc.proc_pid_rusage(pid, 0, ctypes.byref(usage)):
        return None
    return {"footprint": usage.footprint / 1e6, "resident": usage.resident / 1e6, "cpu": usage.user + usage.system}


def is_arabic(word):
    return any("\u0600" <= letter <= "\u06ff" for letter in word)


def is_latin(word):
    return any("a" <= letter <= "z" for letter in word.lower())


def plain(text):
    text = unicodedata.normalize("NFKC", text.lower())
    text = re.sub("[إأآٱ]", "ا", text).replace("ى", "ي").replace("ة", "ه").replace("ؤ", "و").replace("ئ", "ي")
    text = re.sub("[\u064b-\u0652\u0640]", "", text)
    return re.sub(r"[^\w\s']|_", " ", text).replace("'", "").split()


def clock(seconds):
    return f"{int(seconds) // 3600}:{int(seconds) % 3600 // 60:02d}:{int(seconds) % 60:02d}"
