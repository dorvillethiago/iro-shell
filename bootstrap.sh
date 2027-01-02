#!/usr/bin/env bash
# One-line installer:
#   curl -fsSL https://raw.githubusercontent.com/dorvillethiago/iro-shell/main/bootstrap.sh | bash
# Clones (or updates) the repo at ~/.iro, then runs install.sh.
# Arguments are passed through, e.g. `| bash -s -- --dry-run`.
# Everything is inside main(), called on the last line, so a partially
# downloaded script can't run half-way.

REPO_URL="${DOTS_REPO_URL:-https://github.com/dorvillethiago/iro-shell.git}"
TARGET="$HOME/.iro"

say()  { printf '  %s\n' "$*"; }
fail() { printf '  ✗ %s\n' "$*" >&2; exit 1; }

# normalize_url URL: host/path without scheme, user, .git or trailing slash.
normalize_url() {
    local u="$1"
    u="${u%/}"; u="${u%.git}"; u="${u%/}"
    u="${u#*://}"; u="${u#*@}"
    printf '%s' "${u/://}"
}

ensure_git() {
    command -v git >/dev/null 2>&1 && return 0
    say "git is needed to download Iro Shell."
    if ! { : </dev/tty; } 2>/dev/null; then fail "Install git first (sudo dnf install git), then re-run."; fi
    printf '  ? Install git now with sudo dnf? [Y/n] '
    local ans; read -r ans </dev/tty
    case "${ans,,}" in ''|y|yes) sudo dnf install -y git || fail "Couldn't install git." ;; *) fail "git is required." ;; esac
}

is_iro() {    # DIR: a clone of this repo
    local origin=""
    [ -d "$1/.git" ] && origin="$(git -C "$1" remote get-url origin 2>/dev/null || true)"
    [ -n "$origin" ] && [ "$(normalize_url "$origin")" = "$(normalize_url "$REPO_URL")" ]
}

main() {
    set -euo pipefail
    printf '\n━━ Iro Shell\n'
    ensure_git
    # An install from before it lived in ~/.iro: its installer moves it.
    if [ ! -e "$TARGET" ] && is_iro "$HOME/dotfiles"; then TARGET="$HOME/dotfiles"; fi
    if [ -e "$TARGET" ]; then
        if is_iro "$TARGET"; then
            say "Updating ${TARGET/#$HOME/\~}…"
            git -C "$TARGET" pull --ff-only -q || fail "Couldn't update ${TARGET/#$HOME/\~} (local changes?). Resolve them, then re-run."
        else
            fail "~/.iro already exists and isn't this repo. Move it aside (e.g. mv ~/.iro ~/.iro.old) and re-run."
        fi
    else
        say "Downloading to ~/.iro…"
        git clone -q --branch main "$REPO_URL" "$TARGET" || fail "Couldn't download $REPO_URL."
    fi

    if [ "${DOTS_BOOTSTRAP_DRY:-0}" = 1 ]; then
        say "would run: $TARGET/install.sh $*"; return 0
    fi
    # Prompts must come from the keyboard, not from the piped script.
    if { : </dev/tty; } 2>/dev/null; then
        exec bash "$TARGET/install.sh" "$@" </dev/tty
    fi
    exec bash "$TARGET/install.sh" "$@"
}

[ "${1:-}" = --source-only ] || main "$@"
