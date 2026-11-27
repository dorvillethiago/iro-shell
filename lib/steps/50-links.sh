#!/usr/bin/env bash
# Step: link config packages into $HOME with GNU Stow.
# Anything in the way is moved to ~/.dotfiles-backup/<timestamp>/ first (with a
# MANIFEST that `dots uninstall` uses to restore). Hand-made links into this repo
# (which stow refuses to adopt) are replaced by stow-owned ones.

CORE_PACKAGES=(alacritty fastfetch gtk niri quickshell zsh dots)
# Optional: webapps (stowed with --no-folding when the user picks web apps).
# Owner-only packages (claude, .zed) are deliberately never listed here.

BACKUP_DIR=""

selected_packages() {
    printf '%s\n' "${CORE_PACKAGES[@]}"
    [ "$(choices_get opt_webapps no)" = yes ] && printf '%s\n' webapps
    return 0
}

stow_flags() { [ "$1" = webapps ] && printf '%s' --no-folding; }

# package_files PKG: files of a package, relative to the package root.
package_files() {
    (cd "$DOTFILES_DIR/$1" && find . \( -name __pycache__ -prune \) -o \( -type f -o -type l \) -print | sed 's|^\./||' | sort)
}

# classify_target PKG RELPATH -> ok | relink:<rel> | backup:<rel> | free
# Looks at the target and each ancestor (shallowest first) under $HOME.
classify_target() {
    local pkg="$1" rel="$2" partial="" part resolved expected
    local IFS='/'
    for part in $rel; do
        partial="${partial:+$partial/}$part"
        local p="$HOME/$partial"
        if [ -L "$p" ]; then
            resolved="$(readlink -f "$p")"
            expected="$(readlink -f "$DOTFILES_DIR/$pkg/$partial")"
            if [ "$resolved" = "$expected" ]; then
                case "$(readlink "$p")" in
                    /*) printf 'relink:%s\n' "$partial" ;;   # absolute: stow won't own it
                    *)  printf 'ok\n' ;;
                esac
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

plan_links() {
    local action arg
    while IFS=$'\t' read -r action arg; do
        case "$action" in
            backup) plan_add links "back up $arg" ;;
            relink) plan_add links "replace hand-made link $arg" ;;
            stow)   plan_add links "link $arg" ;;
        esac
    done < <(link_actions)
    return 0
}

ensure_backup_dir() {
    if [ -z "$BACKUP_DIR" ]; then
        BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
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
    log "backed up ~/$1 -> $BACKUP_DIR/$1"
}

# relink_path RELPATH: drop a hand-made absolute link so stow can create its own.
relink_path() {
    ensure_backup_dir
    printf 'relinked\t%s\t%s\n' "$1" "$(readlink "$HOME/$1")" >>"$BACKUP_DIR/MANIFEST"
    rm "$HOME/$1"
    log "removed hand-made link ~/$1"
}

apply_links() {
    local action arg pkg
    local -a to_stow=()
    while IFS=$'\t' read -r action arg; do
        case "$action" in
            backup) backup_path "$arg" ;;
            relink) relink_path "$arg" ;;
            stow)   to_stow+=("$arg") ;;
        esac
    done < <(link_actions)
    [ -n "$BACKUP_DIR" ] && ui_ok "Existing files backed up to ${BACKUP_DIR/#$HOME/~}"
    [ "${DOTS_TEST_STOP_AFTER_BACKUP:-0}" = 1 ] && return 0

    for pkg in "${to_stow[@]}"; do
        # shellcheck disable=SC2046
        ui_spin "Linking $pkg" stow $(stow_flags "$pkg") -d "$DOTFILES_DIR" -t "$HOME" "$pkg" || return 1
    done
    # Verify: every selected package is now fully linked.
    while IFS= read -r pkg; do
        # shellcheck disable=SC2046
        if ! stow -n $(stow_flags "$pkg") -d "$DOTFILES_DIR" -t "$HOME" "$pkg" >>"$DOTS_LOG" 2>&1; then
            ui_error "Linking $pkg left conflicts behind."
            return 1
        fi
    done < <(selected_packages)
    choices_set stowed "$(selected_packages | paste -sd, -)"
}
