#!/usr/bin/env bash
# Step: tools not packaged in Fedora, installed per-user into ~/.local/bin.

# To update: change the version and both checksums (see docs/installer.md).
STARSHIP_VERSION="v1.27.0"
STARSHIP_SHA256_x86_64="${STARSHIP_SHA256_x86_64:-10c8eb4cb3b761d9bf59ea828444c2dab36c900b7d69a69e08814b286969df89}"
STARSHIP_SHA256_aarch64="${STARSHIP_SHA256_aarch64:-341f5cbf24699fa0b27ec88965ad25f862ea09e15d35a543fd6ffdff1d2aa00d}"

plan_binaries() {
    command -v starship >/dev/null 2>&1 && return 0
    plan_add binaries "install starship $STARSHIP_VERSION prompt into ~/.local/bin"
}

apply_binaries() {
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
