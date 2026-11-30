#!/usr/bin/env bash
# The web browser: which one the user picked, and whether the system has a default.
# Super+B opens the default one (quickshell/.config/quickshell/scripts/default-apps.py).
# opt_browser: keep | firefox | zen | none

# app_dirs: folders that hold .desktop files, one per line.
app_dirs() {
    if [ -n "${DOTS_APP_DIRS:-}" ]; then printf '%s\n' "$DOTS_APP_DIRS"; return; fi
    printf '%s\n' "$HOME/.local/share/applications" "$HOME/.local/share/flatpak/exports/share/applications" \
        /usr/local/share/applications /usr/share/applications /var/lib/flatpak/exports/share/applications
}

app_exists() {
    local d
    while IFS= read -r d; do [ -e "$d/$1" ] && return 0; done < <(app_dirs)
    return 1
}

# has_browser: is any web browser installed?
has_browser() {
    local d f
    while IFS= read -r d; do
        for f in "$d"/*.desktop; do
            [ -f "$f" ] || continue
            if grep -E '^MimeType=(.*;)?x-scheme-handler/https(;|$)' "$f" >/dev/null 2>&1 &&
                grep -E '^Categories=(.*;)?WebBrowser(;|$)' "$f" >/dev/null 2>&1; then return 0; fi
        done
    done < <(app_dirs)
    return 1
}

# browser_default_set: has the user set a default browser that is still installed?
browser_default_set() {
    local f ids id
    for f in "$HOME/.config/niri-mimeapps.list" "$HOME/.config/mimeapps.list"; do
        [ -f "$f" ] || continue
        ids="$(awk -F= '/^\[/ { on = ($0 == "[Default Applications]") } on && $1 == "x-scheme-handler/https" { print $2 }' "$f")"
        while IFS= read -r id; do
            [ -n "$id" ] && app_exists "$id" && return 0
        done <<<"${ids//;/$'\n'}"
    done
    return 1
}

browser_package() { case "$1" in firefox) printf firefox ;; zen) printf zen-browser ;; esac; }
browser_name()    { case "$1" in firefox) printf Firefox ;; zen) printf 'Zen Browser' ;; esac; }

# browser_desktop_id PICK: its installed desktop file, or nothing.
browser_desktop_id() {
    local id
    local -a ids=()
    case "$1" in firefox) ids=(org.mozilla.firefox.desktop firefox.desktop) ;; zen) ids=(zen-browser.desktop) ;; esac
    for id in "${ids[@]}"; do app_exists "$id" && { printf '%s' "$id"; return 0; }; done
    return 0
}

# browser_to_install: the picked browser if it's missing and may be installed, else nothing.
browser_to_install() {
    local pick pkg; pick="$(choices_get opt_browser none)"; pkg="$(browser_package "$pick")"
    [ -n "$pkg" ] || return 0
    rpm -q "$pkg" >/dev/null 2>&1 && return 0
    [ "$pick" = zen ] && [ "$(choices_get copr_zen no)" != yes ] && return 0
    printf '%s' "$pick"
}

# browser_to_set_default: desktop id of the picked, installed browser when no default is set.
browser_to_set_default() {
    browser_default_set && return 0
    browser_desktop_id "$(choices_get opt_browser none)"
}

set_default_browser() {
    local type
    for type in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do
        gio mime "$type" "$1" || return 1
    done
}

# browser_suggestion: the saved answer, else one from before this question existed
# (opt_zen), else what's there, else Firefox.
browser_suggestion() {
    if choices_has opt_browser; then choices_get opt_browser
    elif [ "$(choices_get opt_zen)" = yes ]; then printf zen
    elif has_browser; then printf keep
    elif [ "$(choices_get opt_zen)" = no ]; then printf none
    else printf firefox; fi
}

choose_browser() {
    local pick; pick="$(browser_suggestion)"
    if [ "$DOTS_ASSUME_DEFAULTS" != 1 ]; then
        local -a items=()
        if has_browser; then items+=("keep|Keep the one I have")
        elif [ "$pick" = keep ]; then pick=firefox; fi
        items+=("firefox|Firefox" "zen|Zen Browser (from a community COPR repository)" "none|None, I'll install one myself")
        ui_info "Web browser (Super+B opens your default one):"
        ui_choose pick "$pick" "${items[@]}"
    fi
    choices_set opt_browser "$pick"
}
