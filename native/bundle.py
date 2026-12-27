"""Link the ARM64 runtime against private, APK-extracted shared libraries."""
from pathlib import Path
import json
import shutil
import subprocess
from packages import ROOT, CACHE, OUT, PACKAGES

LIB = OUT / "jniLibs/arm64-v8a"
ASSETS = OUT / "assets/native"
PREFIX = Path("data/data/com.termux/files/usr")
SYSTEM = {"libc.so","libm.so","libdl.so","liblog.so","libandroid.so","libz.so"}
libraries = {}
for pkg in PACKAGES:
    for file in (CACHE / pkg / PREFIX / "lib").glob("lib*.so*"):
        if file.is_file():
            libraries[file.name] = file.resolve()

def needed(path):
    return subprocess.check_output(["patchelf","--print-needed",path],text=True).splitlines()

def apk_name(name):
    return name.split(".so")[0] + ".so"

def install(source, name):
    if name in packaged:
        assert packaged[name] == source, name
        return
    packaged[name] = source
    target = LIB / name
    shutil.copyfile(source, target)
    replacements = []
    for dep in needed(source):
        if dep in SYSTEM:
            continue
        if dep == "libz.so.1":
            replacements += ["--replace-needed", dep, "libz.so"]
            continue
        if dep == "libpcre2-8.so.0" or dep == "libpcre2-8.so":
            if dep.endswith(".0"):
                replacements += ["--replace-needed", dep, "libpcre2-8.so"]
            continue
        if dep not in libraries:
            raise RuntimeError(f"{name} requires missing {dep}")
        install(libraries[dep], apk_name(dep))
        if apk_name(dep) != dep:
            replacements += ["--replace-needed",dep,apk_name(dep)]
    if replacements:
        subprocess.run(["patchelf","--page-size","16384",*replacements,target],check=True)
    subprocess.run(["patchelf","--remove-rpath",target],check=True)
    target.chmod(0o755)

if LIB.exists():
    shutil.rmtree(LIB)
LIB.mkdir(parents=True)
ASSETS.mkdir(parents=True,exist_ok=True)
packaged = {}
for app in ["foot","bash"]:
    install(CACHE / app / PREFIX / "bin" / app, "liblm_" + app + ".so")
# foot uses this fallback when memfd is unavailable. Its working directory
# is our private home. No executable code is written there.
foot = LIB / "liblm_foot.so"
old = b"/data/data/com.termux/files/usr/tmp/"
foot.write_bytes(foot.read_bytes().replace(old, b"./" * (len(old)//2)))
assert len(old) % 2 == 0
for file in LIB.iterdir():
    missing = set(needed(file)) - SYSTEM - packaged.keys() - {"libpcre2-8.so"}
    assert not missing, (file, missing)
print("Resolved native runtime:", sorted(packaged))
for name in ["DejaVuSansMono.ttf","DejaVuSansMono-Bold.ttf","xterm-256color"]:
    matches = [p for p in CACHE.glob("*/data/data/com.termux/files/usr/share/**/"+name) if p.is_file()]
    if not matches: raise RuntimeError("Missing " + name)
    shutil.copyfile(matches[0],ASSETS/name)
licenses = ASSETS / "licenses"
licenses.mkdir(exist_ok=True)
for name in PACKAGES:
    doc = CACHE / name / PREFIX / "share/doc" / name
    if doc.is_dir():
        for path in doc.glob("*"):
            if path.is_file() and path.name.lower().startswith(("license","copyright","copying","notice")):
                shutil.copyfile(path,licenses/(name+"-"+path.name))
shutil.copyfile(ROOT/"native/WLDroid-LICENSE", licenses/"WLDroid-LICENSE")
shutil.copyfile(ROOT/"native/packages.json", ASSETS/"packages.json")
