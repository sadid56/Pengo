#!/usr/bin/env bash
# End-to-end test suite for rootfs packing (pack.sh) and integrity auditing (audit.py).
# Runs against a temporary synthetic rootfs with no root privileges required.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

ROOT="$WORK/work/rootfs"
ARCHIVE="$WORK/dist/sample.tar.gz"
AUDIT="$WORK/audit"
ROUNDTRIP="$AUDIT/roundtrip"

# Paths that audit.py must drop from the packed image.
OMIT_PATHS=(
  "etc/pacman.d/gnupg/private-keys-v1.d/sample.key"
  "root/.ssh/id_rsa"
  "home/mobile/.gnupg/key"
  "home/mobile/.bash_history"
  "etc/ssh/ssh_host_ed25519_key"
  "boot/Image"
  "usr/lib/modules/6/kernel/sample.ko"
  "usr/lib/firmware/vendor/blob.bin"
  "var/cache/pacman/pkg/old.pkg.tar.zst"
  "var/cache/libdnf5/metadata"
  "var/lib/apt/lists/Packages"
  "usr/share/man/man1/test.1.gz"
  "usr/share/doc/app/changelog.gz"
  "usr/share/GeoIP/GeoLite2-City.mmdb"
  "usr/share/locale/fr/LC_MESSAGES/app.mo"
  "usr/lib/locale/de_DE.utf8/LC_CTYPE"
  "tmp/old"
  "var/log/old"
)

# Paths that audit.py must preserve verbatim in the packed image.
KEEP_PATHS=(
  "usr/lib/firmware/vendor/LICENSE.txt"
  "usr/share/doc/app/copyright"
  "usr/share/licenses/app/LICENSE"
  "usr/share/locale/bn/LC_MESSAGES/base.mo"
  "usr/share/locale/en_US/LC_MESSAGES/app.mo"
  "usr/lib/locale/C.UTF-8/LC_CTYPE"
  "usr/lib/locale/locale-archive"
  "usr/lib/libvulkan.so"
  "usr/lib/dri/driver.so"
  "usr/bin/lm-lite"
  "usr/share/fonts/sample.ttf"
  "var/lib/pacman/local/app/desc"
  "var/lib/dpkg/status"
  "usr/lib/sysimage/rpm/rpmdb.sqlite"
  "home/mobile/.config/gtk-3.0/settings.ini"
  "var/lib/linux-mobile/prebuilt.ready"
)

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

file_size() {
  stat -c%s "$1" 2>/dev/null || stat -f%z "$1"
}

write_random() {
  local path="$ROOT/$1"
  mkdir -p "${path%/*}"
  head -c 8192 /dev/urandom > "$path"
}

write_text() {
  local path="$ROOT/$1"
  mkdir -p "${path%/*}"
  printf '%s\n' "$2" > "$path"
}

assert_missing() {
  local path="$1"
  if [ -e "$path" ] || [ -L "$path" ]; then
    fail "expected omitted path to be absent: $path"
  fi
}

assert_file() {
  local path="$1"
  [ -f "$path" ] || fail "expected regular file: $path"
}

assert_exec() {
  local path="$1"
  [ -x "$path" ] || fail "expected executable file: $path"
}

assert_symlink() {
  local path="$1"
  [ -L "$path" ] || fail "expected symlink: $path"
}

assert_hardlink() {
  local a="$1"
  local b="$2"
  [ "$a" -ef "$b" ] || fail "expected hardlink pair: $a <-> $b"
}

assert_verify_fails() {
  local pattern="$1"
  local label="$2"
  local err="$WORK/verify-err"
  if python3 "$HERE/audit.py" verify "$ROUNDTRIP" "$AUDIT" 2>"$err"; then
    fail "audit.py verify unexpectedly passed for: $label"
  fi
  grep -q "$pattern" "$err" || fail "expected '$pattern' in verify error for $label, got: $(cat "$err")"
}

build_fixture() {
  local item
  mkdir -p "$ROOT"

  for item in "${OMIT_PATHS[@]}"; do
    write_random "$item"
  done

  for item in "${KEEP_PATHS[@]}"; do
    write_text "$item" "keep"
  done

  chmod 755 "$ROOT/usr/bin/lm-lite"
  ln -s usr/lib "$ROOT/lib"
  ln -s /does/not/exist "$ROOT/dangling link"
  ln "$ROOT/usr/bin/lm-lite" "$ROOT/usr/bin/second copy"
  touch "$ROOT/"$'odd\nfile'
}

verify_omissions() {
  local item omitted_count
  for item in "${OMIT_PATHS[@]}"; do
    assert_missing "$ROUNDTRIP/$item"
  done

  omitted_count=$(wc -l < "$AUDIT/omitted.jsonl")
  if [ "$omitted_count" -lt "${#OMIT_PATHS[@]}" ]; then
    fail "expected at least ${#OMIT_PATHS[@]} omitted log entries, got $omitted_count"
  fi
}

verify_retained() {
  local item packed_bytes baseline_bytes
  for item in "${KEEP_PATHS[@]}"; do
    assert_file "$ROUNDTRIP/$item"
  done

  assert_exec "$ROUNDTRIP/usr/bin/lm-lite"
  assert_symlink "$ROUNDTRIP/lib"
  assert_symlink "$ROUNDTRIP/dangling link"
  assert_hardlink "$ROUNDTRIP/usr/bin/lm-lite" "$ROUNDTRIP/usr/bin/second copy"
  assert_file "$ROUNDTRIP/"$'odd\nfile'

  packed_bytes=$(file_size "$ARCHIVE")
  baseline_bytes=$(cat "$AUDIT/baseline-bytes")
  if [ "$packed_bytes" -ge "$baseline_bytes" ]; then
    fail "packed archive ($packed_bytes B) did not shrink below baseline ($baseline_bytes B)"
  fi
}

verify_tamper_detection() {
  local target="$ROUNDTRIP/usr/lib/libvulkan.so"
  local backup="$WORK/libvulkan.so.orig"
  cp -p "$target" "$backup"

  printf 'changed\n' > "$target"
  assert_verify_fails "libvulkan.so" "tampered file contents"

  mv "$backup" "$target"
}

verify_missing_detection() {
  local target="$ROUNDTRIP/usr/share/fonts/sample.ttf"
  rm "$target"
  assert_verify_fails "sample.ttf" "missing retained file"
}

verify_launchers() {
  local de expected launcher
  mkdir -p "$WORK/bin"
  for launcher in lm-lite startxfce4 startlxqt startplasma-x11; do
    printf '%s\n' '#!/bin/sh' 'echo "${0##*/}"' > "$WORK/bin/$launcher"
    chmod +x "$WORK/bin/$launcher"
  done
  printf '%s\n' 'echo "$*"' > "$WORK/wayland.sh"
  sed -e 's|/var/lib/linux-mobile/prebuilt.ready|./desktop|' \
      -e 's|/usr/local/bin/lm-lite|lm-lite|' \
      -e 's|/tmp/mobile_wayland.sh|./wayland.sh|' "$HERE/runtime/lm-session" > "$WORK/launch"
  while read -r de expected; do
    echo "$de" > desktop
    [ "$(PATH="$WORK/bin:$PATH" sh ./launch trackpad)" = "$expected" ] || fail "launcher mismatch for $de"
  done <<'CASES'
openbox lm-lite
xfce4 startxfce4
lxqt startlxqt
plasma startplasma-x11
phosh phosh trackpad
CASES
  echo unknown > desktop
  if sh ./launch; then fail "accepted unknown launcher"; fi
}

main() {
  cd "$WORK"
  mkdir -p "$AUDIT"

  verify_launchers
  build_fixture
  bash "$HERE/pack.sh" "$ROOT" "$ARCHIVE" "$AUDIT"
  verify_omissions
  verify_retained
  verify_tamper_detection
  verify_missing_detection

  printf 'PASS: %d omitted, %d retained, edge cases, tamper, and missing-entry checks passed.\n' \
    "${#OMIT_PATHS[@]}" "${#KEEP_PATHS[@]}"
}

main "$@"
