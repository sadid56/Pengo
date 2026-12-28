#!/usr/bin/env bash
# Verify detached signatures with an isolated keyring and a pinned primary key.
set -euo pipefail
url=$1
out=$2
case "$url" in
  https://images.linuxcontainers.org/*/rootfs.tar.xz)
    fingerprint=E7FB0CAEC8173D669066514CBAEFF88C22F6E216
    ext=asc ;;
  https://de3.mirror.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz)
    fingerprint=68B3537F39A313B3E574D06777193F152BDBE6A6
    ext=sig ;;
  *) echo "Unknown image origin" >&2; exit 1 ;;
esac
export GNUPGHOME
GNUPGHOME=$(mktemp -d)
trap 'rm -rf "$GNUPGHOME"' EXIT
fetch() { curl --proto '=https' --proto-redir '=https' --retry 3 -fsSL "$1" -o "$2"; }
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$fingerprint" "$GNUPGHOME/key.asc"
gpg --batch --import "$GNUPGHOME/key.asc"
gpg --batch --export "$fingerprint" > "$GNUPGHOME/pinned.gpg"
test -s "$GNUPGHOME/pinned.gpg"
fetch "$url.$ext" "$out.sig"
fetch "$url" "$out"
gpgv --keyring "$GNUPGHOME/pinned.gpg" "$out.sig" "$out"
