#!/usr/bin/env bash
# Step: make zsh the login shell (asked, since it changes system user settings).

login_shell() { getent passwd "${USER:-$(id -un)}" | cut -d: -f7; }

plan_shell() {
    case "$(login_shell)" in */zsh) return 0 ;; esac
    local rc=0; ask_system chsh_zsh "Make zsh your default shell? (The terminal uses zsh either way.)" || rc=$?
    [ $rc = 0 ] && plan_add shell "make zsh your login shell"
    return 0
}

apply_shell() {
    case "$(login_shell)" in */zsh) return 0 ;; esac
    [ "$(choices_get chsh_zsh no)" = yes ] || return 0
    ui_spin "Making zsh your login shell" sudo chsh -s "$(command -v zsh)" "${USER:-$(id -un)}"
}
