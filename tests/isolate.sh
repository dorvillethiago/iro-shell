#!/usr/bin/env bash
# Sourced by the test runners. Cuts the link to a running desktop: scripts under
# test call `qs ipc`, `niri msg` and `alacritty msg`, which would reach it.
unset NIRI_SOCKET ALACRITTY_SOCKET ALACRITTY_WINDOW_ID WAYLAND_DISPLAY DISPLAY
export DBUS_SESSION_BUS_ADDRESS=disabled:   # or notify-send shows up on it
# Everything a run creates goes into one folder, removed when it ends. The tests make
# thousands of temp folders, enough to fill /tmp.
DOTS_TEST_TMP="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${DOTS_TEST_TMP:?}"' EXIT
export TMPDIR="$DOTS_TEST_TMP"
XDG_RUNTIME_DIR="$(mktemp -d)"; export XDG_RUNTIME_DIR
