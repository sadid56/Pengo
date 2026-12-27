#!/data/data/com.termux/files/usr/bin/bash
# Invoked with bash -c through Termux's permission-checked RUN_COMMAND service.
set -euo pipefail
mode=$1
export CLASSPATH=$2 LM_X11_LIBRARY=$3
case "$mode" in
  xfce) packages=(xfce4 xfce4-terminal) ;;
  weston) packages=(weston) ;;
  *) exit 2 ;;
esac
cd "$HOME"
export TMPDIR="$PREFIX/tmp"
export XDG_RUNTIME_DIR="$TMPDIR/linux-mobile"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
exec 8>"$XDG_RUNTIME_DIR/session.lock"
flock -n 8 || { echo 'A Linux Mobile session is already running.'; exit 1; }
if [[ ! -f "$HOME/.linux-mobile-$mode-v1" ]] || ! command -v xdpyinfo >/dev/null; then
  pkg install -y x11-repo
  pkg update -y
  pkg install -y dbus xkeyboard-config xorg-xkbcomp xorg-xauth xorg-xdpyinfo mesa "${packages[@]}"
  pkg install -y mesa-vulkan-icd-freedreno vulkan-tools mesa-demos || echo 'Optional GPU tools unavailable.'
  touch "$HOME/.linux-mobile-$mode-v1"
fi
export DISPLAY=:7 XKB_CONFIG_ROOT="$PREFIX/share/X11/xkb"
export XAUTHORITY="$XDG_RUNTIME_DIR/Xauthority"
umask 077
touch "$XAUTHORITY"
xauth add "$DISPLAY" . "$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
env -u LD_PRELOAD -u LD_LIBRARY_PATH /system/bin/app_process / com.termux.x11.CmdEntryPoint \
  "$DISPLAY" -nolisten tcp -auth "$XAUTHORITY" >"$XDG_RUNTIME_DIR/server.log" 2>&1 8>&- &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for i in {1..80}; do
  xdpyinfo >/dev/null 2>&1 && break
  kill -0 "$server" 2>/dev/null || break
  sleep .15
done
xdpyinfo >/dev/null 2>&1 || { tail -30 "$XDG_RUNTIME_DIR/server.log"; exit 1; }
export LIBGL_ALWAYS_SOFTWARE=1
if [[ "$4" != software ]] && timeout 8 vulkaninfo --summary 2>/dev/null | grep -i turnip >/dev/null; then
  if timeout 8 env -u LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER=zink MESA_LOADER_DRIVER_OVERRIDE=zink glxinfo -B >"$XDG_RUNTIME_DIR/renderer.log" 2>&1 &&
      grep -i 'OpenGL renderer.*zink' "$XDG_RUNTIME_DIR/renderer.log" | grep -Eiv 'llvmpipe|lavapipe|softpipe'; then
    unset LIBGL_ALWAYS_SOFTWARE
    export GALLIUM_DRIVER=zink MESA_LOADER_DRIVER_OVERRIDE=zink
  fi
fi
echo "Renderer: ${GALLIUM_DRIVER:-software}. Opening desktop…"
am start -n dev.linuxmobile.app/com.termux.x11.MainActivity 8>&- ||
  echo 'Open Embedded X11 in Linux Mobile if the display does not appear.'
if [[ "$mode" == weston ]]; then
  dbus-run-session -- weston --backend=x11-backend.so --fullscreen --socket=wayland-lm 8>&-
else
  dbus-run-session -- xfce4-session 8>&-
fi
