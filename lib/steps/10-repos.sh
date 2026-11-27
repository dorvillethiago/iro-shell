#!/usr/bin/env bash
# Step: enable the COPR repository that ships QuickShell and awww.

COPR_REPOS=(lionheartp/Hyprland)

copr_enabled() { dnf copr list 2>/dev/null | grep -x "copr.fedorainfracloud.org/$1" >/dev/null; }  # no grep -q: SIGPIPE + pipefail

missing_coprs() {
    local r
    for r in "${COPR_REPOS[@]}"; do copr_enabled "$r" || printf '%s\n' "$r"; done
}

plan_repos() {
    local -a missing; mapfile -t missing < <(missing_coprs)
    [ ${#missing[@]} -eq 0 ] && return 0
    ui_info "QuickShell (the desktop shell) and awww (wallpapers) aren't in Fedora's own repos. They come from this community COPR repository:"
    local r; for r in "${missing[@]}"; do ui_dim "  • $r"; done
    local rc=0; ask_system copr_repos "Enable it?" || rc=$?
    case $rc in
        0) for r in "${missing[@]}"; do plan_add repos "enable COPR $r"; done ;;
        1) ui_error "QuickShell (the desktop shell) is required and only available from COPR, so the install can't continue."
           ui_info "Run ./install.sh --reconfigure to be asked again."
           return 1 ;;
        2) : ;;  # needs consent; install.sh reports it
    esac
    return 0
}

apply_repos() {
    local -a missing; mapfile -t missing < <(missing_coprs)
    [ ${#missing[@]} -eq 0 ] && return 0
    if ! rpm -q dnf5-plugins >/dev/null 2>&1; then
        ui_spin "Installing dnf plugins (for COPR)" sudo dnf install -y dnf5-plugins || return 1
    fi
    local r
    for r in "${missing[@]}"; do
        ui_spin "Enabling COPR $r" sudo dnf copr enable -y "$r" || return 1
    done
}
