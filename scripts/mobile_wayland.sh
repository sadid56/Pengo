#!/bin/sh
# Runs as the unprivileged Debian user inside a fresh X11 display.
set -eu
unset GDK_BACKEND QT_QPA_PLATFORM WAYLAND_DISPLAY
export XDG_SESSION_TYPE=wayland
export GDK_SCALE=1 QT_SCALE_FACTOR=1
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/runtime-mobile}"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
size=$(xrandr --current 2>/dev/null | awk '/ current / {gsub(/,/, "", $10); print $8 " " $10; exit}' || true)
width=${size% *}
height=${size#* }
case "$1" in
  plasma-mobile)
    export XDG_CURRENT_DESKTOP=KDE QT_QPA_PLATFORM=wayland QT_SCALE_FACTOR=2
    export QT_QUICK_BACKEND=software LIBGL_ALWAYS_SOFTWARE=1
    export PLASMA_PLATFORM=phone:handset
    exec kwin_wayland --width "${width:-720}" --height "${height:-1280}" --xwayland \
      "plasmashell -p org.kde.plasma.mobileshell"
    ;;
  phosh)
    export XDG_CURRENT_DESKTOP=Phosh:GNOME WLR_BACKENDS=x11 WLR_RENDERER=pixman
    export WLR_LIBINPUT_NO_DEVICES=1 WLR_NO_HARDWARE_CURSORS=1
    # Hide cursor in Phosh for clean direct-touch feel
    cat > /tmp/phoc.ini <<EOF
[output:X11-1]
mode = ${width:-720}x${height:-1600}
scale = 2
EOF
    phosh_bin="/usr/libexec/phosh"
    if [ ! -x "$phosh_bin" ] && [ -x /usr/bin/phosh ]; then
      phosh_bin="/usr/bin/phosh"
    fi
    exec phoc -C /tmp/phoc.ini -E "gsettings set org.gnome.desktop.interface cursor-theme '' >/dev/null 2>&1 || true; exec $phosh_bin --unlocked"
    ;;
  gnome-wayland)
    export XDG_CURRENT_DESKTOP=GNOME MUTTER_DEBUG_DUMMY_MODE_SPECS="${width:-720}x${height:-1280}"
    exec gnome-shell --nested --wayland
    ;;
  *) exit 2 ;;
esac
