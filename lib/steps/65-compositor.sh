#!/usr/bin/env bash
# Step: niri's config uses Iro. That config is the user's: Iro writes a starter where there is
# none, adds one line to one that is there, and leaves it alone from then on. What Iro brings is
# in ~/.config/iro/niri.kdl, a link into this repo.
# After `configure`: niri refuses a config whose theme files aren't there yet.

NIRI_DIR="$HOME/.config/niri"
NIRI_CONFIG="$NIRI_DIR/config.kdl"
NIRI_STARTER="$DOTFILES_DIR/niri/.config/niri/config.kdl"
NIRI_DEFAULT="${DOTS_NIRI_DEFAULT:-/usr/share/doc/niri/default-config.kdl}"
# The starter names the repo's file, so that it still works where it is linked itself, as installs
# before this step had it. Copies name the link, which stays the same wherever the file goes.
# shellcheck disable=SC2088  # niri expands the ~
IRO_IN_REPO='include "~/dotfiles/compositors/.config/iro/niri.kdl"'
IRO_LINE='include optional=true "~/.config/iro/niri.kdl"'
IRO_COMMENT="// Iro Shell. Where a shortcut is also set above, Iro's wins; set it below this to keep yours."
MONITORS_LINE='include optional=true "~/.config/niri/local.kdl"    // Settings, Display'

# niri_config_state -> linked | none | ready | starts-qs | default | own
niri_config_state() {
    if [ -e "$NIRI_CONFIG" ] && [ "$(readlink -f "$NIRI_CONFIG")" = "$(readlink -f "$NIRI_STARTER")" ]; then echo linked
    elif [ ! -e "$NIRI_CONFIG" ]; then echo none
    elif niri_uses_iro; then echo ready
    elif grep -qE '^[[:space:]]*spawn(-sh)?-at-startup +"(qs|quickshell)"' "$NIRI_CONFIG"; then echo starts-qs
    elif cmp -s "$NIRI_CONFIG" "$NIRI_DEFAULT"; then echo default
    else echo own; fi
}

niri_uses_iro() { grep -qE '^[[:space:]]*include .*iro/niri\.kdl"' "$NIRI_CONFIG" 2>/dev/null; }

# niri_keys FILE: its shortcuts, one a line, Super written as Mod.
niri_keys() {
    sed -n '/^[[:space:]]*binds[[:space:]]*{/,/^}/p' "$1" |
        sed -nE 's/^[[:space:]]*(([A-Za-z0-9_]+\+)*[A-Za-z0-9_]+)[[:space:]].*\{.*/\1/p' |
        sed -e '/^binds$/d' -e 's/Super+/Mod+/' | sort -u
}
niri_clashes() {
    comm -12 <(niri_keys "$NIRI_CONFIG") <(niri_keys "$DOTFILES_DIR/compositors/.config/iro/niri.kdl") | paste -sd' ' -
}

plan_compositor() {
    local clashes
    case "$(niri_config_state)" in
        linked)  plan_add compositor "make ~/.config/niri/config.kdl your own file, no longer a link into Iro" ;;
        none)    plan_add compositor "write a niri config to start from: ~/.config/niri/config.kdl" ;;
        default) plan_add compositor "replace niri's default config with Iro's starter (kept in ~/.dotfiles-backup)" ;;
        own)     plan_add compositor "add Iro to your niri config: two lines at its end (a copy is kept in ~/.dotfiles-backup)"
                 clashes="$(niri_clashes)"
                 [ -z "$clashes" ] || plan_add compositor "these shortcuts of yours become Iro's: $clashes" ;;
        starts-qs)
            ui_warn "Your niri config starts QuickShell itself, so Iro wasn't added: two shells would open."
            ui_info "To use Iro, replace that line in ~/.config/niri/config.kdl with: $IRO_LINE" ;;
    esac
    return 0
}

# niri_write_starter FILE
niri_write_starter() {
    { printf '%s\n' "// This file is yours: Iro wrote it once and won't change it again." "//"
      awk -v from="$IRO_IN_REPO" -v to="$IRO_LINE" '$0 == from { $0 = to } { print }' "$NIRI_STARTER"; } >"$1" &&
        grep -qxF "$IRO_LINE" "$1"
}

apply_compositor() {
    local state new; state="$(niri_config_state)"
    case "$state" in
        linked)
            if [ "$(readlink -f "$NIRI_DIR")" = "$(readlink -f "$(dirname "$NIRI_STARTER")")" ]; then
                # The whole folder is a link into the repo, and what else is in it (local.kdl, the
                # monitors) lies there too. Copied, so that nothing is lost if this stops halfway.
                new="$(mktemp -d "$HOME/.config/.niri.XXXXXX")" || return 1
                cp -a "$NIRI_DIR/." "$new/" && niri_write_starter "$new/config.kdl" || { rm -rf "$new"; return 1; }
                if mv --exchange -T "$new" "$NIRI_DIR" 2>/dev/null; then rm "$new"
                else rm "$NIRI_DIR" && mv -T "$new" "$NIRI_DIR" || return 1; fi
            else
                new="$(mktemp "$NIRI_DIR/.config.kdl.XXXXXX")" || return 1
                niri_write_starter "$new" && chmod 644 "$new" && mv -T "$new" "$NIRI_CONFIG" || { rm -f "$new"; return 1; }
            fi
            choices_set niri_config starter
            ui_ok "~/.config/niri/config.kdl is yours now" ;;
        none|default)
            if [ -e "$NIRI_CONFIG" ] || [ -L "$NIRI_CONFIG" ]; then backup_path .config/niri/config.kdl
            elif [ -L "$NIRI_DIR" ] && [ ! -e "$NIRI_DIR" ]; then backup_path .config/niri; fi
            mkdir -p "$NIRI_DIR" && niri_write_starter "$NIRI_CONFIG" || return 1
            choices_set niri_config starter
            ui_ok "Wrote ~/.config/niri/config.kdl" ;;
        own) niri_add_iro || return 1 ;;
    esac
}

niri_add_iro() {
    local before valid=0
    log "adding Iro to ~/.config/niri/config.kdl"
    ensure_backup_dir
    before="$BACKUP_DIR/.config/niri/config.kdl"
    mkdir -p "$(dirname "$before")" && cp -p "$NIRI_CONFIG" "$before" || return 1
    if command -v niri >/dev/null 2>&1 && niri validate -c "$NIRI_CONFIG" >/dev/null 2>&1; then valid=1; fi
    {   # the file may end without a line break
        [ -z "$(tail -c1 "$NIRI_CONFIG")" ] || echo
        printf '%s\n' "$IRO_COMMENT" "$IRO_LINE"
        grep -qE '^[[:space:]]*include .*local\.kdl"' "$before" || printf '%s\n' "$MONITORS_LINE"
    } >>"$NIRI_CONFIG"
    if [ $valid = 1 ] && ! niri validate -c "$NIRI_CONFIG" >>"$DOTS_LOG" 2>&1; then
        cat "$before" >"$NIRI_CONFIG"
        ui_error "niri refuses your config with Iro in it, so it was left as it was."
        return 1
    fi
    choices_set niri_config own
    ui_ok "Added Iro to your niri config (the one before is in $(tildify "$BACKUP_DIR"))"
    # The guide on the wallpaper names the starter's shortcuts, which aren't this user's.
    if ! grep -qs '"key_guide"' "$DOTS_STATE_DIR/settings.json"; then
        python3 "$DOTFILES_DIR/settings/settings.py" set key_guide=false >>"$DOTS_LOG" 2>&1 || true
    fi
}

# Uninstalling, before backups are put back: a config that was the user's loses Iro's lines, and
# the starter, without a terminal shortcut of its own, makes room for theirs or niri's default.
niri_leave_iro() {
    local new
    if [ "$(niri_config_state)" = linked ]; then
        if [ -L "$NIRI_DIR" ]; then rm "$NIRI_DIR"; else rm "$NIRI_CONFIG"; fi
        return
    fi
    niri_uses_iro || return 0
    if [ "$(choices_get niri_config)" = starter ]; then
        mv "$NIRI_CONFIG" "$NIRI_CONFIG.iro" && ui_info "Your niri config was made for Iro: it is now ~/.config/niri/config.kdl.iro"
    else
        new="$(grep -vxF -e "$IRO_COMMENT" -e "$IRO_LINE" -e "$MONITORS_LINE" "$NIRI_CONFIG")"
        printf '%s\n' "$new" >"$NIRI_CONFIG" && ui_ok "Took Iro out of your niri config"
    fi
}
