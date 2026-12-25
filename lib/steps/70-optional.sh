#!/usr/bin/env bash
# Step: the web browser the user picked, and launchers for web apps they already have.
# choose_browser (lib/browser.sh) asks before planning, so the repos step knows about Zen.

plan_optional() {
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
    if [ -f "$HOME/.local/share/webapps/apps.json" ]; then
        ui_spin "Updating web app launchers" "$HOME/.local/bin/webapp" sync || return 1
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
