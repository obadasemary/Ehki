"""run.py <name> <model.gguf> <lines.json> <out.json> [--plain] [--low] : translate every line with Ehki's llama-server and Ehki's flags.
--plain uses Hy-MT3's published sentence, --low is Jais 3's way to turn thinking off."""
import json, os, re, statistics, subprocess, sys, time, urllib.request, pathlib, socket

here = pathlib.Path(__file__).resolve()
repo = here.parents[2]
program = os.environ.get("LLAMA_SERVER", str(repo / "Vendor/llama/llama-server"))
swift = (repo / "Sources/EhkiTranslation/TranslationRequest.swift").read_text()
ours = re.search(r'static let instructions = """\n(.*?)\n    """', swift, re.S)[1]
ours = re.sub(r"\\\n\s*", "", "\n".join(l.removeprefix("    ") for l in ours.split("\n")))
ours = ours.replace(r"\(opening)", "<dictation>").replace(r"\(closing)", "</dictation>")
plain = "Translate the following text into English. Note that you should only output the translated result without any additional explanation:\n\n"

def messages(text):
    if "--plain" in sys.argv:
        return [{"role": "user", "content": plain + text}]
    return [{"role": "system", "content": ours}, {"role": "user", "content": f"<dictation>{text}</dictation>"}]

def footprint(pid):
    text = subprocess.run(["footprint", str(pid)], capture_output=True, text=True).stdout
    rss = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True).stdout
    found = re.search(r"Footprint: ([\d.]+ \w+)", text)
    return {"footprint": found and found[1], "rss_gb": round(int(rss) * 1024 / 1e9, 2)}

class Server:
    def __init__(self, model, log):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
        self.url = f"http://127.0.0.1:{port}"
        start = time.perf_counter()
        log = open(log, "w")
        self.process = subprocess.Popen([program, "--host", "127.0.0.1", "--port", str(port), "--offline", "--no-ui", "-m", model, "-ngl", "99",
                                         "-c", "4096", "--parallel", "1", "--cache-ram", "0", "--jinja"], stdout=log, stderr=log)
        while True:
            if self.process.poll() is not None:
                sys.exit(f"llama-server stopped, see {log.name}")
            try:
                urllib.request.urlopen(self.url + "/health", timeout=1); break
            except Exception:
                time.sleep(0.05)
        self.load = time.perf_counter() - start
    def __enter__(self): return self
    def __exit__(self, *_): self.process.terminate(); self.process.wait(10)
    def footprint(self): return footprint(self.process.pid)

    def ask(self, text):
        body = {"messages": messages(text), "temperature": 0, "stream": True, "max_tokens": 400,
                "stream_options": {"include_usage": True}, "chat_template_kwargs": {"enable_thinking": False} | ({"reasoning_effort": "low"} if "--low" in sys.argv else {})}
        request = urllib.request.Request(f"{self.url}/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
        start, first, text, thought, tokens, why = time.perf_counter(), None, "", "", 0, None
        with urllib.request.urlopen(request, timeout=90) as answer:
            for raw in answer:
                if not raw.startswith(b"data: ") or b"[DONE]" in raw:
                    continue
                part = json.loads(raw[6:])
                tokens = (part.get("usage") or {}).get("completion_tokens", tokens)
                for choice in part["choices"]:
                    thought += choice["delta"].get("reasoning_content") or ""
                    why = choice.get("finish_reason") or why
                    if choice["delta"].get("content"):
                        first = first or time.perf_counter() - start
                        text += choice["delta"]["content"]
        return {"out": text.strip(), "thought": thought, "first": first, "last": time.perf_counter() - start, "tokens": tokens, "why": why}

if __name__ == "__main__":
    name, model, lines, out = sys.argv[1:5]
    busy = os.getloadavg()[0]
    with Server(model, out + ".log") as server:
        result = {"name": name, "load_s": round(server.load, 2), "busy": [busy], "after_load": server.footprint(),
                  "lines": {l["id"]: server.ask(l["text"]) for l in json.load(open(lines))}}
        result["after_lines"] = server.footprint()
        result["busy"].append(os.getloadavg()[0])
    json.dump(result, open(out, "w"), ensure_ascii=False, indent=1)
    rows = list(result["lines"].values())
    later = rows[1:]
    print(name, "load", result["load_s"], "busy", [round(b) for b in result["busy"]], result["after_load"], result["after_lines"])
    print("  first line", round(rows[0]["last"], 2), "| median first word", round(statistics.median(r["first"] or 99 for r in later), 2),
          "last word", round(statistics.median(r["last"] for r in later), 2), "slowest", round(max(r["last"] for r in later), 2),
          "| tokens/s", round(sum(r["tokens"] for r in later) / sum(r["last"] for r in later), 1), "| thought in", sum(bool(r["thought"]) for r in rows))
