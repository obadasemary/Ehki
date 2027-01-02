# /// script
# dependencies = ["numpy", "scipy"]
# ///
import json, subprocess, sys, warnings
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from scipy.io import wavfile

warnings.filterwarnings("ignore")
program, scenes = sys.argv[1], sorted(Path(sys.argv[2]).glob("scenes/*"))
KINDS = ["nlms", "speex", "speex-rest"]


def run(job):
    scene, kind = job
    for name in ("raw", "theirs"):
        wavfile.read(scene / f"{name}.wav")[1].astype(np.float32).tofile(scene / f"{name}-{kind}.f32")
    delay = json.loads((scene / "scene.json").read_text())["delay"]
    subprocess.run([program, kind, scene / f"raw-{kind}.f32", scene / f"theirs-{kind}.f32", str(delay - 320), scene / f"{kind}.f32"], check=True)
    wavfile.write(scene / f"{kind}.wav", 16_000, np.fromfile(scene / f"{kind}.f32", np.float32))
    for part in scene.glob(f"*{kind}.f32"):
        part.unlink()


with ThreadPoolExecutor(6) as pool:
    list(pool.map(run, [(scene, kind) for scene in scenes for kind in KINDS]))
