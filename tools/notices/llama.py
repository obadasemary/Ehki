import json
import re
import sys
from pathlib import Path

work, tag, out = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
llama = work / "llama"
chat = llama / "ui/apps/chat"
packages = chat / "node_modules"


def read(path):
    return Path(path).read_text(encoding="utf-8").strip()


def comment(path, first, last):
    text = read(path)
    start = text.index(first)
    return "\n".join(re.sub(r"^// ?", "", line) for line in text[start:text.index(last, start) + len(last)].splitlines())


def write(name, intro, parts):
    groups = {}
    for title, text in parts:
        groups.setdefault(text, []).append(title)
    body = [f"{tag}\n\n{intro}"]
    for text, titles in groups.items():
        body.append("=" * 72 + "\n" + "\n".join(sorted(titles)) + "\n" + "=" * 72 + "\n\n" + text)
    (out / name).write_text("\n\n".join(body) + "\n", encoding="utf-8")
    print(name, len(parts), "parts")


vendor = llama / "vendor"
write("llama.cpp parts.txt", "Work by others inside the llama.cpp files that Ehki carries.", [
    ("BoringSSL", read(work / "boringssl")),
    ("cpp-httplib", read(vendor / "cpp-httplib/LICENSE")),
    ("JSON for Modern C++", read(llama / "licenses/LICENSE-jsonhpp")),
    ("Wuffs", read(vendor / "wuffs/LICENSE")),
    ("xxHash", read(vendor / "hash/xxhash/LICENSE")),
    ("rotate-bits.h", read(vendor / "hash/rotate-bits/LICENSE.md")),
    ("sha256, by Igor Pavlov", read(vendor / "hash/sha256/LICENSE")),
    ("sha1, by Steve Reid", "100% Public Domain"),
    ("miniaudio", read(vendor / "miniaudio/miniaudio.h")[-2800:].split("/*\n", 1)[1].rsplit("*/", 1)[0].strip()),
    ("subprocess.h", read(vendor / "sheredom/subprocess.h").split("/*", 2)[2].split("*/", 1)[0].strip()),
    ("base64.hpp", read(llama / "common/base64.hpp").split("/*", 1)[1].split("*/", 1)[0].strip()),
])

write("ggml parts.txt", "Work by others inside ggml, which both llama.cpp and transcribe.cpp carry.", [
    ("YaRN, by Jeffrey Quesnelle and Bowen Peng", read(work / "yarn")),
    ("tinyBLAS, by the Mozilla Foundation", comment(llama / "ggml/src/ggml-cpu/llamafile/sgemm.cpp", "// Copyright 2024 Mozilla", "// SOFTWARE.")),
    ("Arm Optimized Routines", read(work / "arm").split("Apache License", 1)[0].rsplit("\n\n", 1)[0].strip()),
])

found = {}
for line in (work / "modules").read_text().splitlines():
    at = line.rfind("node_modules/")
    if at < 0:
        continue
    name = re.match(r"(@[^/]+/)?[^/\s?]+", line[at + 13:]).group(0)
    found[Path(line[:at + 13].lstrip("\0")) / name] = name
for name in ("pdfjs-dist", "tailwindcss", "@tailwindcss/typography", "@tailwindcss/forms"):
    found[packages / name] = name

parts = []
for folder, name in found.items():
    about = json.loads(read(folder / "package.json"))
    title = f"{about['name']} {about['version']}"
    if name == "@ggml-org/llama-brand":
        parts += [
            (title + ", fonts", read(folder / "fonts/OFL.txt")),
            (title + ", style sheets", read(folder / "css/LICENSE")),
            (title + ", logos, from https://github.com/ggml-org/llama-brand", read(folder / "BRAND-USAGE.md") + "\n\n" + read(folder / "LICENSE")),
        ]
        continue
    texts = sorted(path for path in folder.iterdir() if re.match(r"(?i)(licen[sc]e|notice)", path.name) and not path.name.endswith("MPL"))
    if texts:
        parts.append((title, "\n\n".join(read(path) for path in texts)))
    elif name in ("rehype-katex", "remark-math"):
        parts.append((title, read(work / "remark-math")))
    else:
        sys.exit(f"No licence text for {title}")
for text in sorted((chat / "src/lib/vendors").glob("*/LICEN*")):
    parts.append((text.parent.name, read(text)))
write(
    "llama.cpp web page.txt",
    "llama-server carries a web page. Ehki turns it off and never shows it, but it is inside the file. These are its parts.",
    sorted(set(parts)),
)
