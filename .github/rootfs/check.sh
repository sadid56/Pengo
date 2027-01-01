#!/bin/sh
# Run inside the extracted image. Do not require Android hardware.
set -eu

export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

test "$(cat /var/lib/linux-mobile/prebuilt.ready)" = "$1"
test -d /home/mobile
test -s /etc/passwd
test -d /usr/share/X11/xkb

check() {
  for exe in "$@"; do
    command -v "$exe" >/dev/null || {
      echo "Missing $exe" >&2
      exit 1
    }
    if command -v ldd >/dev/null; then
      missing=$(ldd "$(command -v "$exe")" 2>/dev/null | grep '=> not found' || :)
      if [ -n "$missing" ]; then
        echo "$exe: $missing" >&2
        exit 1
      fi
    fi
  done
}

check sh sudo dbus-daemon pulseaudio xrandr

case "$2" in
  apt)
    check apt-get dpkg-query
    dpkg-query -W base-files
    ;;
  pacman)
    check pacman
    pacman -Q filesystem
    ;;
  dnf)
    check dnf rpm
    rpm -q filesystem
    ;;
  *)
    exit 1
    ;;
esac

case "$1" in
  xfce4)
    check startxfce4 xfwm4 xfce4-panel xfce4-terminal thunar xfce4-appfinder
    ;;
  lxqt)
    check startlxqt lxqt-panel lxqt-notificationd openbox pcmanfm-qt qterminal
    ;;
  plasma)
    check kwin_wayland plasmashell dolphin konsole systemsettings dbus-update-activation-environment xrandr
    ;;
  phosh)
    check phoc xrandr dbus-update-activation-environment nautilus
    test -x /usr/libexec/phosh || test -x /usr/lib/phosh/phosh || check phosh
    ;;
  *)
    exit 1
    ;;
esac

echo "Verified $1 desktop prerequisites and $2 package database."

lm-health
test ! -s /etc/machine-id
test ! -e /etc/pacman.d/gnupg/private-keys-v1.d
test "$(cat /var/lib/linux-mobile/image-version)" = 2
