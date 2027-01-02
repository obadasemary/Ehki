#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
OUT="$PWD/build/clips"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
number=10
while IFS='|' read -r voice text; do
  say -v "$voice" -o "$TMP/$number.wav" --file-format=WAVE --data-format=LEI16@16000 "$text" </dev/null
  printf '%s' "$text" > "$TMP/$number.txt"
  number=$((number + 1))
done <<'T'
Majed|ابعتلي ال report على ال email لو سمحت.
Majed|عايز أعمل meeting بكرة الصبح مع ال team كله.
Majed|الشغل النهارده كان كتير أوي بس خلصنا نص ال project.
Samantha|Please send me the final version before Thursday.
Majed|أنا نزلت ال app الجديد على التليفون ولسه بجربه.
Majed|ممكن تبعت ال link بتاع ال document على واتساب؟
Majed|هنتقابل الساعة سبعة قدام المحطة وبعدين نروح ناكل.
Samantha|The budget is twelve thousand pounds for this month.
Majed|ال deadline يوم الخميس، فلازم نخلص ال design قبلها بيومين.
Majed|مش فاهم ليه ال server وقع امبارح بالليل، محتاجين نشوف ال logs.
Majed|قولي رأيك في الفكرة دي، ولو عجبتك نبدأ على طول.
Majed|أول حاجة نراجع ال code وبعدين نعمل test على ال staging.
Samantha|We can talk about the details after lunch.
Majed|كلمت الدكتور وقالي آجي يوم الأحد الساعة أربعة العصر.
Majed|ال battery بتخلص بسرعة جدا، شكلي محتاج أغير التليفون.
Majed|اشتريت عيش ولبن وجبنة، وناقص بس شوية خضار.
Majed|حط الملفات كلها في ال folder المشترك وابعتلي ال password.
Majed|الجو حر أوي النهارده، خلينا نأجل المشوار لبكرة.
T
python3 -I - "$TMP" "$OUT" <<'P'
import glob, json, sys, wave
parts = []
for path in sorted(glob.glob(sys.argv[1] + "/*.wav")):
    with wave.open(path) as sound:
        parts.append((sound.readframes(sound.getnframes()), open(path[:-3] + "txt", encoding="utf-8").read()))
words = {}
for seconds, start in ((5, 1), (10, 2), (30, 5), (60, 0)):
    sound, said = b"", []
    for frames, text in parts[start:] + parts[:start]:
        if len(sound) + len(frames) <= seconds * 32000:
            sound += frames + bytes(6400)
            said.append(text)
    sound = (sound + bytes(seconds * 32000))[: seconds * 32000]
    with wave.open(f"{sys.argv[2]}/s{seconds}.wav", "wb") as output:
        output.setparams((1, 2, 16000, 0, "NONE", ""))
        output.writeframes(sound)
    words[f"s{seconds}"] = " ".join(said)
json.dump(words, open(sys.argv[2] + "/said.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print({name: len(text.split()) for name, text in words.items()})
P
