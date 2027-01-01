#!/bin/sh
# Runs as the unprivileged distro user inside a fresh X11 display (nested Wayland)
# or directly against a native host Wayland compositor socket (WLDroid) when
# LM_NATIVE_WAYLAND=1 and WAYLAND_DISPLAY is set.
set -eu
fail() { echo "[wayland] $*" >&2; exit 1; }

NATIVE_WL="${LM_NATIVE_WAYLAND:-0}"

# Phoc supplies its own Wayland socket only to its session child.
# D-Bus was started earlier, so update it before Phosh activates single-instance apps.
if [ "$1" = phosh-client ]; then
  : "${WAYLAND_DISPLAY:?Phoc did not provide a Wayland display}"
  export GDK_BACKEND=wayland QT_QPA_PLATFORM=wayland MOZ_ENABLE_WAYLAND=1
  export MOZ_GTK_TITLEBAR_DECORATION=client
  if [ -n "${LM_PARENT_DISPLAY:-}" ] && [ "${DISPLAY:-}" = "$LM_PARENT_DISPLAY" ]; then DISPLAY=; fi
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

if [ "$1" = plasma-client ]; then
  unset LD_PRELOAD
  : "${WAYLAND_DISPLAY:?KWin did not provide a Wayland display}"
  export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE
  export GDK_BACKEND=wayland QT_QPA_PLATFORM=wayland MOZ_ENABLE_WAYLAND=1
  if [ -n "${LM_PARENT_DISPLAY:-}" ] && [ "${DISPLAY:-}" = "$LM_PARENT_DISPLAY" ]; then DISPLAY=; fi
  export DISPLAY="${DISPLAY:-}"
  dbus-update-activation-environment DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR \
    XDG_SESSION_TYPE XDG_CURRENT_DESKTOP GDK_BACKEND QT_QPA_PLATFORM \
    GDK_SCALE QT_SCALE_FACTOR MOZ_ENABLE_WAYLAND \
    || fail "Could not route D-Bus apps to KWin Wayland"
  echo "[plasma] Apps and D-Bus on $WAYLAND_DISPLAY" >&2
  exec plasmashell --no-respawn
fi

if [ "$NATIVE_WL" != 1 ]; then
  unset GDK_BACKEND QT_QPA_PLATFORM WAYLAND_DISPLAY
fi

# Shared by the image builder, existing-install checks and session startup.
case "$1" in
  phosh)
    command -v phoc >/dev/null || fail "Missing phoc"
    command -v dbus-update-activation-environment >/dev/null || fail "Missing dbus-update-activation-environment"
    phosh_bin=
    for bin in /usr/libexec/phosh /usr/lib/phosh/phosh "$(command -v phosh || true)"; do
      if [ -f "$bin" ] && [ -x "$bin" ]; then phosh_bin=$bin; break; fi
    done
    if [ "$NATIVE_WL" != 1 ]; then
      command -v xrandr >/dev/null || fail "Missing xrandr"
    fi
    [ -n "$phosh_bin" ] || fail "Missing Phosh executable"
    ;;
  plasma|plasma-mobile)
    command -v kwin_wayland >/dev/null || fail "Missing kwin_wayland"
    command -v plasmashell >/dev/null || fail "Missing plasmashell"
    command -v dbus-update-activation-environment >/dev/null || fail "Missing dbus-update-activation-environment"
    if [ "$NATIVE_WL" != 1 ]; then
      command -v xrandr >/dev/null || fail "Missing xrandr"
    fi
    ;;
esac
[ "${2:-}" != --check ] || exit 0

if [ "$NATIVE_WL" = 1 ]; then
  : "${WAYLAND_DISPLAY:?Host Wayland socket not provided}"
fi

export XDG_SESSION_TYPE=wayland
export GDK_SCALE=1 QT_SCALE_FACTOR=1
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/runtime-mobile}"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

width=
height=
if [ "$NATIVE_WL" != 1 ]; then
  size=$(LC_ALL=C xrandr --current 2>/dev/null | awk '/ current / {for(i=1;i<=NF;i++) if($i=="current") {w=$(i+1); h=$(i+3); sub(/,$/,"",h); if(w+0>0 && h+0>0) print int(w), int(h); exit}}' || true)
  width=${size% *}
  height=${size#* }
fi

case "$1" in
  plasma|plasma-mobile)
    export XDG_CURRENT_DESKTOP=KDE
    export LM_PARENT_DISPLAY="${DISPLAY:-}"
    # KWin 6.x segfaults when udev_monitor_new_from_netlink() returns NULL on
    # non-root Android (AF_NETLINK blocked with EACCES); plasma-client unsets this.
    if [ -r /tmp/liblm-udev-shim.so ]; then
      export LD_PRELOAD="/tmp/liblm-udev-shim.so${LD_PRELOAD:+:$LD_PRELOAD}"
    fi
    if [ "$NATIVE_WL" = 1 ]; then
      unset QT_QPA_PLATFORM
      if [ "${GALLIUM_DRIVER:-}" != "zink" ]; then
        export QT_QUICK_BACKEND=software
        export LIBGL_ALWAYS_SOFTWARE=1
        export KWIN_COMPOSE=Q
      fi
      exec kwin_wayland --no-lockscreen --wayland-display "$WAYLAND_DISPLAY" --xwayland \
        --exit-with-session="/bin/sh /tmp/mobile_wayland.sh plasma-client"
    fi
    # Nested fallback: KWin targets the outer Termux:X11 display via --x11-display;
    # do NOT force QT_QPA_PLATFORM=xcb on kwin_wayland itself (causes SIGSEGV in KWin 6).
    unset QT_QPA_PLATFORM
    export KWIN_FORCE_SW_CURSOR=1
    if [ "${GALLIUM_DRIVER:-}" != "zink" ]; then
      export QT_QUICK_BACKEND=software
      export LIBGL_ALWAYS_SOFTWARE=1
      export KWIN_COMPOSE=Q
    fi
    exec kwin_wayland --no-lockscreen --x11-display "${DISPLAY:-:0}" \
      --width "${width:-1280}" --height "${height:-720}" --xwayland \
      --exit-with-session="/bin/sh /tmp/mobile_wayland.sh plasma-client"
    ;;
  phosh)
    export XDG_CURRENT_DESKTOP=Phosh:GNOME
    export WLR_LIBINPUT_NO_DEVICES=1 WLR_NO_HARDWARE_CURSORS=1
    if [ "$NATIVE_WL" = 1 ]; then
      export WLR_BACKENDS=wayland
      if [ "${GALLIUM_DRIVER:-}" = "zink" ]; then
        export WLR_RENDERER=gles2
      else
        export WLR_RENDERER=pixman
        export LIBGL_ALWAYS_SOFTWARE=1
      fi
      cat > "$XDG_RUNTIME_DIR/phoc.ini" <<EOF
[output:WL-1]
scale = 1
EOF
    else
      export WLR_BACKENDS=x11 WLR_RENDERER=pixman
      unset MESA_LOADER_DRIVER_OVERRIDE GALLIUM_DRIVER TU_DEBUG
      export LIBGL_ALWAYS_SOFTWARE=1
      scale=1
      if [ "${width:-720}" -ge 640 ] && [ "${height:-1280}" -ge 640 ]; then scale=2; fi
      cat > "$XDG_RUNTIME_DIR/phoc.ini" <<EOF
[output:X11-1]
mode = ${width:-720}x${height:-1600}
scale = $scale
EOF
    fi
    if [ -n "${LM_BRIGHTNESS:-}" ] && [ -r /tmp/phosh_power.py ]; then
      python3 -I /tmp/phosh_power.py &
    fi
    export LM_PHOSH_BIN="$phosh_bin" LM_PARENT_DISPLAY="${DISPLAY:-}"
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
