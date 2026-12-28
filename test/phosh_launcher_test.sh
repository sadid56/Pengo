#!/bin/sh
# Exercise launcher decisions without changing host settings or opening a display.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" XDG_RUNTIME_DIR="$tmp/runtime"
export DISPLAY=:0 GDK_BACKEND=x11 GALLIUM_DRIVER=virpipe WAYLAND_DISPLAY=stale
cat > "$tmp/phoc" <<'EOF'
#!/bin/sh
set -eu
[ "$WLR_BACKENDS:$WLR_RENDERER:$XDG_SESSION_TYPE" = x11:pixman:wayland ]
[ -z "${WAYLAND_DISPLAY:-}${GDK_BACKEND:-}${GALLIUM_DRIVER:-}" ]
[ "$1" = -C ] && [ "$3" = -E ] && [ "$4" = "/bin/sh /tmp/mobile_wayland.sh phosh-client" ] || exit 1
cat "$2"
WAYLAND_DISPLAY=wayland-7 /bin/sh scripts/runtime/mobile_wayland.sh phosh-client
EOF
printf '#!/bin/sh\necho "Screen 0: minimum 8 x 8, current $WIDTH x 1600, maximum 8192 x 8192"\n' > "$tmp/xrandr"
printf '#!/bin/sh\nexit 0\n' > "$tmp/gsettings"
cat > "$tmp/dbus-update-activation-environment" <<'EOF'
#!/bin/sh
set -eu
[ "$DISPLAY:$WAYLAND_DISPLAY:$GDK_BACKEND:$QT_QPA_PLATFORM" = ":wayland-7:wayland:wayland" ]
echo "$*" > "$XDG_RUNTIME_DIR/activation"
EOF
chmod +x "$tmp/"*
launch() { /bin/sh scripts/runtime/mobile_wayland.sh phosh "$@"; }
if (PATH="$tmp" launch --check) 2>"$tmp/error"; then exit 1; fi
grep -q 'Missing Phosh' "$tmp/error"
cat > "$tmp/phosh" <<'EOF'
#!/bin/sh
set -eu
[ "$1" = --unlocked ]
grep -q 'DISPLAY WAYLAND_DISPLAY' "$XDG_RUNTIME_DIR/activation"
[ "$GDK_BACKEND:$WAYLAND_DISPLAY" = wayland:wayland-7 ]
echo "theme=${XCURSOR_THEME:-normal}"
EOF
chmod +x "$tmp/phosh"
export EXPECTED="$tmp/phosh"
launch --check
[ ! -e "$XDG_RUNTIME_DIR" ]
WIDTH=720 launch > "$tmp/result"
grep -q '^mode = 720x1600$' "$tmp/result"
grep -q '^scale = 2$' "$tmp/result"
grep -q '^theme=default$' "$tmp/result"
[ "$(wc -c < "$XDG_RUNTIME_DIR/touch-icons/default/cursors/left_ptr")" -eq 80 ]
# A second direct launch should reuse the cursor theme without running ln.
printf '#!/bin/sh\nexit 42\n' > "$tmp/ln"
chmod +x "$tmp/ln"
WIDTH=720 launch > "$tmp/result"
grep -q '^theme=default$' "$tmp/result"
WIDTH=480 launch trackpad > "$tmp/result"
grep -q '^scale = 1$' "$tmp/result"
grep -q '^theme=normal$' "$tmp/result"
echo 'Phosh launcher checks passed'
