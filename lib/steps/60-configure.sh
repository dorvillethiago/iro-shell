#!/usr/bin/env bash
# Step: machine-local files the desktop needs on first start.

NIRI_LOCAL="$HOME/.config/niri/local.kdl"

wallpapers_empty() {
    [ -z "$(find "$HOME/Wallpapers" -maxdepth 1 -type f ! -name '.*' 2>/dev/null | head -n1)" ]
}

plan_configure() {
    [ -f "$NIRI_LOCAL" ] || plan_add configure "create ~/.config/niri/local.kdl (your monitor settings)"
    [ -f "$HOME/.cache/theme/niri.kdl" ] || plan_add configure "generate theme files"
    wallpapers_empty && plan_add configure "add the default wallpaper to ~/Wallpapers"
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
}
