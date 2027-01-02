#!/usr/bin/env bash
# The shipped niri config and Iro's part of it have no machine-specific values, don't overlap, and validate.
set -u
cd "$(dirname "$0")/.." || exit 1
cfg=niri/.config/niri/config.kdl    # the starter: windows, mouse and keyboard
iro=compositors/.config/iro/niri.kdl            # what Iro adds to any niri config
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

# Runs the terminal shortcut's command with stand-ins and prints what it opened.
term_key() {    # term_key CHOSEN(yes|no) SCRIPT_STATUS
    local d cmd; d=$(mktemp -d); local s="$d/h m/dotfiles/quickshell/.config/quickshell/scripts"
    mkdir -p "$s" "$d/bin" "$d/h m/.config"
    printf '#!/bin/sh\necho chosen\nexit %s\n' "$2" > "$s/default-apps.py"; printf '#!/bin/sh\necho kitty "$@"\n' > "$d/bin/kitty"
    chmod +x "$s/default-apps.py" "$d/bin/kitty"
    [ "$1" = yes ] && : > "$d/h m/.config/xdg-terminals.list"
    cmd=$(sed -n 's/^ *Mod+Return .*spawn-sh "\(.*\)"; }$/\1/p' "$iro" | sed 's/\\"/"/g')
    env -u XDG_CONFIG_HOME HOME="$d/h m" PATH="$d/bin:/usr/bin:/bin" sh -c "$cmd" | tr '\n' ' '
    rm -rf "$d"
}
term_key_ok() {
    [ "$(term_key no 0)" = "kitty --single-instance " ] && [ "$(term_key yes 0)" = "chosen " ] && [ "$(term_key yes 1)" = "chosen kitty --single-instance " ]
}

check "no absolute home paths"       '! grep -q /home/ "$cfg" "$iro"'
check "no output blocks"             '! grep -qE "^output " "$cfg" "$iro"'
check "lock shortcut uses lock.sh"   'grep -q "Super+Alt+L.*scripts/lock.sh" "$iro" && [ -x quickshell/.config/quickshell/scripts/lock.sh ]'
check "app shortcuts follow the default apps" '[ "$(grep -cE "Mod\+(B .*default-apps.py.* open browser|E .*default-apps.py.* open files|Return .*default-apps.py.* open terminal)" "$iro")" = 3 ] && [ -x quickshell/.config/quickshell/scripts/default-apps.py ]'
check "the terminal shortcut falls back to kitty" 'term_key_ok'
check "includes local.kdl"           'grep -q "^include optional=true \"local.kdl\"" "$cfg"'
check "includes theme via ~"         'grep -q "^include \"~/.cache/theme/niri.kdl\"" "$iro"'
check "includes Iro once"            '[ "$(grep -c "^include \"~/dotfiles/compositors/.config/iro/niri.kdl\"" "$cfg")" = 1 ]'
# niri adds up the startup commands of every file: one here too would open a second shell.
check "only Iro's part starts anything" '! grep -qE "^spawn" "$cfg" && [ "$(grep -c "^spawn-at-startup \"qs\"" "$iro")" = 1 ]'
keys_of() { sed -n "/^binds {/,/^}/p" "$1" | grep -oE "^    [A-Za-z0-9_+]+ .*\{" | awk "{print \$1}"; }
check "no shortcut is in both"       '[ "$(keys_of "$iro" | wc -l)" -gt 15 ] && [ -z "$({ keys_of "$cfg"; keys_of "$iro"; } | sort | uniq -d)" ]'
check "the gaps are the shell's"     'grep -qE "^    gaps $(sed -n "s/.*int windowGaps: //p" quickshell/.config/quickshell/components/Defaults.qml)\$" "$iro"'

if command -v niri >/dev/null 2>&1; then
    tmp=$(mktemp -d); home="$tmp/user name"
    mkdir -p "$home/.cache/theme" "$home/niri" "$home/dotfiles/$(dirname "$iro")"
    if [ -f "$HOME/.cache/theme/niri.kdl" ]; then cp "$HOME/.cache/theme/niri.kdl" "$home/.cache/theme/"; else echo 'layout {}' > "$home/.cache/theme/niri.kdl"; fi
    cp "$iro" "$home/dotfiles/$iro"; cp "$cfg" "$home/niri/config.kdl"; : > "$home/niri/local.kdl"
    check "niri validate (temp HOME)" 'HOME="$home" niri validate -c "$home/niri/config.kdl" >/dev/null 2>&1'
    grep -v "^include .*iro/niri.kdl" "$cfg" > "$home/niri/alone.kdl"
    check "the starter works without Iro" 'HOME="$home" niri validate -c "$home/niri/alone.kdl" >/dev/null 2>&1'
    # Every window animation style, with the theme's block swapped for it.
    styles_ok() {
        local style
        for style in grow slide ink bounce; do
            python3 -B -c 'import sys; sys.path.insert(0, "theme"); import niri_animations as n; print(n.block(sys.argv[1], "#90d5ff"))' "$style" > "$home/.cache/theme/niri.kdl" || return 1
            HOME="$home" niri validate -c "$home/niri/config.kdl" >/dev/null 2>&1 || { echo "  $style"; return 1; }
        done
    }
    check "niri validates every window animation style" 'styles_ok'
    rm -rf "$tmp"
else
    echo "SKIP niri validate (niri not installed)"
fi
exit $fail
