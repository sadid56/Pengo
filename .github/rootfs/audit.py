"""Plan and verify a mobile rootfs without editing the source tree or following links."""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import re
import stat

# Keep mount points and cache directories themselves. These paths are relative
TREES = {
    "private state": ("etc/pacman.d/gnupg", "root/.gnupg", "root/.ssh", "home/mobile/.gnupg", "home/mobile/.ssh"),
    "mounts": ("dev", "proc", "sys", "tmp"),
    "runtime": ("run", "var/tmp", "var/log", "var/lib/systemd/coredump",
                "var/crash", "root/.cache"),
    "package caches": ("var/cache/apt/archives", "var/lib/apt/lists", "var/cache/pacman/pkg",
                       "var/cache/dnf", "var/cache/libdnf5", "var/cache/yum", "var/cache/man"),
    "boot and kernel": ("boot", "lib/modules", "usr/lib/modules", "usr/lib/debug/boot",
                        "usr/lib/debug/lib/modules", "usr/lib/debug/usr/lib/modules"),
    "kernel firmware": ("usr/lib/firmware", "lib/firmware"),
    "manuals": ("usr/share/man", "usr/local/share/man", "usr/share/info"),
    "geoip": ("usr/share/GeoIP",),
}
KEEP_LOCALES = re.compile(r"^(C(\..+)?|POSIX|en([_@.-].+)?|bn([_@.-].+)?|locale\.alias)$")
PREFIXES = tuple((prefix + "/", reason) for reason, paths in TREES.items() for prefix in paths)
LEGAL = re.compile(r"copyright|licen[cs]e|copying|notice|whence|patent|authors|legal|credits|ofsources", re.I)


def omission(path, mode):
    if path.startswith("etc/ssh/ssh_host_") or path in {"root/.bash_history", "home/mobile/.bash_history"}:
        return "private state"
    for prefix, reason in PREFIXES:
        if path.startswith(prefix):
            if reason == "kernel firmware" and LEGAL.search(path):
                return None
            return reason

    for locale_root in ("usr/share/locale/", "usr/lib/locale/"):
        if path.startswith(locale_root):
            rest = path[len(locale_root):]
            top = rest.split("/", 1)[0]

            if top and "/" in rest and not KEEP_LOCALES.match(top):
                return "unused locales"
            if top and "/" not in rest and stat.S_ISDIR(mode) and not KEEP_LOCALES.match(top):
                return "unused locales"

    if not (stat.S_ISDIR(mode) or stat.S_ISREG(mode) or stat.S_ISLNK(mode)):
        return "special files"
    if path in {"var/lib/systemd/random-seed", "etc/ld.so.cache~"}:
        return "runtime"
    if path.startswith("usr/share/doc/") and not LEGAL.search(path):
        name = path.rsplit("/", 1)[-1].lower()
        if name.startswith(("changelog", "news.", "release-notes", "changes.")) or name == "news":
            return "release notes"
    return None


def walk(directory, prefix=""):
    with os.scandir(directory) as items:
        entries = sorted(items, key=lambda x: os.fsencode(x.name))
    for item in entries:
        name = prefix + item.name
        info = item.stat(follow_symlinks=False)
        yield name, info
        if stat.S_ISDIR(info.st_mode):
            yield from walk(item.path, name + "/")


def fingerprint(path, info):
    if stat.S_ISREG(info.st_mode):
        digest = hashlib.sha256()
        with path.open("rb") as f:
            for block in iter(lambda: f.read(1024 * 1024), b""):
                digest.update(block)
        value = digest.hexdigest()
    elif stat.S_ISLNK(info.st_mode):
        value = os.readlink(path)
    elif stat.S_ISDIR(info.st_mode):
        value = None
    else:
        raise ValueError(f"Unsupported entry {path}")
    return [info.st_mode, info.st_uid, info.st_gid, value]


def plan(root, output):
    output.mkdir(parents=True, exist_ok=True)
    counts = collections.defaultdict(lambda: [0, 0])
    inventory = {}
    largest = collections.Counter()
    # A directory containing a retained license must also be in the archive.
    with (output / "omitted.jsonl").open("w") as log:
        for name, info in walk(root):
            reason = omission(name, info.st_mode)
            if reason and not (stat.S_ISDIR(info.st_mode) and reason == "kernel firmware"):
                counts[reason][0] += 1
                counts[reason][1] += info.st_size if stat.S_ISREG(info.st_mode) else 0
                print(json.dumps([name, reason, info.st_size]), file=log)
                continue

            inventory[name] = fingerprint(root / name, info)
            if stat.S_ISREG(info.st_mode):
                group = "/".join(name.split("/")[:3])
                largest[group] += info.st_size

    with (output / "keep.list").open("wb") as f:
        for name in inventory:
            f.write(b"./" + os.fsencode(name) + b"\0")
    (output / "inventory.json").write_text(json.dumps(inventory))

    print(f"Retained {len(inventory):,} entries. File sizes are logical bytes before compression.\n")
    print("| Excluded group | Entries | MiB |\n|---|---:|---:|")

    for reason, (number, size) in sorted(counts.items()):
        print(f"| {reason} | {number:,} | {size/1048576:.2f} |")


    print("\nLargest retained paths by logical size (hard links counted per name)\n")
    for group, size in largest.most_common(10):
        print(f"- {group!r} — {size/1048576:.2f} MiB")


def verify(root, output):
    inventory = json.loads((output / "inventory.json").read_text())
    for name, info in walk(root):
        if inventory.pop(name, None) != fingerprint(root / name, info):
            raise ValueError(f"Changed or unexpected archive entry: {name!r}")
    if inventory:
        raise ValueError(f"Missing archive entry: {next(iter(inventory))!r}")
    print("All retained paths, contents, permissions, owners and symlink targets verified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["plan", "verify"])
    parser.add_argument("root", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if not args.root.is_dir() or args.root.resolve() == Path("/"):
        parser.error("Expected a staged rootfs")
    if args.output.resolve().is_relative_to(args.root.resolve()):
        parser.error("Audit output must be outside the image")
    (plan if args.action == "plan" else verify)(args.root, args.output)
