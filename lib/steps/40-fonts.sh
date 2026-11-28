#!/usr/bin/env bash
# Step: JetBrainsMono Nerd Font, per-user. Fedora's jetbrains-mono-fonts lacks
# the icon glyphs (see docs/fonts-and-glyphs.md).

NERD_FONT_FAMILY="JetBrainsMono Nerd Font"
# To update: change the version and the checksum (see docs/installer.md).
NERD_FONT_VERSION="v3.5.1"
NERD_FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/$NERD_FONT_VERSION/JetBrainsMono.zip"
NERD_FONT_SHA256="${NERD_FONT_SHA256:-fab782a66f7d3019da64f6572db9fc5d3a4bcb19f9fa13e2d8a62e3693d6396e}"
NERD_FONT_DIR_NAME="JetBrainsMonoNF"

# No `grep -q`: it exits early, fc-list gets SIGPIPE, and pipefail turns a match into failure.
nerd_font_installed() { fc-list 2>/dev/null | grep -F "$NERD_FONT_FAMILY" >/dev/null; }

plan_fonts() {
    nerd_font_installed && return 0
    plan_add fonts "install $NERD_FONT_FAMILY into ~/.local/share/fonts"
}

apply_fonts() {
    nerd_font_installed && return 0
    local dir="$HOME/.local/share/fonts/$NERD_FONT_DIR_NAME" tmp
    tmp="$(mktemp -d)"
    fetch_verified "$NERD_FONT_FAMILY $NERD_FONT_VERSION" "$NERD_FONT_URL" "$NERD_FONT_SHA256" "$tmp/font.zip" || { rm -rf "$tmp"; return 1; }
    mkdir -p "$dir"
    ui_spin "Installing $NERD_FONT_FAMILY" unzip -o -q "$tmp/font.zip" -d "$dir" || { rm -rf "$tmp"; return 1; }
    rm -rf "$tmp"
    ui_spin "Refreshing font cache" fc-cache -f "$dir"
}
