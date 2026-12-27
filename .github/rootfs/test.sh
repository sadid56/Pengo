#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
root=work/rootfs
mkdir -p "$root"
for item in boot/Image usr/lib/modules/6/kernel/sample.ko usr/lib/firmware/vendor/blob.bin \
    var/cache/pacman/pkg/old.pkg.tar.zst var/cache/libdnf5/metadata var/lib/apt/lists/Packages \
    usr/share/man/man1/test.1.gz usr/share/doc/app/changelog.gz tmp/old var/log/old; do
  mkdir -p "$root/${item%/*}"
  head -c 8192 /dev/urandom > "$root/$item"
done
for item in usr/lib/firmware/vendor/LICENSE.txt usr/share/doc/app/copyright usr/share/licenses/app/LICENSE \
    usr/share/locale/bn/LC_MESSAGES/base.mo usr/lib/libvulkan.so usr/lib/dri/driver.so usr/bin/lm-lite \
    usr/share/fonts/sample.ttf var/lib/pacman/local/app/desc var/lib/dpkg/status usr/lib/sysimage/rpm/rpmdb.sqlite \
    home/mobile/.config/gtk-3.0/settings.ini var/lib/linux-mobile/prebuilt.ready; do
  mkdir -p "$root/${item%/*}"
  echo keep > "$root/$item"
done
chmod 755 "$root/usr/bin/lm-lite"
ln -s usr/lib "$root/lib"
ln -s /does/not/exist "$root/dangling link"
ln "$root/usr/bin/lm-lite" "$root/usr/bin/second copy"
touch "$root/"$'odd\nfile'
mkdir audit
bash "$here/pack.sh" "$root" dist/sample.tar.gz audit
test ! -e audit/roundtrip/boot/Image
test ! -e audit/roundtrip/usr/lib/firmware/vendor/blob.bin
test -f audit/roundtrip/usr/lib/firmware/vendor/LICENSE.txt
test -x audit/roundtrip/usr/bin/lm-lite
test -L "audit/roundtrip/dangling link"
test audit/roundtrip/usr/bin/lm-lite -ef "audit/roundtrip/usr/bin/second copy"
test "$(wc -l < audit/omitted.jsonl)" -ge 10
test "$(stat -c%s dist/sample.tar.gz)" -lt "$(cat audit/baseline-bytes)"
echo changed > audit/roundtrip/usr/lib/libvulkan.so
if python3 "$here/audit.py" verify audit/roundtrip audit 2>failure; then exit 1; fi
grep -q libvulkan.so failure
echo "Roundtrip and tampering tests passed."
