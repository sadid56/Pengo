#!/usr/bin/env bash
set -eu
export LM_LITE_CONFIG="$PWD/native/lite/rc.xml"
G_DEBUG=fatal-criticals build/lm-lite &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for i in {1..60}; do
  xwininfo -root -tree > build/lite-windows
  if grep -q '"Lite dock"' build/lite-windows && grep -q '"Linux Mobile Lite"' build/lite-windows; then
    sleep 1
    kill -0 "$pid"
    xwininfo -root -tree | grep -E '"Lite dock"|"Linux Mobile Lite"'
    xprop -root _NET_SUPPORTING_WM_CHECK | grep 'window id'
    xprop -name 'Lite dock' _NET_WM_STRUT | grep -E '0, 0, 0, [1-9]'
    exit 0
  fi
  sleep .2
done
exit 1
