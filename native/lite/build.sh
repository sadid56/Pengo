#!/usr/bin/env bash
set -eu
mkdir -p build
cc -Os -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -Werror=implicit-function-declaration \
  native/lite/shell.c -o build/lm-lite $(pkg-config --cflags --libs gtk+-3.0 libwnck-3.0 gio-unix-2.0 x11)
