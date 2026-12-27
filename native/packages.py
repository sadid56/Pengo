"""Reproduce the ARM64 desktop from the checked-in package hashes."""
import concurrent.futures
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "build/lm-wayland"
LOCK = ROOT / "native/packages.json"
OUT = ROOT / "android/vendor/native"
PACKAGES = json.loads(LOCK.read_text())

def unpack(pair):
    name, item = pair
    apk = CACHE / (name + ".deb")
    if not apk.exists() or hashlib.sha256(apk.read_bytes()).hexdigest() != item["sha256"]:
        subprocess.run(["curl","--retry","3","-fsSL",item["url"],"-o",apk],check=True)
    if hashlib.sha256(apk.read_bytes()).hexdigest() != item["sha256"]:
        raise RuntimeError(f"Invalid checksum for {name}")
    if name == "wldroid":
        shutil.copyfile(apk, OUT / "compositor.aar")
        return
    folder = CACHE / name
    folder.mkdir(exist_ok=True)
    subprocess.run(["tar","-xf",apk],cwd=folder,check=True)
    subprocess.run(["tar","-xf",next(folder.glob("data.tar.*"))],cwd=folder,check=True)
    print(name,flush=True)

if __name__ == "__main__":
    CACHE.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(parents=True,exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(5) as pool:
        list(pool.map(unpack,PACKAGES.items()))
