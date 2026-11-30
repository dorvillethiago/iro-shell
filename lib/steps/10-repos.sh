#!/usr/bin/env bash
# Step: enable the community COPR repositories some parts come from.
# lionheartp/Hyprland (QuickShell, awww) is required; sneexy/zen-browser only
# when Zen Browser is picked. One question covers them all; each keeps its own answer.

COPR_REQUIRED=(lionheartp/Hyprland)
ZEN_COPR="sneexy/zen-browser"

copr_key() { [ "$1" = "$ZEN_COPR" ] && printf copr_zen || printf copr_repos; }
copr_purpose() { [ "$1" = "$ZEN_COPR" ] && printf 'Zen Browser' || printf 'QuickShell and awww (required)'; }

copr_enabled() { dnf copr list 2>/dev/null | grep -x "copr.fedorainfracloud.org/$1" >/dev/null; }  # no grep -q: SIGPIPE + pipefail

wanted_coprs() {
    printf '%s\n' "${COPR_REQUIRED[@]}"
    if [ "$(choices_get opt_browser)" = zen ] && ! rpm -q zen-browser >/dev/null 2>&1; then
        printf '%s\n' "$ZEN_COPR"
    fi
    return 0
}

missing_coprs() {
    local r
    while IFS= read -r r; do copr_enabled "$r" || printf '%s\n' "$r"; done < <(wanted_coprs)
    return 0
}

plan_repos() {
    local -a missing keys=(); local r k
    mapfile -t missing < <(missing_coprs)
    [ ${#missing[@]} -eq 0 ] && return 0
    for r in "${missing[@]}"; do
        k="$(copr_key "$r")"; [[ " ${keys[*]} " == *" $k "* ]] || keys+=("$k")
    done
    ui_info "Some parts aren't in Fedora's own repos and come from community COPR repositories:"
    for r in "${missing[@]}"; do ui_dim "  • $r: $(copr_purpose "$r")"; done
    local rc=0; ask_system_many "Enable them?" "${keys[@]}" || rc=$?
    [ $rc = 2 ] && return 0   # needs consent; install.sh reports it
    for r in "${missing[@]}"; do
        if [ "$(choices_get "$(copr_key "$r")")" = yes ]; then
            plan_add repos "enable COPR $r"
        elif [ "$r" = "$ZEN_COPR" ]; then
            ui_warn "Skipping Zen Browser (its COPR wasn't enabled)."
        else
            ui_error "QuickShell (the desktop shell) is required and only available from COPR, so the install can't continue."
            ui_info "Run ./install.sh --reconfigure to be asked again."
            return 1
        fi
    done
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
        [ "$(choices_get "$(copr_key "$r")")" = yes ] || continue
        ui_spin "Enabling COPR $r" sudo dnf copr enable -y "$r" || return 1
    done
    return 0
}
