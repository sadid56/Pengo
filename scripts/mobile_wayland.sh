#!/bin/sh
# Runs as the unprivileged Debian user inside a fresh X11 display.
set -eu
unset GDK_BACKEND QT_QPA_PLATFORM WAYLAND_DISPLAY
export XDG_SESSION_TYPE=wayland
export GDK_SCALE=1 QT_SCALE_FACTOR=1
size=$(xrandr --current | awk '/ current / {gsub(/,/, "", $10); print $8 " " $10; exit}')
width=${size% *}
height=${size#* }
case "$1" in
  plasma-mobile)
    export XDG_CURRENT_DESKTOP=KDE QT_QPA_PLATFORM=wayland
    exec kwin_wayland --width "${width:-720}" --height "${height:-1280}" --xwayland \
      "plasmashell -p org.kde.plasma.mobileshell"
    ;;
  phosh)
    export XDG_CURRENT_DESKTOP=Phosh:GNOME WLR_BACKENDS=x11 WLR_RENDERER=pixman
    export WLR_LIBINPUT_NO_DEVICES=1
    exec phoc -E /usr/libexec/phosh
    ;;
  gnome-wayland)
    export XDG_CURRENT_DESKTOP=GNOME MUTTER_DEBUG_DUMMY_MODE_SPECS="${width:-720}x${height:-1280}"
    exec gnome-shell --nested --wayland
    ;;
  *) exit 2 ;;
esac
