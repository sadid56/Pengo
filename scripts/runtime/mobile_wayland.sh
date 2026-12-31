#!/bin/sh
# Runs as the unprivileged distro user inside a fresh X11 display.
set -eu
fail() { echo "[wayland] $*" >&2; exit 1; }
# Phoc supplies the actual Wayland socket only to its session child.
# D-Bus was started earlier on the parent X server, so update it before
# Phosh can activate Files or other single-instance applications.
if [ "$1" = phosh-client ]; then
  : "${WAYLAND_DISPLAY:?Phoc did not provide a Wayland display}"
  export GDK_BACKEND=wayland QT_QPA_PLATFORM=wayland MOZ_ENABLE_WAYLAND=1
  export MOZ_GTK_TITLEBAR_DECORATION=client
  if [ "${DISPLAY:-}" = "$LM_PARENT_DISPLAY" ]; then DISPLAY=; fi
  export DISPLAY="${DISPLAY:-}"
  set --
  if [ -n "${XCURSOR_PATH:-}" ]; then set -- XCURSOR_THEME XCURSOR_PATH; fi
  dbus-update-activation-environment DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR \
    XDG_SESSION_TYPE XDG_CURRENT_DESKTOP GDK_BACKEND QT_QPA_PLATFORM \
    GDK_SCALE QT_SCALE_FACTOR MOZ_ENABLE_WAYLAND MOZ_GTK_TITLEBAR_DECORATION \
    LIBGL_ALWAYS_SOFTWARE "$@" || fail "Could not route D-Bus apps to Phoc"
  if command -v gsettings >/dev/null 2>&1; then
    gsettings set sm.puri.phoc auto-maximize false >/dev/null 2>&1 || true
    gsettings set sm.puri.phoc scale-to-fit true >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.wm.preferences button-layout 'appmenu:minimize,maximize,close' >/dev/null 2>&1 || true
  fi
  echo "[phosh] Apps and D-Bus on $WAYLAND_DISPLAY" >&2
  exec "$LM_PHOSH_BIN" --unlocked
fi
unset GDK_BACKEND QT_QPA_PLATFORM WAYLAND_DISPLAY
# Shared by the image builder, existing-install checks and session startup.
case "$1" in
  phosh)
    command -v phoc >/dev/null || fail "Missing phoc"
    command -v dbus-update-activation-environment >/dev/null || fail "Missing dbus-update-activation-environment"
    phosh_bin=
    for bin in /usr/libexec/phosh /usr/lib/phosh/phosh "$(command -v phosh || true)"; do
      if [ -f "$bin" ] && [ -x "$bin" ]; then phosh_bin=$bin; break; fi
    done
    command -v xrandr >/dev/null || fail "Missing xrandr"
    [ -n "$phosh_bin" ] || fail "Missing Phosh executable"
    ;;
esac
[ "${2:-}" != --check ] || exit 0
export XDG_SESSION_TYPE=wayland
export GDK_SCALE=1 QT_SCALE_FACTOR=1
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/runtime-mobile}"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
size=$(LC_ALL=C xrandr --current 2>/dev/null | awk '/ current / {for(i=1;i<=NF;i++) if($i=="current") {w=$(i+1); h=$(i+3); sub(/,$/,"",h); if(w+0>0 && h+0>0) print int(w), int(h); exit}}' || true)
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
    unset MESA_LOADER_DRIVER_OVERRIDE GALLIUM_DRIVER TU_DEBUG
    export LIBGL_ALWAYS_SOFTWARE=1
    scale=1
    if [ "${width:-720}" -ge 640 ] && [ "${height:-1280}" -ge 640 ]; then scale=2; fi
    cat > "$XDG_RUNTIME_DIR/phoc.ini" <<EOF
[output:X11-1]
mode = ${width:-720}x${height:-1600}
scale = $scale
EOF
    if [ -n "${LM_BRIGHTNESS:-}" ] && [ -r /tmp/phosh_power.py ]; then
      python3 -I /tmp/phosh_power.py &
    fi
    export LM_PHOSH_BIN="$phosh_bin" LM_PARENT_DISPLAY="$DISPLAY"
    if [ "${2:-direct}" = direct ]; then
      # Transparent 2x2 Xcursor for wlroots and clients, local to this session.
      export XCURSOR_PATH="$XDG_RUNTIME_DIR/touch-icons" XCURSOR_THEME=default
      cursors="$XCURSOR_PATH/default/cursors"
      if [ ! -f "$cursors/.lm-ready-v1" ] || [ ! -s "$cursors/left_ptr" ]; then
        mkdir -p "$cursors"
        printf '%s' 'WGN1chAAAAAAAAEAAQAAAAIA/f8YAAAAHAAAACQAAAACAP3/GAAAAAEAAAACAAAAAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' |
          base64 -d > "$cursors/left_ptr"
        for name in default arrow pointer hand1 hand2 text xterm watch wait progress \
          left_ptr_watch crosshair move grab grabbing help not-allowed ew-resize ns-resize; do
          ln -sf left_ptr "$cursors/$name"
        done
        ln -sfn default "$XCURSOR_PATH/Adwaita"
        touch "$cursors/.lm-ready-v1"
      fi
    fi
    exec phoc -C "$XDG_RUNTIME_DIR/phoc.ini" -E "/bin/sh /tmp/mobile_wayland.sh phosh-client"
    ;;
  *) exit 2 ;;
esac
