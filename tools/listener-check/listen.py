import array, base64, json, os, re, subprocess, sys, time, urllib.request, uuid, wave

listener, listing, output = sys.argv[1:4]


def read(path):
    with wave.open(path) as file:
        return file.readframes(file.getnframes())


def footprint(process):
    text = subprocess.run(["footprint", "-p", str(process)], capture_output=True, text=True).stdout
    found = re.search(r"phys_footprint_peak: ([\d.]+) (KB|MB|GB)", text)
    return float(found[1]) * {"KB": 1 / 1024, "MB": 1, "GB": 1024}[found[2]] if found else None


def cohere():
    import transcribe_cpp

    session = transcribe_cpp.Model(os.environ["MODEL"]).session()

    def run(pcm):
        samples = array.array("f", (value / 32768 for value in array.array("h", pcm)))
        try:
            return session.run(samples, language=None).text, ""
        except transcribe_cpp.OutputTruncated as error:
            return error.partial_result.text, "truncated"
        except transcribe_cpp.InputTooShort:
            return "", "short"

    return run, os.getpid(), lambda: None


def qwencleo():
    key, port = uuid.uuid4().hex, "18473"
    server = subprocess.Popen(
        [os.environ["SERVER"], "--host", "127.0.0.1", "--port", port, "--offline", "--no-ui", "-m", os.environ["MODEL"],
         "--mmproj", os.environ["PROJECTOR"], "-ngl", "99", "-c", "4096", "--parallel", "1"],
        env={**os.environ, "LLAMA_API_KEY": key}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(600):
        try:
            urllib.request.urlopen(f"http://127.0.0.1:{port}/health")
            break
        except OSError:
            time.sleep(0.1)

    def run(pcm):
        header = b"RIFF" + (36 + len(pcm)).to_bytes(4, "little") + b"WAVEfmt " + bytes.fromhex("1000000001000100803e0000007d000002001000")
        sound = header + b"data" + len(pcm).to_bytes(4, "little") + pcm
        body = {
            "messages": [{"role": "user", "content": [
                {"type": "input_audio", "input_audio": {"data": base64.b64encode(sound).decode(), "format": "wav"}}]}],
            "temperature": 0, "max_tokens": 64 + len(pcm) // 2 * 12 // 16000, "cache_prompt": False}
        request = urllib.request.Request(
            f"http://127.0.0.1:{port}/v1/chat/completions", json.dumps(body).encode(),
            {"Content-Type": "application/json", "Authorization": f"Bearer {key}"})
        choice = json.load(urllib.request.urlopen(request))["choices"][0]
        text = choice["message"]["content"].split("<asr_text>")[-1].strip()
        return text, "truncated" if choice["finish_reason"] == "length" else ""

    return run, server.pid, server.terminate


run, process, stop = {"cohere": cohere, "qwencleo": qwencleo}[listener]()
done = set()
if os.path.exists(output):
    done = {json.loads(line)["file"] for line in open(output)}
paths = [line.strip() for line in open(listing)]
with open(output, "a") as file:
    for path in paths:
        if path in done:
            continue
        pcm = read(path)
        start = time.monotonic()
        text, note = run(pcm)
        file.write(json.dumps({"file": path, "text": text, "note": note, "seconds": round(time.monotonic() - start, 3),
                               "audio": len(pcm) / 32000}, ensure_ascii=False) + "\n")
        file.flush()
print("peak MB", footprint(process))
stop()
