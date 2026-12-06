#!/usr/bin/env bash
# Step: machine-local files the desktop needs on first start.

NIRI_LOCAL="$HOME/.config/niri/local.kdl"
# btop rewrites its whole config (on upgrades and from its menu), so it is seeded once
# instead of linked into the repo. btop fills in the other options itself.
BTOP_CONF="$HOME/.config/btop/btop.conf"
# Installs from before btop had a theme are switched from btop's Default to it once; this
# file remembers that, so someone who picks Default again keeps it.
BTOP_SWITCHED="${XDG_STATE_HOME:-$HOME/.local/state}/iro/btop-theme-switched"

# Libadwaita and Qt apps take dark mode from this key (through the portal), not from
# gtk-3.0/gtk-4.0 settings.ini, and it starts as 'default', which means light.
DARK_KEY=(org.gnome.desktop.interface color-scheme)
# GTK 4 apps on Wayland take the cursor from these keys, not from settings.ini. The theme is
# the cursors package (it also holds a light version, unused for now); niri's config
# names the same one.
CURSOR_KEY=(org.gnome.desktop.interface cursor-theme)
CURSOR_THEME=Windows-11-Cursors-Concept-Dark
CURSOR_SIZE=24

# in_session CMD...: gsettings saves through dconf over the session bus. Without one (a text
# console without a user session, a container) it warns, exits 0 and saves nothing, so a
# private bus is started for it then.
in_session() {
    local -a run=()
    [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || ! command -v dbus-run-session >/dev/null 2>&1 || run=(dbus-run-session --)
    "${run[@]}" "$@" >>"${DOTS_LOG:-/dev/null}" 2>&1
}

set_apps_dark() {
    in_session sh -c 'gsettings set "$1" "$2" prefer-dark && gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark' \
        sh "${DARK_KEY[@]}"
}

set_apps_cursor() {
    in_session sh -c 'gsettings set "$1" "$2" "$3" && gsettings set org.gnome.desktop.interface cursor-size "$4"' \
        sh "${CURSOR_KEY[@]}" "$CURSOR_THEME" "$CURSOR_SIZE"
}

apps_cursor() {
    ! command -v gsettings >/dev/null 2>&1 || [ "$(gsettings get "${CURSOR_KEY[@]}" 2>/dev/null)" = "'$CURSOR_THEME'" ]
}

apps_dark() {
    ! command -v gsettings >/dev/null 2>&1 || [ "$(gsettings get "${DARK_KEY[@]}" 2>/dev/null)" = "'prefer-dark'" ]
}

wallpapers_empty() {
    [ -z "$(find "$HOME/Wallpapers" -maxdepth 1 -type f ! -name '.*' 2>/dev/null | head -n1)" ]
}

plan_configure() {
    [ -f "$NIRI_LOCAL" ] || plan_add configure "create ~/.config/niri/local.kdl (your monitor settings)"
    [ -f "$HOME/.cache/theme/niri.kdl" ] || plan_add configure "generate theme files"
    wallpapers_empty && plan_add configure "add the default wallpaper to ~/Wallpapers"
    apps_dark || plan_add configure "open apps in dark mode"
    apps_cursor || plan_add configure "use the Iro cursor in apps"
    [ -f "$BTOP_CONF" ] || plan_add configure "give btop the theme's colors and a see-through background"
    btop_on_default && plan_add configure "give btop the theme's colors"
    return 0
}

btop_on_default() {
    [ ! -e "$BTOP_SWITCHED" ] && [ -f "$BTOP_CONF" ] && grep -qx 'color_theme = "Default"' "$BTOP_CONF"
}

btop_remember_switch() {
    mkdir -p "$(dirname "$BTOP_SWITCHED")" && : >"$BTOP_SWITCHED"
}

apply_configure() {
    # niri refuses its whole config if an included file is missing, so this comes first.
    if [ ! -f "$NIRI_LOCAL" ]; then
        mkdir -p "$(dirname "$NIRI_LOCAL")"
        printf '%s\n' "// Machine-local niri settings (not tracked by git). Written by the Display settings page." >"$NIRI_LOCAL"
        ui_ok "Created ~/.config/niri/local.kdl"
    fi
    # Safe to re-run: keeps the user's saved theme choices (~/.cache/theme/state.json).
    ui_spin "Generating theme files" python3 "$DOTFILES_DIR/theme/apply.py" || return 1
    if wallpapers_empty; then
        mkdir -p "$HOME/Wallpapers"
        cp "$DOTFILES_DIR/theme/default-wallpaper.png" "$HOME/Wallpapers/"
        ui_ok "Added the default wallpaper to ~/Wallpapers"
    fi
    if [ ! -f "$BTOP_CONF" ]; then
        mkdir -p "$(dirname "$BTOP_CONF")"
        printf '%s\n' 'color_theme = "iro"' "theme_background = false" >"$BTOP_CONF"
        btop_remember_switch
        ui_ok "btop uses the theme's colors and shows the terminal's background"
    elif btop_on_default; then
        sed -i 's/^color_theme = "Default"$/color_theme = "iro"/' "$BTOP_CONF"
        btop_remember_switch
        # A running btop writes its config back when it quits; told to reload, it keeps this.
        pkill -USR2 -x -u "$(id -u)" btop 2>/dev/null
        ui_ok "btop uses the theme's colors"
    fi
    if ! apps_dark; then
        set_apps_dark
        # Checked by reading it back: gsettings exits 0 even when nothing was saved.
        if apps_dark; then ui_ok "Apps open in dark mode"
        else ui_warn "Couldn't save dark mode for apps; in Iro, run: gsettings set ${DARK_KEY[*]} prefer-dark"; fi
    fi
    if ! apps_cursor; then
        set_apps_cursor
        if apps_cursor; then ui_ok "Apps use the Iro cursor"
        else ui_warn "Couldn't save the cursor for apps; in Iro, run: gsettings set ${CURSOR_KEY[*]} $CURSOR_THEME"; fi
    fi
}
