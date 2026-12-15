#!/usr/bin/env bash
# Shared installer state: paths, flags, preflight checks, saved choices,
# consent handling, the change plan, and error reporting.
# Requires lib/ui.sh to be sourced first for anything that prints.

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
DOTS_STATE_DIR="${DOTS_STATE_DIR:-$HOME/.config/dotfiles}"
DOTS_CHOICES="$DOTS_STATE_DIR/choices"
DOTS_LOG="${DOTS_LOG:-$HOME/.cache/dotfiles/install.log}"
DOTS_OS_RELEASE="${DOTS_OS_RELEASE:-/etc/os-release}"
DOTS_OSTREE_MARKER="${DOTS_OSTREE_MARKER:-/run/ostree-booted}"
DOTS_EUID="${DOTS_EUID:-$EUID}"
DOTS_MIN_FEDORA=44   # oldest release the QuickShell COPR builds for
DOTS_ASSUME_DEFAULTS="${DOTS_ASSUME_DEFAULTS:-0}"   # --yes
DOTS_ACCEPT_SYSTEM="${DOTS_ACCEPT_SYSTEM:-0}"       # --accept-system
DOTS_DRY_RUN="${DOTS_DRY_RUN:-0}"                   # --dry-run

PLAN=()             # "step<TAB>description" lines, filled by plan_* functions
PENDING_CONSENT=()  # system-wide changes that still need the user's yes
CURRENT_STEP=""

# ---------------------------------------------------------------- logging

# tildify PATH: show $HOME as ~ (bash would expand a literal ~ in ${x/#$HOME/~}).
tildify() {
    case "$1" in
        "$HOME")   printf '~' ;;
        "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
        *)         printf '%s' "$1" ;;
    esac
}

log() {
    mkdir -p "$(dirname "$DOTS_LOG")"
    printf '[%s] %s\n' "$(date '+%F %T')" "$*" >>"$DOTS_LOG"
}

# on_error STATUS: ERR-trap handler. Plain-English message, then exit.
on_error() {
    local status="${1:-1}"
    ui_error "Step '${CURRENT_STEP:-setup}' failed (exit $status)."
    ui_error "Details are in $DOTS_LOG — fix the problem and re-run; finished steps are skipped."
    exit 1
}

# ---------------------------------------------------------------- downloads
# Anything fetched from outside Fedora's repos is pinned to a version and a SHA-256.

# machine_arch: x86_64 or aarch64, the architectures with pinned downloads.
machine_arch() {
    local arch="${DOTS_ARCH:-$(uname -m)}"
    case "$arch" in
        x86_64|aarch64) printf '%s' "$arch" ;;
        *) ui_error "No pinned download for this architecture ($arch)."; return 1 ;;
    esac
}

# fetch_verified LABEL URL SHA256 DEST: download, and discard it unless the checksum matches.
fetch_verified() {
    local label="$1" url="$2" want="$3" dest="$4"
    ui_spin "Downloading $label" curl -fsSL "$url" -o "$dest" || return 1
    if ! printf '%s  %s\n' "$want" "$dest" | sha256sum --check --status; then
        ui_error "$label: the download doesn't match its expected checksum, so it wasn't installed."
        log "checksum mismatch for $url: expected $want, got $(sha256sum "$dest" | cut -d' ' -f1)"
        rm -f "$dest"
        return 1
    fi
}

# ---------------------------------------------------------------- preflight

has_tty() { { : <"${DOTS_TTY:-/dev/tty}"; } 2>/dev/null; }

preflight() {
    if [ "$DOTS_EUID" = 0 ]; then
        ui_error "Run this without sudo, as your normal user. It asks for your password when needed."
        return 1
    fi
    local id="" version=0
    if [ -r "$DOTS_OS_RELEASE" ]; then
        # shellcheck source=/dev/null
        id="$(. "$DOTS_OS_RELEASE" && printf '%s' "${ID:-}")"
        # shellcheck source=/dev/null
        version="$(. "$DOTS_OS_RELEASE" && printf '%s' "${VERSION_ID:-0}")"
    fi
    if [ "$id" != fedora ]; then
        ui_error "Fedora only for now (detected: ${id:-unknown})."
        ui_info "Needed on other distros: niri, quickshell, alacritty, stow, swaybg, starship, zsh, Nerd Fonts."
        return 1
    fi
    if [[ "$version" =~ ^[0-9]+$ ]] && [ "$version" -lt "$DOTS_MIN_FEDORA" ]; then
        ui_error "Needs Fedora $DOTS_MIN_FEDORA or newer (this is Fedora $version). Upgrade first: https://docs.fedoraproject.org/en-US/quick-docs/upgrading-fedora-offline/"
        return 1
    fi
    if [ -e "$DOTS_OSTREE_MARKER" ]; then
        ui_error "Fedora Atomic (Silverblue, Kinoite, …) isn't supported: packages need rpm-ostree there."
        return 1
    fi
    if [ "$DOTS_ASSUME_DEFAULTS" != 1 ] && ! has_tty; then
        ui_error "No terminal to ask questions on. Re-run in a terminal, or add --yes to use saved/default answers."
        return 1
    fi
    if ! curl -fsS --max-time 5 -o /dev/null https://copr.fedorainfracloud.org >/dev/null 2>&1; then
        ui_error "No internet connection (couldn't reach copr.fedorainfracloud.org)."
        return 1
    fi
    if [ "$DOTS_DRY_RUN" != 1 ]; then
        ui_info "Some steps need administrator rights; sudo may ask for your password once."
        if ! sudo -v; then
            ui_error "sudo failed. Your user needs sudo rights to install packages."
            return 1
        fi
        sudo_keepalive
    fi
    return 0
}

# Refresh the sudo timestamp in the background until this shell exits.
sudo_keepalive() {
    local parent=$$
    ( while kill -0 "$parent" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) >/dev/null 2>&1 &
    SUDO_KEEPALIVE_PID=$!
    trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT
}

# ---------------------------------------------------------------- choices

choices_has() { [ -f "$DOTS_CHOICES" ] && grep -q "^$1=" "$DOTS_CHOICES"; }

choices_get() {
    local v
    if choices_has "$1"; then
        v="$(grep "^$1=" "$DOTS_CHOICES" | tail -n1)"
        printf '%s' "${v#*=}"
    else
        printf '%s' "${2:-}"
    fi
}

# choices_set KEY VALUE (atomic replace of the key's line)
choices_set() {
    mkdir -p "$DOTS_STATE_DIR"
    local tmp="$DOTS_CHOICES.tmp.$$"
    { [ -f "$DOTS_CHOICES" ] && grep -v "^$1=" "$DOTS_CHOICES"; printf '%s=%s\n' "$1" "$2"; } >"$tmp"
    mv "$tmp" "$DOTS_CHOICES"
}

# ask_user KEY PROMPT DEFAULT(y|n) -> 0 yes / 1 no. For user-level options.
ask_user() {
    local key="$1" prompt="$2" def="${3:-n}"
    if choices_has "$key"; then [ "$(choices_get "$key")" = yes ]; return; fi
    local ans
    if [ "$DOTS_ASSUME_DEFAULTS" = 1 ]; then
        [ "$def" = y ] && ans=yes || ans=no
    elif ui_confirm "$prompt" "$def"; then ans=yes; else ans=no; fi
    choices_set "$key" "$ans"
    [ "$ans" = yes ]
}

# ask_system KEY PROMPT -> 0 yes / 1 no / 2 needs consent (under --yes).
# For system-wide changes: --yes alone never says yes to something new.
ask_system() {
    local key="$1" prompt="$2"
    case "$(choices_get "$key")" in
        yes) return 0 ;;
        no)  [ "$DOTS_ACCEPT_SYSTEM" = 1 ] || return 1 ;;  # respect an earlier "no" (install.sh --reconfigure re-asks)
    esac
    if [ "$DOTS_ACCEPT_SYSTEM" = 1 ]; then choices_set "$key" yes; return 0; fi
    if [ "$DOTS_ASSUME_DEFAULTS" = 1 ]; then
        PENDING_CONSENT+=("$key")
        return 2
    fi
    if ui_confirm "$prompt" n; then choices_set "$key" yes; return 0; fi
    choices_set "$key" no
    return 1
}

# ask_system_many PROMPT KEY... -> 0 asked/answered, 2 needs consent (under --yes).
# One question for several system-wide changes; each key keeps its own answer,
# so the caller checks `choices_get KEY` afterwards. Saved answers aren't re-asked.
ask_system_many() {
    local prompt="$1" k; shift
    local -a ask=()
    for k in "$@"; do
        case "$(choices_get "$k")" in
            yes) ;;
            no)  [ "$DOTS_ACCEPT_SYSTEM" = 1 ] && ask+=("$k") ;;
            *)   ask+=("$k") ;;
        esac
    done
    [ ${#ask[@]} -eq 0 ] && return 0
    if [ "$DOTS_ACCEPT_SYSTEM" = 1 ]; then
        for k in "${ask[@]}"; do choices_set "$k" yes; done; return 0
    fi
    if [ "$DOTS_ASSUME_DEFAULTS" = 1 ]; then PENDING_CONSENT+=("${ask[@]}"); return 2; fi
    local ans=no
    ui_confirm "$prompt" n && ans=yes
    for k in "${ask[@]}"; do choices_set "$k" "$ans"; done
    return 0
}

# ---------------------------------------------------------------- plan

plan_add() { PLAN+=("$1"$'\t'"$2"); }

# ----- the live theme (theme/firefox): two files in a browser's own folder -----
# The browser runs NAME.cfg at startup (defaults/pref/NAME.js names it): Firefox as
# iro-webapps, for the web apps' profiles (webapp then stops linking their CSS), and Zen
# as iro-zen, for all its profiles (zen.py then keeps its CSS out of them). Both are
# theme/firefox/iro.cfg, which looks at the theme's CSS and swaps it when it changes.

# firefox_lib: Firefox's folder (where the package puts it), or the usual one before it's installed.
firefox_lib() {
    if [ -n "${DOTS_FIREFOX_LIB:-}" ]; then echo "$DOTS_FIREFOX_LIB"; return; fi
    local d
    for d in /usr/lib64/firefox /usr/lib/firefox; do
        [ -f "$d/application.ini" ] && { echo "$d"; return; }
    done
    echo /usr/lib64/firefox
}

# zen_lib: Zen's folder (the zen-browser package's).
zen_lib() { echo "${DOTS_ZEN_LIB:-/opt/zen}"; }

# live_theme_files NAME: "source<TAB>destination under the browser's folder", the script before its pref.
live_theme_files() {
    printf '%s\t%s\n' "$DOTFILES_DIR/theme/firefox/iro.cfg" "$1.cfg" \
        "$DOTFILES_DIR/theme/firefox/$1.js" "defaults/pref/$1.js"
}

# same_contents A B: no cmp, which a minimal Fedora lacks (diffutils); the x keeps final newlines
same_contents() {
    [ -f "$1" ] && [ -f "$2" ] && [ "$(cat -- "$1"; echo x)" = "$(cat -- "$2"; echo x)" ]
}

# live_theme_current LIB NAME, live_theme_present LIB NAME
live_theme_current() {
    local src dst
    while IFS=$'\t' read -r src dst; do same_contents "$src" "$1/$dst" || return 1; done < <(live_theme_files "$2")
}
live_theme_present() { [ -e "$1/$2.cfg" ] || [ -e "$1/defaults/pref/$2.js" ]; }

# other_startup_script LIB NAME: does something else already give the browser a startup
# script? It runs one only, so Iro's stays out then.
other_startup_script() {
    local f
    for f in "$1"/defaults/pref/*.js; do
        [ -f "$f" ] && [ "${f##*/}" != "$2.js" ] && grep -q 'general\.config\.filename' "$f" && return 0
    done
    return 1
}

# install_live_theme LIB NAME, remove_live_theme LIB NAME
install_live_theme() {
    local src dst
    [ -f "$1/application.ini" ] || return 1
    while IFS=$'\t' read -r src dst; do sudo install -D -m 0644 "$src" "$1/$dst" || return 1; done < <(live_theme_files "$2")
}
remove_live_theme() { sudo rm -f "$1/defaults/pref/$2.js" "$1/$2.cfg"; }
