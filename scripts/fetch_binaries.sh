#!/usr/bin/env bash
set -euo pipefail

DEST_DIR="android/app/src/main/jniLibs/arm64-v8a"
WORK_DIR="$(mktemp -d)"
REPO_BASE="https://packages-cf.termux.dev/apt/termux-main"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

mkdir -p "$DEST_DIR"

download_pkg() {
  local pkg_name="$1" rel_path digest
  rel_path="$(awk -v name="$pkg_name" '$1==name {print $3}' config/termux.lock)"
  digest="$(awk -v name="$pkg_name" '$1==name {print $2}' config/termux.lock)"
  if [ -z "$rel_path" ]; then
    echo "Package not found in index: $pkg_name" >&2
    exit 1
  fi

  local deb_file="$WORK_DIR/${pkg_name}.deb"
  local out_dir="$WORK_DIR/${pkg_name}"
  mkdir -p "$out_dir"

  echo "Downloading $pkg_name..."
  python3 "$(dirname "$0")/../native/download.py" "$REPO_BASE/$rel_path" "$digest" "$deb_file"
  if command -v dpkg-deb >/dev/null 2>&1; then
    dpkg-deb -x "$deb_file" "$out_dir"
  elif tar --version 2>/dev/null | grep -qi bsdtar; then
    (cd "$out_dir" && tar -xf "$deb_file" && tar -xf data.tar.*)
  else
    (cd "$out_dir" && ar x "$deb_file" && tar -xf data.tar.*)
  fi
}

download_pkg "proot"
download_pkg "libtalloc"
download_pkg "libandroid-shmem"
download_pkg "libandroid-selinux"
download_pkg "pcre2"
download_pkg "busybox"

cp "$WORK_DIR/proot/data/data/com.termux/files/usr/bin/proot" "$DEST_DIR/libproot.so"

LOADER_BIN="$(find "$WORK_DIR/proot" -name 'loader' -type f | LC_ALL=C sort | head -n 1 || true)"
if [ -n "$LOADER_BIN" ]; then
  cp "$LOADER_BIN" "$DEST_DIR/libproot_loader.so"
fi

TALLOC_SO="$(find "$WORK_DIR/libtalloc" -name 'libtalloc.so*' -type f | LC_ALL=C sort | head -n 1)"
cp "$TALLOC_SO" "$DEST_DIR/libtalloc.so"

SHMEM_SO="$(find "$WORK_DIR/libandroid-shmem" -name 'libandroid-shmem.so*' -type f | LC_ALL=C sort | head -n 1)"
cp "$SHMEM_SO" "$DEST_DIR/libandroid-shmem.so"

SELINUX_SO="$(find "$WORK_DIR/libandroid-selinux" -name 'libandroid-selinux.so*' -type f | LC_ALL=C sort | head -n 1)"
cp "$SELINUX_SO" "$DEST_DIR/libandroid-selinux.so"

PCRE2_SO="$(find "$WORK_DIR/pcre2" -name 'libpcre2-8.so*' -type f | LC_ALL=C sort | head -n 1)"
cp "$PCRE2_SO" "$DEST_DIR/libpcre2-8.so"

cp "$WORK_DIR/busybox/data/data/com.termux/files/usr/bin/busybox" "$DEST_DIR/libbusybox.so"

BUSYBOX_LIB="$(find "$WORK_DIR/busybox" -name 'libbusybox.so.*' -type f | LC_ALL=C sort | head -n 1 || true)"
if [ -n "$BUSYBOX_LIB" ]; then
  BUSYBOX_LIB_NAME="$(basename "$BUSYBOX_LIB")"
  cp "$BUSYBOX_LIB" "$DEST_DIR/libbusybox_core.so"
fi

command -v patchelf >/dev/null || { echo 'patchelf is required to prepare the Android runtime' >&2; exit 1; }
patchelf --page-size 16384 --replace-needed libtalloc.so.2 libtalloc.so "$DEST_DIR/libproot.so"
patchelf --page-size 16384 --set-soname libtalloc.so "$DEST_DIR/libtalloc.so"
if [ -n "${BUSYBOX_LIB_NAME:-}" ] && [ -f "$DEST_DIR/libbusybox_core.so" ]; then
  patchelf --page-size 16384 --replace-needed "$BUSYBOX_LIB_NAME" libbusybox_core.so "$DEST_DIR/libbusybox.so"
  patchelf --page-size 16384 --set-soname libbusybox_core.so "$DEST_DIR/libbusybox_core.so"
fi
for dyn_lib in \
  libproot.so \
  libtalloc.so \
  libandroid-shmem.so \
  libandroid-selinux.so \
  libpcre2-8.so \
  libbusybox.so \
  libbusybox_core.so; do
  if [ -f "$DEST_DIR/$dyn_lib" ]; then
    patchelf --page-size 16384 --remove-rpath "$DEST_DIR/$dyn_lib"
  fi
done

chmod 755 "$DEST_DIR"/*.so
ls -lh "$DEST_DIR"
