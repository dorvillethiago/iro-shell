#!/usr/bin/env bash
# Step: machine-local files the desktop needs on first start.

NIRI_LOCAL="$HOME/.config/niri/local.kdl"

# Libadwaita and Qt apps take dark mode from this key (through the portal), not from
# gtk-3.0/gtk-4.0 settings.ini, and it starts as 'default', which means light.
DARK_KEY=(org.gnome.desktop.interface color-scheme)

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
    return 0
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
    if ! apps_dark; then
        gsettings set "${DARK_KEY[@]}" prefer-dark && gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark \
            && ui_ok "Apps open in dark mode" || ui_warn "Couldn't set dark mode for apps (gsettings failed)"
    fi
}
