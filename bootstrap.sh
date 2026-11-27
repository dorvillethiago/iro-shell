#!/usr/bin/env bash
# One-line installer:
#   curl -fsSL https://raw.githubusercontent.com/dorvillethiago/iro-shell/main/bootstrap.sh | bash
# Clones (or updates) the repo at ~/dotfiles, then runs install.sh.
# Arguments are passed through, e.g. `| bash -s -- --dry-run`.
# Everything is inside main(), called on the last line, so a partially
# downloaded script can't run half-way.

REPO_URL="${DOTS_REPO_URL:-https://github.com/dorvillethiago/iro-shell.git}"
TARGET="$HOME/dotfiles"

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
    say "git is needed to download the dotfiles."
    if ! { : </dev/tty; } 2>/dev/null; then fail "Install git first (sudo dnf install git), then re-run."; fi
    printf '  ? Install git now with sudo dnf? [y/N] '
    local ans; read -r ans </dev/tty
    case "${ans,,}" in y|yes) sudo dnf install -y git || fail "Couldn't install git." ;; *) fail "git is required." ;; esac
}

main() {
    set -euo pipefail
    printf '\n━━ Iro Shell\n'
    ensure_git
    if [ -e "$TARGET" ]; then
        local origin=""
        if [ -d "$TARGET/.git" ]; then origin="$(git -C "$TARGET" remote get-url origin 2>/dev/null || true)"; fi
        if [ -n "$origin" ] && [ "$(normalize_url "$origin")" = "$(normalize_url "$REPO_URL")" ]; then
            say "Updating ~/dotfiles…"
            git -C "$TARGET" pull --ff-only -q || fail "Couldn't update ~/dotfiles (local changes?). Resolve them, then re-run."
        else
            fail "~/dotfiles already exists and isn't this repo. Move it aside (e.g. mv ~/dotfiles ~/dotfiles.old) and re-run."
        fi
    else
        say "Downloading to ~/dotfiles…"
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
