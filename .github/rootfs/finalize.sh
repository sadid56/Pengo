#!/usr/bin/env bash
set -euo pipefail
root=$1 id=$2 desktop=$3 pm=$4
[[ $id =~ ^[a-z]+-[a-z0-9]+$ && ${id#*-} == "$desktop" ]]
install -Dm755 .github/rootfs/runtime/lm-session "$root/usr/local/bin/lm-session"
install -Dm755 .github/rootfs/runtime/lm-health "$root/usr/local/bin/lm-health"
mkdir -p "$root/etc/linux-mobile" "$root/var/lib/linux-mobile"
jq -n --arg id "$id" --arg desktop "$desktop" --arg pm "$pm" \
  '{schemaVersion:2,runtimeVersion:2,architecture:"arm64",id:$id,desktop:$desktop,packageManager:$pm}' > "$root/etc/linux-mobile/image.json"
printf '2\n' > "$root/var/lib/linux-mobile/image-version"
chroot "$root" /bin/sh -eu -s -- "$pm" <<'GUEST'
export PATH=/usr/local/bin:/usr/bin:/usr/sbin:/bin:/sbin
if command -v ldconfig >/dev/null; then ldconfig; fi
if command -v glib-compile-schemas >/dev/null && [ -d /usr/share/glib-2.0/schemas ]; then
  glib-compile-schemas /usr/share/glib-2.0/schemas
fi
if command -v fc-cache >/dev/null; then fc-cache -s; fi
if command -v update-desktop-database >/dev/null; then update-desktop-database /usr/share/applications; fi
if command -v update-mime-database >/dev/null; then update-mime-database /usr/share/mime; fi
if command -v gtk-update-icon-cache >/dev/null; then
  for dir in /usr/share/icons/*; do
    if [ -f "$dir/index.theme" ]; then gtk-update-icon-cache -qt "$dir"; fi
  done
fi
# Identity and signing material must be generated on the device.
rm -f /etc/machine-id /var/lib/dbus/machine-id /etc/ssh/ssh_host_* /var/lib/systemd/random-seed
: > /etc/machine-id
mkdir -p /var/lib/dbus
ln -s /etc/machine-id /var/lib/dbus/machine-id
rm -rf /root/.gnupg /root/.ssh /home/mobile/.gnupg /home/mobile/.ssh
if [ "$1" = pacman ]; then
  rm -rf /etc/pacman.d/gnupg
  mkdir -m 700 /etc/pacman.d/gnupg
fi
rm -f /etc/apt/apt.conf.d/99linux-mobile
GUEST
