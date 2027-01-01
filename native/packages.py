"""Reproduce the ARM64 desktop from the checked-in package hashes."""
import concurrent.futures
from download import fetch
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "build/lm-wayland"
LOCK = ROOT / "native/packages.json"
OUT = ROOT / "android/vendor/native"
PACKAGES = json.loads(LOCK.read_text())

def unpack(pair):
    name, item = pair
    apk = CACHE / (name + ".deb")
    fetch(item["url"], item["sha256"], apk)
    if name == "wldroid":
        shutil.copyfile(apk, OUT / "compositor.aar")
        return
    folder = CACHE / name
    with tempfile.TemporaryDirectory(dir=CACHE) as tmp:
        stage = Path(tmp)
        if shutil.which("dpkg-deb"):
            subprocess.run(["dpkg-deb", "-x", apk, stage], check=True)
        elif shutil.which("ar"):
            subprocess.run(["ar", "x", apk], cwd=stage, check=True)
            subprocess.run(["tar", "-xf", next(stage.glob("data.tar.*"))], cwd=stage, check=True)
        elif shutil.which("bsdtar"):
            subprocess.run(["bsdtar", "-xf", apk], cwd=stage, check=True)
            subprocess.run(["bsdtar", "-xf", next(stage.glob("data.tar.*"))], cwd=stage, check=True)
        else:
            subprocess.run(["tar", "-xf", apk], cwd=stage, check=True)
            subprocess.run(["tar", "-xf", next(stage.glob("data.tar.*"))], cwd=stage, check=True)
        if folder.exists():
            shutil.rmtree(folder)
        stage.rename(folder)
    print(name,flush=True)

if __name__ == "__main__":
    CACHE.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(5) as pool:
        list(pool.map(unpack,PACKAGES.items()))
