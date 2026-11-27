#!/usr/bin/env bash
# Step: optional components the user picked (web apps, Zen Browser, Zed).
# choose_optional runs before planning so the links step knows about web apps.

ZED_INSTALLER_URL="https://zed.dev/install.sh"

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
        ui_spin "Installing Zen Browser" sudo dnf install -y zen-browser || return 1
    fi
    if [ "$(choices_get opt_zed no)" = yes ] && ! command -v zed >/dev/null 2>&1; then
        local tmp; tmp="$(mktemp)"
        ui_spin "Downloading Zed installer" curl -fsSL "$ZED_INSTALLER_URL" -o "$tmp" || { rm -f "$tmp"; return 1; }
        ui_spin "Installing Zed" sh "$tmp"; local rc=$?; rm -f "$tmp"; [ $rc = 0 ] || return 1
    fi
    return 0
}
