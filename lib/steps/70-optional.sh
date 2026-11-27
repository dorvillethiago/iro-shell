#!/usr/bin/env bash
# Step: optional components the user picked (web apps, Zen Browser, Zed).
# choose_optional runs before planning so the links step knows about web apps.

ZEN_COPR="sneexy/zen-browser"
ZED_INSTALLER_URL="https://zed.dev/install.sh"

choose_optional() {
    local -a items=(
        "opt_webapps|Web apps (WhatsApp, Notion… as app windows; installs Chromium)"
        "opt_zen|Zen Browser (Super+B)"
        "opt_zed|Zed editor (Super+Z)"
    )
    local entry key
    if [ "$DOTS_ASSUME_DEFAULTS" = 1 ]; then
        for entry in "${items[@]}"; do
            key="${entry%%|*}"; choices_has "$key" || choices_set "$key" no
        done
        return 0
    fi
    local -a list=() picked=()
    for entry in "${items[@]}"; do
        key="${entry%%|*}"
        if [ "$(choices_get "$key" no)" = yes ]; then list+=("$entry|on"); else list+=("$entry|off"); fi
    done
    ui_info "Optional extras:"
    ui_checklist picked "${list[@]}"
    for entry in "${items[@]}"; do
        key="${entry%%|*}"
        if [[ " ${picked[*]} " == *" $key "* ]]; then choices_set "$key" yes; else choices_set "$key" no; fi
    done
}

plan_optional() {
    if [ "$(choices_get opt_webapps no)" = yes ] && ! rpm -q chromium >/dev/null 2>&1; then
        plan_add optional "install Chromium (for web apps)"
    fi
    if [ "$(choices_get opt_zen no)" = yes ] && ! rpm -q zen-browser >/dev/null 2>&1; then
        local rc=0; ask_system copr_zen "Zen Browser comes from the community COPR $ZEN_COPR. Enable it?" || rc=$?
        case $rc in
            0) plan_add optional "enable COPR $ZEN_COPR and install Zen Browser" ;;
            1) ui_warn "Skipping Zen Browser." ;;
        esac
    fi
    if [ "$(choices_get opt_zed no)" = yes ] && ! command -v zed >/dev/null 2>&1; then
        plan_add optional "install Zed editor into ~/.local (official installer)"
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
        ui_spin "Enabling COPR $ZEN_COPR" sudo dnf copr enable -y "$ZEN_COPR" || return 1
        ui_spin "Installing Zen Browser" sudo dnf install -y zen-browser || return 1
    fi
    if [ "$(choices_get opt_zed no)" = yes ] && ! command -v zed >/dev/null 2>&1; then
        local tmp; tmp="$(mktemp)"
        ui_spin "Downloading Zed installer" curl -fsSL "$ZED_INSTALLER_URL" -o "$tmp" || { rm -f "$tmp"; return 1; }
        ui_spin "Installing Zed" sh "$tmp"; local rc=$?; rm -f "$tmp"; [ $rc = 0 ] || return 1
    fi
    return 0
}
