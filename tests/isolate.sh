#!/usr/bin/env bash
# Sourced by the test runners. Cuts the link to a running desktop: scripts under
# test call `qs ipc`, `niri msg` and `alacritty msg`, which would reach it.
unset NIRI_SOCKET ALACRITTY_SOCKET ALACRITTY_WINDOW_ID WAYLAND_DISPLAY DISPLAY
XDG_RUNTIME_DIR="$(mktemp -d)"; export XDG_RUNTIME_DIR
