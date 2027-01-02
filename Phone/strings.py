#!/usr/bin/python3
import json
import pathlib
import plistlib
import re
import subprocess
import sys

import project

HERE = pathlib.Path(__file__).resolve().parent
MAC = HERE.parent / "Resources"
LANGUAGES = ["ar", "de", "en", "es", "fr", "ja", "pt-BR", "tr", "zh-Hans"]
MICROPHONE = "Ehki listens only when you start it, to write what you say. Your voice stays on this device."
WORDS = re.compile(r'"((?:[^"\\]|\\.)*)"')
MAC_ONLY = re.compile(r"\bMacs?\b|الماك|System Settings|إعدادات النظام|\bDock\b|[⌘⌥⌃]")


def without_mac_parts(text):
    kept, hides = [], []
    for line in text.split("\n"):
        start = line.strip()
        if start.startswith("#if "):
            hides.append(start == "#if os(macOS)")
        elif start.startswith("#else") and hides:
            hides[-1] = False
        elif start.startswith("#endif") and hides:
            hides.pop()
        elif not any(hides):
            kept.append(line)
    return "\n".join(kept)


def folded(key):
    key = re.sub(r"\\\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)", "%@", key)
    return re.sub(r"%(?:\d+\$)?(?:lld|ld|d|@)", "%@", key).replace("\\n", "\n").replace('\\"', '"')


def sources(part):
    files = project.LOOK + (project.APP if part == "app" else [])
    yield from (project.MAC / f"{file}.swift" for file in files)
    for folder in ("App" if part == "app" else "Keyboard", "Shared"):
        yield from (file for file in sorted((HERE / folder).glob("*.swift")) if file.name not in ("Check.swift", "Demo.swift", "DemoCohere.swift"))


def used(part):
    return {folded(found.group(1)) for file in sources(part) for found in WORDS.finditer(without_mac_parts(file.read_text()))}


def read(path):
    return json.loads(subprocess.check_output(["/usr/bin/plutil", "-convert", "json", "-o", "-", str(path)])) if path.exists() else {}


def table(language, keys):
    mac = read(MAC / f"{language}.lproj" / "Localizable.strings")
    phone = read(HERE / "Strings" / f"{language}.strings")
    return {key: value for key, value in {**mac, **phone}.items() if folded(key) in keys}, phone


def plurals(language, keys):
    path = MAC / f"{language}.lproj" / "Localizable.stringsdict"
    return {key: value for key, value in plistlib.loads(path.read_bytes()).items() if folded(key) in keys} if path.exists() else {}


def problems():
    found, named = [], None
    keys = used("app") | used("keyboard")
    for language in LANGUAGES:
        words, phone = table(language, keys)
        named = named or set(phone)
        found += [f"{language}: not the same words as {LANGUAGES[0]}: {key}" for key in sorted(named ^ set(phone))]
        found += [f"{language}: never used: {key}" for key in sorted(phone) if folded(key) not in keys and key != MICROPHONE]
        found += [f"{language}: speaks of the Mac: {key}" for key, value in sorted(words.items()) if MAC_ONLY.search(value)]
        found += [f"{language}: another number of values: {key}" for key, value in phone.items() if value.count("%") != key.count("%")]
    return found


def write(part, out):
    keys = used(part)
    for language in LANGUAGES:
        folder = out / f"{language}.lproj"
        folder.mkdir(parents=True, exist_ok=True)
        words, phone = table(language, keys)
        (folder / "Localizable.strings").write_bytes(plistlib.dumps(words, fmt=plistlib.FMT_BINARY))
        (folder / "InfoPlist.strings").write_bytes(plistlib.dumps({"NSMicrophoneUsageDescription": phone[MICROPHONE]}, fmt=plistlib.FMT_BINARY))
        counted = plurals(language, keys)
        if counted:
            (folder / "Localizable.stringsdict").write_bytes(plistlib.dumps(counted))


if __name__ == "__main__":
    wrong = problems()
    if wrong:
        sys.exit("error: " + "\nerror: ".join(wrong))
    if len(sys.argv) == 3:
        write(sys.argv[1], pathlib.Path(sys.argv[2]))
