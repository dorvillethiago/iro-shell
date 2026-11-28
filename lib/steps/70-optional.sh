#!/usr/bin/env bash
# Step: optional components the user picked (web apps, Zen Browser, Zed).
# choose_optional runs before planning so the links step knows about web apps.

# Zed updates itself once installed; this pins what the installer puts down.
# To update: change the version and both checksums (see docs/installer.md).
ZED_VERSION="v1.28.1"
ZED_SHA256_x86_64="${ZED_SHA256_x86_64:-9c3fc4cbe533e72c8d0e864a62be2b88d69cc44b9f52cd25d4c21d054dda3742}"
ZED_SHA256_aarch64="${ZED_SHA256_aarch64:-fc75d18f98fe07c62c079e8745fd723cd4654860b5db170772855bc1b8d05b48}"

# install_zed TARBALL: the same layout Zed's own install script creates.
install_zed() {
    local app="$HOME/.local/zed.app" desktop="$HOME/.local/share/applications/dev.zed.Zed.desktop"
    rm -rf "$app" &&
        mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" &&
        tar -xzf "$1" -C "$HOME/.local" &&
        ln -sf "$app/bin/zed" "$HOME/.local/bin/zed" &&
        cp "$app/share/applications/dev.zed.Zed.desktop" "$desktop" &&
        sed -i -e "s|Icon=zed|Icon=$app/share/icons/hicolor/512x512/apps/zed.png|g" -e "s|Exec=zed|Exec=$app/bin/zed|g" "$desktop"
}

choose_optional() {
    local -a items=(
        "opt_webapps|Web apps (WhatsApp, Notion… as app windows; installs Chromium)|off"
        "opt_zen|Zen Browser (Super+B)|on"
        "opt_zed|Zed editor (Super+Z)|on"
    )
    local entry key
    if [ "$DOTS_ASSUME_DEFAULTS" = 1 ]; then
        for entry in "${items[@]}"; do
            key="${entry%%|*}"
            if ! choices_has "$key"; then
                if [ "${entry##*|}" = on ]; then choices_set "$key" yes; else choices_set "$key" no; fi
            fi
        done
        return 0
    fi
    local -a list=() picked=()
    for entry in "${items[@]}"; do
        key="${entry%%|*}"
        local def="${entry##*|}" label="${entry%|*}"
        if [ "$(choices_get "$key" "$([ "$def" = on ] && echo yes || echo no)")" = yes ]; then list+=("$label|on"); else list+=("$label|off"); fi
    done
    ui_info "Optional extras:"
    ui_checklist picked "${list[@]}"
    for entry in "${items[@]}"; do
        entry="${entry%|*}"
        key="${entry%%|*}"
        if [[ " ${picked[*]} " == *" $key "* ]]; then choices_set "$key" yes; else choices_set "$key" no; fi
    done
}

plan_optional() {
    if [ "$(choices_get opt_webapps no)" = yes ] && ! rpm -q chromium >/dev/null 2>&1; then
        plan_add optional "install Chromium (for web apps)"
    fi
    if [ "$(choices_get opt_zen no)" = yes ] && [ "$(choices_get copr_zen no)" = yes ] && ! rpm -q zen-browser >/dev/null 2>&1; then
        plan_add optional "install Zen Browser"
    fi
    if [ "$(choices_get opt_zed no)" = yes ] && ! command -v zed >/dev/null 2>&1; then
        plan_add optional "install Zed editor $ZED_VERSION into ~/.local"
    fi
    return 0
}

apply_optional() {
    if [ "$(choices_get opt_webapps no)" = yes ]; then
        if ! rpm -q chromium >/dev/null 2>&1; then
            ui_spin "Installing Chromium" sudo dnf install -y chromium || return 1
        fi
        ui_spin "Creating web app launchers" "$HOME/.local/bin/webapp" sync || return 1
    fi
    if [ "$(choices_get opt_zen no)" = yes ] && [ "$(choices_get copr_zen no)" = yes ] && ! rpm -q zen-browser >/dev/null 2>&1; then
        ui_spin "Installing Zen Browser" sudo dnf install -y zen-browser || return 1
    fi
    if [ "$(choices_get opt_zed no)" = yes ] && ! command -v zed >/dev/null 2>&1; then
        local arch; arch="$(machine_arch)" || return 1
        local sum="ZED_SHA256_$arch" tmp; tmp="$(mktemp -d)"
        fetch_verified "Zed $ZED_VERSION" \
            "https://github.com/zed-industries/zed/releases/download/$ZED_VERSION/zed-linux-$arch.tar.gz" \
            "${!sum}" "$tmp/zed.tar.gz" &&
            ui_spin "Installing Zed" install_zed "$tmp/zed.tar.gz"
        local rc=$?; rm -rf "$tmp"; [ $rc = 0 ] || return 1
    fi
    return 0
}
