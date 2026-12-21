#!/usr/bin/env bash
# Step: tools not packaged in Fedora, installed per-user into ~/.local/bin.

# To update: change the version and both checksums (see docs/installer.md).
STARSHIP_VERSION="v1.27.0"
STARSHIP_SHA256_x86_64="${STARSHIP_SHA256_x86_64:-10c8eb4cb3b761d9bf59ea828444c2dab36c900b7d69a69e08814b286969df89}"
STARSHIP_SHA256_aarch64="${STARSHIP_SHA256_aarch64:-341f5cbf24699fa0b27ec88965ad25f862ea09e15d35a543fd6ffdff1d2aa00d}"
YAZI_VERSION="v26.9.1"
YAZI_SHA256_x86_64="${YAZI_SHA256_x86_64:-9b9c39decccf8cb0ff53a7d637d38f8a79d93bbd0099f4ea9c619ef6bb392f5d}"
YAZI_SHA256_aarch64="${YAZI_SHA256_aarch64:-dd569daecaae914185f295634109295ccd25c1b42b02eb89a74f651970024f2e}"
LUTGEN_VERSION="v1.1.1"
LUTGEN_SHA256_x86_64="${LUTGEN_SHA256_x86_64:-10610beeae51b3308b01d93be6c998dbda42c887c6ad85e4e22dd12ce6a21ba0}"
LUTGEN_SHA256_aarch64="${LUTGEN_SHA256_aarch64:-e83cd315aa98d9e8240ceddda5530d7b1952a00f2785f35ea8b736ef50542689}"

plan_binaries() {
    command -v starship >/dev/null 2>&1 || plan_add binaries "install starship $STARSHIP_VERSION prompt into ~/.local/bin"
    command -v yazi >/dev/null 2>&1 || plan_add binaries "install yazi $YAZI_VERSION file manager into ~/.local/bin"
    command -v lutgen >/dev/null 2>&1 || plan_add binaries "install lutgen $LUTGEN_VERSION wallpaper themer into ~/.local/bin"
    return 0
}

install_starship() {
    command -v starship >/dev/null 2>&1 && return 0
    local arch; arch="$(machine_arch)" || return 1
    local sum="STARSHIP_SHA256_$arch" tmp; tmp="$(mktemp -d)"
    fetch_verified "starship $STARSHIP_VERSION" \
        "https://github.com/starship/starship/releases/download/$STARSHIP_VERSION/starship-$arch-unknown-linux-musl.tar.gz" \
        "${!sum}" "$tmp/starship.tar.gz" &&
        mkdir -p "$HOME/.local/bin" &&
        ui_spin "Installing starship" tar -xzf "$tmp/starship.tar.gz" -C "$HOME/.local/bin" starship
    local rc=$?; rm -rf "$tmp"; return $rc
}

# The file manager behind Super+E. Its config and colors are the yazi package.
install_yazi() {
    command -v yazi >/dev/null 2>&1 && return 0
    local arch; arch="$(machine_arch)" || return 1
    local sum="YAZI_SHA256_$arch" dir="yazi-$arch-unknown-linux-musl" tmp; tmp="$(mktemp -d)"
    fetch_verified "yazi $YAZI_VERSION" \
        "https://github.com/sxyazi/yazi/releases/download/$YAZI_VERSION/$dir.zip" \
        "${!sum}" "$tmp/yazi.zip" &&
        mkdir -p "$HOME/.local/bin" &&
        ui_spin "Installing yazi" unzip -o -j -q "$tmp/yazi.zip" "$dir/yazi" "$dir/ya" -d "$HOME/.local/bin"
    local rc=$?; rm -rf "$tmp"; return $rc
}

# Recolors wallpapers to match the active curated theme palette.
install_lutgen() {
    command -v lutgen >/dev/null 2>&1 && return 0
    local arch; arch="$(machine_arch)" || return 1
    local sum="LUTGEN_SHA256_$arch" bin="lutgen-cli-$LUTGEN_VERSION-$arch-unknown-linux-gnu" tmp; tmp="$(mktemp -d)"
    fetch_verified "lutgen $LUTGEN_VERSION" \
        "https://github.com/ozwaldorf/lutgen-rs/releases/download/lutgen-$LUTGEN_VERSION/$bin" \
        "${!sum}" "$tmp/lutgen" &&
        mkdir -p "$HOME/.local/bin" &&
        install -m 755 "$tmp/lutgen" "$HOME/.local/bin/lutgen"
    local rc=$?; rm -rf "$tmp"; return $rc
}

apply_binaries() { install_starship && install_yazi && install_lutgen; }
