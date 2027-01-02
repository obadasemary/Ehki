# /// script
# dependencies = ["numpy", "scipy"]
# ///
import csv, json, subprocess, sys, warnings
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, resample_poly, sosfilt

warnings.filterwarnings("ignore")
fleurs, out, chosen = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
RATE = 48_000
LENGTH = 100
TUNING = {
    "no-leak": dict(level=None),
    "quiet": dict(level=-20),
    "medium": dict(level=-10),
    "equal": dict(level=0),
    "loud": dict(level=6),
    "echoey-room": dict(level=0, decay=0.7),
    "late-400ms": dict(level=0, delay=0.4),
    "delay-jump": dict(level=0, later=dict(delay=0.24, seed=77)),
    "moved-laptop": dict(level=0, later=dict(seed=78)),
    "clock-drift": dict(level=0, drift=150),
    "worn-speaker": dict(level=0, clip=4.0),
    "all-at-once": dict(level=3, decay=0.5, clip=2.5, drift=-80, later=dict(delay=0.2, seed=79)),
}
UNSEEN = {
    "no-leak": dict(level=None),
    "equal": dict(level=0),
    "loud": dict(level=6),
    "very-loud": dict(level=12),
    "late-250ms": dict(level=0, delay=0.25),
    "delay-jump": dict(level=0, delay=0.2, later=dict(delay=0.06, seed=177)),
    "clock-drift": dict(level=0, drift=-200),
    "worn-speaker": dict(level=3, clip=5.0),
    "long-echo": dict(level=0, decay=1.0),
    "volume-changes": dict(level=3, volume=True),
    "walking": dict(level=0, walks=True),
    "noisy-room": dict(level=0, noise=-46),
}
MEASURED = {
    "small-room": dict(level=3, measured="RVB2014_type1_rir_smallroom1_near_angla"),
    "medium-room": dict(level=3, measured="RVB2014_type1_rir_mediumroom1_near_angla"),
    "large-room": dict(level=3, measured="RVB2014_type1_rir_largeroom1_near_angla"),
    "medium-room-far": dict(level=0, measured="RVB2014_type1_rir_mediumroom2_far_angla"),
    "japanese-room": dict(level=3, measured="RWCP_type1_rir_cirline_jr1_imp080"),
    "echo-room": dict(level=3, measured="RWCP_type1_rir_cirline_e2b_imp090"),
}
SCENES, FIRST = {"tuning": (TUNING, 0), "unseen": (UNSEEN, 500), "measured": (MEASURED, 900)}[chosen]
ENGLISH_THEIRS = [
    "Good morning everyone, let us start with the numbers from last week.", "The new version goes out on Thursday if the tests are green.",
    "I think we should move the design review to Monday afternoon.", "Please send me the list of customers who asked for a refund.",
    "The server was slow yesterday because the backup ran twice.", "We still need one more person for the support team.",
    "Can somebody check why the payment page is blank on old phones?", "The contract is ready and the lawyer signed it this morning.",
]
ENGLISH_MINE = [
    "I finished the login screen and it is waiting for a review.", "My plan for today is to fix the search box and write two tests.",
    "I will call the supplier after lunch and ask about the price.", "There is a problem with the camera on the small tablet.",
    "I prefer the blue button because it is easier to see.", "Give me until Wednesday and I will have an answer.",
]
ARABIC_MINE = [
    "أنا خلصت الجزء بتاعي امبارح وهبعته النهارده بالليل", "محتاج يومين كمان عشان أظبط مشكلة الصور", "هكلم العميل بكرة الصبح وأقولكم على الرد",
    "الاجتماع اللي فات كان طويل قوي ومحدش كتب حاجة", "المكتب الجديد قريب من محطة المترو", "نسيت أقول إن الفاتورة لسه ما اتدفعتش",
]
REPLIES = [("Majed", "تمام"), ("Majed", "أيوه"), ("Samantha", "Okay."), ("Samantha", "Yes, sure."), ("Majed", "ماشي يا جماعة"), ("Samantha", "No, not yet.")]
REPEATS = ["The meeting is on Tuesday at four thirty.", "We need twelve chairs and three tables."]


def load(path):
    rate, sound = wavfile.read(path)
    sound = sound.astype(np.float64) / (32768 if sound.dtype == np.int16 else 1)
    sound = resample_poly(sound, RATE, rate)
    heard = np.flatnonzero(np.abs(sound) > 0.02 * np.abs(sound).max())
    sound = sound[max(0, heard[0] - 2400):heard[-1] + 4800]
    return sound * 0.05 / np.sqrt(np.mean(sound**2))


def said(voice, text):
    path = fleurs.parent / "voices" / f"{voice}-{abs(hash_text(text))}.wav"
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["say", "-v", voice, "-o", path, "--data-format=LEI16@22050", text], check=True)
    return load(path)


def hash_text(text):
    return sum((place + 1) * ord(letter) for place, letter in enumerate(text))


def readings():
    found = {}
    for row in csv.reader(open(fleurs / "dev.tsv", encoding="utf8"), delimiter="\t", quoting=csv.QUOTE_NONE):
        if 50_000 < int(row[5]) < 130_000:
            found.setdefault(row[0], fleurs / "dev" / row[1])
    return [path for _, path in sorted(found.items())]


def room(seed, delay, decay, measured=None):
    if measured:
        rate, heard = wavfile.read(out / "rooms" / f"{measured}.wav")
        heard = resample_poly((heard if heard.ndim == 1 else heard[:, 0]).astype(np.float64), RATE, rate)
        heard = heard[max(0, int(np.argmax(np.abs(heard))) - 48):]
        return np.concatenate([np.zeros(int(delay * RATE)), heard / np.abs(heard).max()])
    random = np.random.default_rng(seed)
    count = int((decay + 0.05) * RATE)
    time = np.arange(count) / RATE
    tail = random.standard_normal(count) * 10 ** (-3 * time / decay) * 0.03
    tail[: int(0.002 * RATE)] = 0
    tail[0] = 1
    for _ in range(12):
        place = int(random.uniform(0.001, 0.04) * RATE)
        tail[place] += random.choice([-1, 1]) * random.uniform(0.1, 0.5) * np.exp(-place / RATE / 0.03)
    return np.concatenate([np.zeros(int(delay * RATE)), tail])


def speaker(sound, clip):
    sound = sosfilt(butter(2, [180, 7_500], "bandpass", fs=RATE, output="sos"), sound)
    drive = clip / (np.abs(sound).max() + 1e-9)
    return np.tanh(sound * drive + 0.15 * (sound * drive) ** 2) / drive


def script(number):
    random = np.random.default_rng(1_000 + number)
    arabic = readings()
    half = len(arabic) // 2
    theirs = [load(arabic[place]) for place in random.permutation(half)[:6]] + [said("Daniel", ENGLISH_THEIRS[place]) for place in random.permutation(8)[:5]]
    mine = [load(arabic[half + place]) for place in random.permutation(len(arabic) - half)[:3]]
    mine += [said("Samantha", ENGLISH_MINE[place]) for place in random.permutation(6)[:3]] + [said("Majed", ARABIC_MINE[place]) for place in random.permutation(6)[:3]]
    replies = [REPLIES[place] for place in random.permutation(len(REPLIES))]
    theirs, mine = [theirs[i] for i in random.permutation(len(theirs))], [mine[i] for i in random.permutation(len(mine))]
    me, others, notes = np.zeros(LENGTH * RATE), np.zeros(LENGTH * RATE), []

    def put(track, sound, at, kind, text=""):
        first = int(at * RATE)
        sound = sound[: len(track) - first]
        if len(sound) < RATE // 4:
            return at
        track[first:first + len(sound)] += sound
        notes.append(dict(track="me" if track is me else "others", start=at, end=at + len(sound) / RATE, kind=kind, text=text))
        return at + len(sound) / RATE

    at = 1.0
    turn = 0
    while at < LENGTH - 8 and (theirs or mine):
        step = turn % 6
        turn += 1
        if step in (0, 2) and theirs:
            sound = theirs.pop()
            end = put(others, sound, at, "turn")
            if replies and len(sound) > 3 * RATE:
                voice, text = replies.pop()
                put(me, said(voice, text), at + len(sound) / RATE * 0.55, "reply", text)
            at = end + 0.6
        elif step in (1, 4) and mine:
            at = put(me, mine.pop(), at, "turn") + 0.6
        elif step == 3 and theirs and mine:
            first, second = theirs.pop(), mine.pop()
            at = max(put(others, first, at, "both"), put(me, second, at + 0.7, "both")) + 0.6
        elif step == 5:
            text = REPEATS[(number + turn) % 2]
            at = put(others, said("Daniel", text), at, "turn") + 0.35
            at = put(me, said("Samantha", text), at, "repeat", text) + 0.6
    return me, others, notes


def save(path, sound):
    wavfile.write(path, RATE, np.clip(sound, -1, 1).astype(np.float32))


for number, (name, scene) in enumerate(SCENES.items(), FIRST):
    folder = out / "scenes" / name
    folder.mkdir(parents=True, exist_ok=True)
    me, others, notes = script(number)
    random = np.random.default_rng(number)
    noise = random.standard_normal(len(me)) * 10 ** (scene.get("noise", -66) / 20)
    echo = np.zeros(len(me))
    if scene["level"] is not None:
        played = speaker(others, scene.get("clip", 1.2))
        first = dict(seed=number, delay=scene.get("delay", 0.09), decay=scene.get("decay", 0.3), measured=scene.get("measured"))
        parts = [fftconvolve(played, room(**part))[: len(me)] for part in (first, first | scene.get("later", {}))]
        middle = len(me) // 2
        echo = np.concatenate([parts[0][:middle], parts[1][middle:]])
        if scene.get("walks"):
            ends = [fftconvolve(played, room(**first | dict(seed=number + place, delay=0.09 + place * 0.0004)))[: len(me)] for place in range(9)]
            path = np.arange(len(me)) / len(me) * (len(ends) - 1)
            echo = sum(end * np.maximum(0, 1 - np.abs(path - place)) for place, end in enumerate(ends))
        if scene.get("volume"):
            echo *= np.interp(np.arange(len(me)) / RATE, [0, 20, 20.3, 45, 45.3, 70, 70.3, LENGTH], [1, 1, 0.35, 0.35, 1.4, 1.4, 0.7, 0.7])
        talking = np.zeros(len(me), bool)
        for note in notes:
            if note["track"] == "others":
                talking[int(note["start"] * RATE):int(note["end"] * RATE)] = True
        echo *= 0.05 * 10 ** (scene["level"] / 20) / np.sqrt(np.mean(echo[talking] ** 2))
    drift = scene.get("drift", 0)
    def clocked(sound):
        if not drift:
            return sound
        return np.interp(np.arange(len(sound)) / (1 + drift / 1e6), np.arange(len(sound)), sound)
    save(folder / "me.wav", clocked(me + echo + noise))
    save(folder / "own.wav", clocked(me + noise))
    save(folder / "others.wav", others)
    delay = min(part.get("delay", 0.09) for part in (scene, scene.get("later", {}))) if scene.get("later") else scene.get("delay", 0.09)
    (folder / "scene.json").write_text(json.dumps(dict(name=name, drift=drift, delay=round(delay * 16_000), notes=notes), indent=1))
    print(name, len(notes), "parts", round(max(note["end"] for note in notes)), "s")
