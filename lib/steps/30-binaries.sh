#!/usr/bin/env bash
# Step: tools not packaged in Fedora, installed per-user into ~/.local/bin.

STARSHIP_INSTALLER_URL="https://starship.rs/install.sh"

plan_binaries() {
    command -v starship >/dev/null 2>&1 && return 0
    plan_add binaries "install starship prompt into ~/.local/bin"
}

apply_binaries() {
    command -v starship >/dev/null 2>&1 && return 0
    mkdir -p "$HOME/.local/bin"
    local tmp; tmp="$(mktemp)"
    ui_spin "Downloading starship installer" curl -fsSL "$STARSHIP_INSTALLER_URL" -o "$tmp" || { rm -f "$tmp"; return 1; }
    ui_spin "Installing starship" sh "$tmp" -y -b "$HOME/.local/bin"
    local rc=$?; rm -f "$tmp"; return $rc
}
