#!/usr/bin/env bash
# Step: optional components the user picked (a web browser, web apps, Vesktop).
# choose_optional runs before planning so the links step knows about web apps.

choose_optional() {
    choose_browser
    local -a items=(
        "opt_webapps|Web apps (WhatsApp, Notion, Figma as app windows; installs Chromium for Figma)|off"
        "opt_vesktop|Discord in the theme's colors and glass (installs Vesktop from Flathub)|off"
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

VESKTOP_ID=dev.vencord.Vesktop
vesktop_installed() { command -v flatpak >/dev/null 2>&1 && flatpak info "$VESKTOP_ID" >/dev/null 2>&1; }

plan_optional() {
    if [ "$(choices_get opt_vesktop no)" = yes ] && ! vesktop_installed; then
        plan_add optional "install Vesktop (Discord) from Flathub, for you only"
    fi
    # WhatsApp and Notion run in Firefox, a base package; Figma still in Chromium
    if [ "$(choices_get opt_webapps no)" = yes ] && ! rpm -q chromium >/dev/null 2>&1; then
        plan_add optional "install Chromium (for web apps)"
    fi
    local fox; fox="$(firefox_lib)"
    if [ "$(choices_get opt_webapps no)" = yes ]; then
        live_theme_current "$fox" iro-webapps || other_startup_script "$fox" iro-webapps ||
            plan_add optional "let web apps change colors without a restart (two files in Firefox's folder)"
    elif live_theme_present "$fox" iro-webapps; then
        plan_add optional "take the web apps' theme out of Firefox's folder"
    fi
    local pick id; pick="$(browser_to_install)"; id="$(browser_to_set_default)"
    if [ -n "$pick" ]; then
        plan_add optional "install $(browser_name "$pick")"
        browser_default_set || plan_add optional "make it the default browser"
    elif [ -n "$id" ]; then
        plan_add optional "make $(browser_name "$(choices_get opt_browser)") the default browser"
    fi
    if zen_wanted && ! live_theme_current "$(zen_lib)" iro-zen && ! other_startup_script "$(zen_lib)" iro-zen; then
        plan_add optional "let Zen change colors without a restart (two files in Zen's folder)"
    fi
    return 0
}

# zen_wanted: is Zen there, or about to be installed?
zen_wanted() { [ -f "$(zen_lib)/application.ini" ] || [ "$(browser_to_install)" = zen ]; }

apply_optional() {
    if [ "$(choices_get opt_webapps no)" = yes ]; then
        if ! rpm -q chromium >/dev/null 2>&1; then
            ui_spin "Installing Chromium" sudo dnf install -y chromium || return 1
        fi
        local fox; fox="$(firefox_lib)"
        if live_theme_current "$fox" iro-webapps; then
            :
        elif other_startup_script "$fox" iro-webapps; then
            ui_warn "Firefox already runs another startup script, so web apps change colors only when they restart."
        else
            ui_spin "Letting web apps change colors without a restart" install_live_theme "$fox" iro-webapps || return 1
        fi
        ui_spin "Creating web app launchers" "$HOME/.local/bin/webapp" sync || return 1
    elif live_theme_present "$(firefox_lib)" iro-webapps; then
        ui_spin "Taking the web apps' theme out of Firefox's folder" remove_live_theme "$(firefox_lib)" iro-webapps || return 1
    fi
    # Vesktop for this user only: no sudo, and Flathub is added for this user if missing.
    # The theme engine themes it once it's installed, before its first start.
    if [ "$(choices_get opt_vesktop no)" = yes ] && ! vesktop_installed; then
        if ! command -v flatpak >/dev/null 2>&1; then
            ui_spin "Installing Flatpak" sudo dnf install -y flatpak || return 1
        fi
        ui_spin "Adding Flathub" flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
        ui_spin "Installing Vesktop" flatpak install --user -y --noninteractive flathub "$VESKTOP_ID" || return 1
        ui_spin "Giving Vesktop the theme" python3 "$DOTFILES_DIR/theme/apply.py" || return 1
    fi
    local pick id; pick="$(browser_to_install)"
    if [ -n "$pick" ]; then
        ui_spin "Installing $(browser_name "$pick")" sudo dnf install -y "$(browser_package "$pick")" || return 1
    fi
    id="$(browser_to_set_default)"
    if [ -n "$id" ]; then
        ui_spin "Setting the default browser" set_default_browser "$id" || return 1
    fi
    # After the browser: Zen may have just been installed. Then the theme engine runs again,
    # to take its CSS out of Zen's profiles, where it would win over the live one.
    local zen; zen="$(zen_lib)"
    if [ -f "$zen/application.ini" ] && ! live_theme_current "$zen" iro-zen; then
        if other_startup_script "$zen" iro-zen; then
            ui_warn "Zen already runs another startup script, so it changes colors only when it restarts."
        else
            ui_spin "Letting Zen change colors without a restart" install_live_theme "$zen" iro-zen || return 1
            ui_spin "Giving Zen the theme" python3 "$DOTFILES_DIR/theme/apply.py" || return 1
        fi
    fi
    return 0
}
