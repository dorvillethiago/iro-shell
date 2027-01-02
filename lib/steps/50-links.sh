#!/usr/bin/env bash
# Step: link config packages into $HOME with GNU Stow.
# Anything in the way is moved to ~/.iro-backup/<timestamp>/ first (with a
# MANIFEST that `iros uninstall` uses to restore). Hand-made links into this repo
# (which stow refuses to adopt) are replaced by stow-owned ones.

# shellcheck source=../home.sh
source "$(dirname "${BASH_SOURCE[0]}")/../home.sh"

CORE_PACKAGES=(kitty fastfetch gtk niri compositors quickshell zsh iros apps cursors yazi nvim gh-dash webapps)
# compositors, kitty, apps, webapps, cursors, yazi, nvim and gh-dash are stowed with --no-folding: other programs write to
# their folders (theme/folder_icons.py to ~/.local/share/icons, `ya pkg` to
# ~/.config/yazi, `kitten themes` to ~/.config/kitty, Neovim plugins to ~/.local/share/nvim/site), and a folded one would put
# those files in the repo.

BACKUP_DIR=""
BACKUP_MOVED=0      # files moved aside this run
BACKUP_RELINKED=0   # hand-made links replaced this run
# Folders other apps share. If one is a symlink to elsewhere, stow can't link
# inside it, and moving it aside would hide every other app's files: refuse.
SHARED_DIRS=(.config .local .local/bin .local/share .local/share/applications .local/share/nvim .local/share/nvim/site)

# Links from packages Iro no longer has; an update takes away the ones it made.
RETIRED_LINKS=(alacritty/.config/alacritty alacritty/.config/alacritty/alacritty.toml)

# retired_links: those still there and pointing into this repo, relative to $HOME.
retired_links() {
    local entry rel
    for entry in "${RETIRED_LINKS[@]}"; do
        rel="${entry#*/}"
        if [ -L "$HOME/$rel" ] && [ "$(readlink -m "$HOME/$rel")" = "$(readlink -m "$IRO_DIR/$entry")" ]; then
            printf '%s\n' "$rel"
        fi
    done
    return 0
}

selected_packages() { printf '%s\n' "${CORE_PACKAGES[@]}"; }

stow_flags() { case "$1" in compositors|kitty|apps|webapps|cursors|yazi|nvim|gh-dash) printf '%s' --no-folding ;; esac; }

# package_files PKG: files of a package, relative to the package root. Not niri's config: that is
# copied, not linked (65-compositor.sh, niri/.stow-local-ignore).
package_files() {
    (cd "$IRO_DIR/$1" && find . \( -name __pycache__ -prune \) -o \( -type f -o -type l \) -print | sed 's|^\./||' |
        { if [ "$1" = niri ]; then grep -vE '^(\.config/|\.stow-local-ignore$)'; else cat; fi; } | sort)
}

is_shared_dir() { local d; for d in "${SHARED_DIRS[@]}"; do [ "$d" = "$1" ] && return 0; done; return 1; }

# classify_target PKG RELPATH -> ok | relink:<rel> | backup:<rel> | blocked:<rel> | free
# Looks at the target and each ancestor (shallowest first) under $HOME.
classify_target() {
    local pkg="$1" rel="$2" partial="" part resolved expected
    local IFS='/'
    for part in $rel; do
        partial="${partial:+$partial/}$part"
        local p="$HOME/$partial"
        if [ -L "$p" ]; then
            # || true: readlink -f fails on links whose parent dirs are gone (dangling).
            resolved="$(readlink -f "$p" 2>/dev/null || true)"
            expected="$(readlink -f "$IRO_DIR/$pkg/$partial" 2>/dev/null || true)"
            if [ -n "$resolved" ] && [ "$resolved" = "$expected" ]; then
                case "$(readlink "$p")" in
                    /*) printf 'relink:%s\n' "$partial" ;;   # absolute: stow won't own it
                    *)  printf 'ok\n' ;;
                esac
            elif is_shared_dir "$partial"; then
                printf 'blocked:%s\n' "$partial"
            else
                printf 'backup:%s\n' "$partial"
            fi
            return
        fi
        if [ ! -e "$p" ]; then printf 'free\n'; return; fi
        if [ ! -d "$p" ] || [ "$partial" = "$rel" ]; then
            printf 'backup:%s\n' "$partial"; return
        fi
    done
    printf 'free\n'
}

# link_actions: unique "action<TAB>relpath" lines for every selected package,
# plus "stow<TAB>pkg" for packages that aren't fully linked yet.
link_actions() {
    local pkg rel c
    declare -A seen=()
    while IFS= read -r pkg; do
        local needs=0
        while IFS= read -r rel; do
            c="$(classify_target "$pkg" "$rel")"
            case "$c" in
                ok) ;;
                free) needs=1 ;;
                *) needs=1
                   if [ -z "${seen[$c]:-}" ]; then seen[$c]=1; printf '%s\t%s\n' "${c%%:*}" "${c#*:}"; fi ;;
            esac
        done < <(package_files "$pkg")
        if [ $needs = 1 ]; then printf 'stow\t%s\n' "$pkg"; fi
    done < <(selected_packages)
    return 0
}

# report_blocked RELPATH: explain a shared folder we won't touch.
report_blocked() {
    ui_error "~/$1 is a link to $(readlink "$HOME/$1"). Stow can't put links inside a linked folder, and moving it would hide other apps' files."
    ui_info "Replace the link with a real folder (e.g. rm ~/$1 && cp -a \"$(readlink -f "$HOME/$1" 2>/dev/null || readlink "$HOME/$1")\" ~/$1), then re-run."
}

plan_links() {
    local action arg blocked=0
    while IFS=$'\t' read -r action arg; do
        case "$action" in
            blocked) report_blocked "$arg"; blocked=1 ;;
            backup) plan_add links "back up $arg" ;;
            relink) plan_add links "replace hand-made link $arg" ;;
            stow)   plan_add links "link $arg" ;;
        esac
    done < <(link_actions)
    while IFS= read -r arg; do plan_add links "remove the old link $arg"; done < <(retired_links; old_names)
    return $blocked
}

ensure_backup_dir() {
    if [ -z "$BACKUP_DIR" ]; then
        BACKUP_DIR="$HOME/.iro-backup/$(date +%Y%m%d-%H%M%S)"
        mkdir -p "$BACKUP_DIR"
        touch "$BACKUP_DIR/MANIFEST"
    fi
}

# backup_path RELPATH: move $HOME/RELPATH into the backup dir.
backup_path() {
    ensure_backup_dir
    mkdir -p "$(dirname "$BACKUP_DIR/$1")"
    mv "$HOME/$1" "$BACKUP_DIR/$1"
    printf 'moved\t%s\n' "$1" >>"$BACKUP_DIR/MANIFEST"
    BACKUP_MOVED=$((BACKUP_MOVED + 1))
    log "backed up ~/$1 -> $BACKUP_DIR/$1"
}

# relink_path RELPATH: drop a hand-made absolute link so stow can create its own.
relink_path() {
    ensure_backup_dir
    printf 'relinked\t%s\t%s\n' "$1" "$(readlink "$HOME/$1")" >>"$BACKUP_DIR/MANIFEST"
    rm "$HOME/$1"
    BACKUP_RELINKED=$((BACKUP_RELINKED + 1))
    log "removed hand-made link ~/$1"
}

apply_links() {
    local action arg pkg
    local -a to_stow=() actions=()
    mapfile -t actions < <(link_actions)
    for action in "${actions[@]}"; do
        if [ "${action%%$'\t'*}" = blocked ]; then report_blocked "${action#*$'\t'}"; return 1; fi
    done
    for action in "${actions[@]}"; do
        IFS=$'\t' read -r action arg <<<"$action"
        case "$action" in
            backup) backup_path "$arg" ;;
            relink) relink_path "$arg" ;;
            stow)   to_stow+=("$arg") ;;
        esac
    done
    if [ "$BACKUP_MOVED" -gt 0 ]; then
        ui_ok "$BACKUP_MOVED file$([ "$BACKUP_MOVED" = 1 ] || echo s) backed up to $(tildify "$BACKUP_DIR")"
    fi
    if [ "$BACKUP_RELINKED" -gt 0 ]; then
        ui_ok "Replaced $BACKUP_RELINKED hand-made link$([ "$BACKUP_RELINKED" = 1 ] || echo s) (recorded so 'iros uninstall' can restore them)"
    fi
    [ "${DOTS_TEST_STOP_AFTER_BACKUP:-0}" = 1 ] && return 0

    while IFS= read -r arg; do
        rm "$HOME/$arg" || return 1
        ui_ok "Removed the old link ~/$arg"
    done < <(retired_links; old_names)

    for pkg in "${to_stow[@]}"; do
        # shellcheck disable=SC2046
        ui_spin "Linking $pkg" stow $(stow_flags "$pkg") -d "$IRO_DIR" -t "$HOME" "$pkg" || return 1
    done
    # systemd can outlive a logout, and `apps` has a setting for it: have it read that now.
    if [ ${#to_stow[@]} -gt 0 ]; then systemctl --user daemon-reload >>"$DOTS_LOG" 2>&1 || true; fi
    # Verify: every selected package is now fully linked.
    while IFS= read -r pkg; do
        # shellcheck disable=SC2046
        if ! stow -n $(stow_flags "$pkg") -d "$IRO_DIR" -t "$HOME" "$pkg" >>"$DOTS_LOG" 2>&1; then
            ui_error "Linking $pkg left conflicts behind."
            return 1
        fi
    done < <(selected_packages)
    choices_set stowed "$(selected_packages | paste -sd, -)"
}
