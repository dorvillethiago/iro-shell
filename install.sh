#!/usr/bin/env bash
# Iro Shell installer (Niri + QuickShell desktop on Fedora).
# Safe to re-run: every step checks what's already done and skips it.
# Usage: ./install.sh [--dry-run] [--yes] [--accept-system] [--reconfigure] [--help]
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export IRO_DIR="${IRO_DIR:-$SCRIPT_DIR}"
# Tools installed per-user (starship) land here; make sure we can see them.
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

  --dry-run         Show what would change, then stop. Changes nothing.
  --yes             Don't ask; reuse earlier answers, defaults for the rest.
                    Never agrees to a new system-wide change on its own.
  --accept-system   Agree to system-wide changes (COPR repos, login shell)
                    without asking. Use with --yes for unattended installs.
  --reconfigure     Forget earlier answers and ask again.
  --help            Show this help.

Exit codes: 0 done (or nothing to do), 1 failed, 3 needs your consent.
EOF
}

RECONFIGURE=0
for arg in "$@"; do
    case "$arg" in
        --dry-run)       export DOTS_DRY_RUN=1 ;;
        --yes|-y)        export DOTS_ASSUME_DEFAULTS=1 ;;
        --accept-system) export DOTS_ACCEPT_SYSTEM=1 ;;
        --reconfigure)   RECONFIGURE=1 ;;
        --help|-h)       usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage >&2; exit 1 ;;
    esac
done

# shellcheck source=lib/ui.sh
source "$IRO_DIR/lib/ui.sh"

# An install from when Iro lived in ~/dotfiles moves first, and goes on from its new place.
# shellcheck source=lib/home.sh
source "$IRO_DIR/lib/home.sh"
if lives_in_old_home "$IRO_DIR"; then
    if [ "${DOTS_DRY_RUN:-0}" = 1 ]; then
        ui_info "Iro would move from ~/dotfiles to ~/.iro, with its choices, log and backups. The rest of the plan comes after that."
        exit 0
    fi
    if [ "${DOTS_EUID:-$EUID}" != 0 ]; then
        ui_header "Iro moves to ~/.iro"
        ui_info "~/dotfiles is a name people use for their own files. Iro's choices, log and backups move with it."
        ui_info "Until you restart the computer, links stay at the old names for what is running."
        if [ "${DOTS_ASSUME_DEFAULTS:-0}" != 1 ] && ! ui_confirm "Move it?" y; then ui_info "Nothing was changed."; exit 0; fi
        move_home || exit 1
        reload_shell
        ui_ok "Moved"
        unset IRO_DIR
        exec bash "$HOME/.iro/install.sh" "$@"
    fi
fi

# A dry run must not touch anything, including saved answers and the log.
if [ "${DOTS_DRY_RUN:-0}" = 1 ]; then
    real_state="${DOTS_STATE_DIR:-$HOME/.config/iro}"
    DOTS_STATE_DIR="$(mktemp -d)"; export DOTS_STATE_DIR
    [ -f "$real_state/choices" ] && cp "$real_state/choices" "$DOTS_STATE_DIR/"
    DOTS_LOG="$DOTS_STATE_DIR/install.log"; export DOTS_LOG
fi

# shellcheck source=lib/common.sh
source "$IRO_DIR/lib/common.sh"
# shellcheck source=lib/browser.sh
source "$IRO_DIR/lib/browser.sh"
for step_file in "$IRO_DIR"/lib/steps/*.sh; do
    # shellcheck disable=SC1090
    source "$step_file"
done

STEPS=(repos packages binaries fonts links configure compositor optional shell)
declare -A STEP_TITLES=(
    [repos]="Repositories" [packages]="Packages" [binaries]="Extra tools" [fonts]="Fonts"
    [links]="Config files" [configure]="First-run setup" [compositor]="Niri" [optional]="Extras" [shell]="Shell"
)

trap 'on_error $?' ERR

ui_header "Iro Shell installer"
ui_info "A Niri + QuickShell desktop that takes its colors from your wallpaper."
ui_info "Nothing changes until you confirm the summary."

if [ "${DOTS_EUID:-$EUID}" = 0 ]; then
    ui_error "Run this without sudo, as your normal user: ~/.iro/install.sh"
    ui_info "It asks for your password itself when a step needs administrator rights."
    exit 1
fi

if [ "$IRO_DIR" != "$HOME/.iro" ]; then
    ui_error "This repo must live at ~/.iro (found it at $IRO_DIR); parts of the desktop look for it there."
    exit 1
fi

preflight || exit 1

if [ "$RECONFIGURE" = 1 ] && [ -f "$DOTS_CHOICES" ]; then
    stowed="$(choices_get stowed)"
    rm -f "$DOTS_CHOICES"
    [ -n "$stowed" ] && choices_set stowed "$stowed"
fi

# ---------------------------------------------------------------- plan
CURRENT_STEP=choose
choose_browser
for step in "${STEPS[@]}"; do
    CURRENT_STEP="$step"
    "plan_$step" || exit 1
done

if [ ${#PENDING_CONSENT[@]} -gt 0 ]; then
    ui_header "Needs your consent"
    ui_info "These change your system as a whole, and --yes alone never agrees to them:"
    for key in "${PENDING_CONSENT[@]}"; do ui_info "  • $key"; done
    ui_info "Re-run without --yes to be asked, or add --accept-system to agree to all of them."
    exit 3
fi

if [ ${#PLAN[@]} -eq 0 ]; then
    ui_header "Nothing to do"
    ui_ok "Everything is already set up."
    exit 0
fi

ui_header "Here's what will happen"
for step in "${STEPS[@]}"; do
    lines=()
    for entry in "${PLAN[@]}"; do
        [ "${entry%%$'\t'*}" = "$step" ] && lines+=("${entry#*$'\t'}")
    done
    [ ${#lines[@]} -eq 0 ] && continue
    printf '\n  %s%s%s\n' "$UI_BOLD" "${STEP_TITLES[$step]}" "$UI_RESET"
    for l in "${lines[@]}"; do ui_info "  • $l"; done
done
n_links=0; n_backups=0
for entry in "${PLAN[@]}"; do
    case "${entry#*$'\t'}" in "link "*) n_links=$((n_links + 1)) ;; "back up "*) n_backups=$((n_backups + 1)) ;; esac
done
echo
ui_dim "${#PLAN[@]} changes · $n_links config packages linked · $n_backups existing files backed up first"

if [ "${DOTS_DRY_RUN:-0}" = 1 ]; then
    echo; ui_info "Dry run: nothing was changed."
    exit 0
fi

if [ "${DOTS_ASSUME_DEFAULTS:-0}" != 1 ]; then
    echo
    if ! ui_confirm "Go ahead?" y; then
        ui_info "Nothing was changed."
        exit 0
    fi
fi

# ---------------------------------------------------------------- apply
log "install started (flags: $*)"
for step in "${STEPS[@]}"; do
    CURRENT_STEP="$step"
    ui_header "${STEP_TITLES[$step]}"
    "apply_$step"
    ui_ok "Done"
done
log "install finished"

ui_header "All set"
ui_ok "Iro Shell is installed."
if [ "${BACKUP_MOVED:-0}" -gt 0 ]; then ui_info "Files that were in the way are in $(tildify "$BACKUP_DIR")."; fi
# Login screens are the user's business; just say how to start Iro either way.
if [ -e "${DOTS_DM_UNIT:-/etc/systemd/system/display-manager.service}" ]; then
    ui_info "Next: log out, pick ${UI_BOLD}Niri${UI_RESET} at your login screen, and log in."
else
    # kmscon, the text console of new Fedora 45 installs, keeps the graphics card to itself
    # unless its own launcher starts the desktop: niri would run without a picture.
    start=niri-session
    if command -v "${DOTS_KMSCON_LAUNCHER:-kmscon-launch-gui}" >/dev/null 2>&1; then start="kmscon-launch-gui niri-session"; fi
    ui_info "Next: no login screen is set up, so start Iro from a text console (tty) with: ${UI_BOLD}$start${UI_RESET}"
    ui_info "You'd type that after every restart. To pick Niri from a login screen instead, install one, e.g. Ly or GDM."
fi
ui_info "Press Super+Shift+/ for the keyboard shortcuts. Run 'iros doctor' anytime to check the setup."
