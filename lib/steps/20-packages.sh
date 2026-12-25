#!/usr/bin/env bash
# Step: install the dnf packages listed in packages/fedora.txt.

# read_package_list FILE: package names, without comments or blank lines.
read_package_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^[[:space:]]*$/d' "$1"; }

missing_packages() {
    local p
    while IFS= read -r p; do
        rpm -q "$p" >/dev/null 2>&1 || printf '%s\n' "$p"
    done < <(read_package_list "$DOTFILES_DIR/packages/fedora.txt")
}

plan_packages() {
    local -a missing; mapfile -t missing < <(missing_packages)
    [ ${#missing[@]} -eq 0 ] && return 0
    plan_add packages "install ${#missing[@]} packages: ${missing[*]}"
}

apply_packages() {
    local -a missing; mapfile -t missing < <(missing_packages)
    [ ${#missing[@]} -eq 0 ] && return 0
    ui_spin "Installing ${#missing[@]} packages (this can take a while)" sudo dnf install -y "${missing[@]}" || return 1
    # Fedora starts a new PipeWire at the next login; Iro may be started in this one, and would have no sound.
    systemctl --user start pipewire.socket pipewire-pulse.socket >>"${DOTS_LOG:-/dev/null}" 2>&1 || true
}
