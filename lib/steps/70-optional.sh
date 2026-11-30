#!/usr/bin/env bash
# Step: optional components the user picked (a web browser, web apps).
# choose_optional runs before planning so the links step knows about web apps.

choose_optional() {
    choose_browser
    local -a items=(
        "opt_webapps|Web apps (WhatsApp, Notion… as app windows; installs Chromium)|off"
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
    local pick id; pick="$(browser_to_install)"; id="$(browser_to_set_default)"
    if [ -n "$pick" ]; then
        plan_add optional "install $(browser_name "$pick")"
        browser_default_set || plan_add optional "make it the default browser"
    elif [ -n "$id" ]; then
        plan_add optional "make $(browser_name "$(choices_get opt_browser)") the default browser"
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
    local pick id; pick="$(browser_to_install)"
    if [ -n "$pick" ]; then
        ui_spin "Installing $(browser_name "$pick")" sudo dnf install -y "$(browser_package "$pick")" || return 1
    fi
    id="$(browser_to_set_default)"
    if [ -n "$id" ]; then
        ui_spin "Setting the default browser" set_default_browser "$id" || return 1
    fi
    return 0
}
