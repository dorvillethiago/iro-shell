#!/usr/bin/env bash
# The shipped niri config has no machine-specific values and validates.
set -u
cd "$(dirname "$0")/.." || exit 1
cfg=niri/.config/niri/config.kdl
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

# Runs the terminal shortcut's command with stand-ins and prints what it opened.
term_key() {    # term_key CHOSEN(yes|no) SCRIPT_STATUS
    local d cmd; d=$(mktemp -d); local s="$d/h m/dotfiles/quickshell/.config/quickshell/scripts"
    mkdir -p "$s" "$d/bin" "$d/h m/.config"
    printf '#!/bin/sh\necho chosen\nexit %s\n' "$2" > "$s/default-apps.py"; printf '#!/bin/sh\necho alacritty\n' > "$d/bin/alacritty"
    chmod +x "$s/default-apps.py" "$d/bin/alacritty"
    [ "$1" = yes ] && : > "$d/h m/.config/xdg-terminals.list"
    cmd=$(sed -n 's/^ *Mod+Return .*spawn-sh "\(.*\)"; }$/\1/p' "$cfg" | sed 's/\\"/"/g')
    env -u XDG_CONFIG_HOME HOME="$d/h m" PATH="$d/bin:/usr/bin:/bin" sh -c "$cmd" | tr '\n' ' '
    rm -rf "$d"
}
term_key_ok() {
    [ "$(term_key no 0)" = "alacritty " ] && [ "$(term_key yes 0)" = "chosen " ] && [ "$(term_key yes 1)" = "chosen alacritty " ]
}

check "no absolute home paths"       '[ "$(grep -c /home/ "$cfg")" = 0 ]'
check "no output blocks"             '[ "$(grep -cE "^output " "$cfg")" = 0 ]'
check "lock shortcut uses lock.sh"   'grep -q "Super+Alt+L.*scripts/lock.sh" "$cfg" && [ -x quickshell/.config/quickshell/scripts/lock.sh ]'
check "app shortcuts follow the default apps" '[ "$(grep -cE "Mod\+(B .*default-apps.py.* open browser|E .*default-apps.py.* open files|Return .*default-apps.py.* open terminal)" "$cfg")" = 3 ] && [ -x quickshell/.config/quickshell/scripts/default-apps.py ]'
check "the terminal shortcut falls back to Alacritty" 'term_key_ok'
check "includes local.kdl"           'grep -q "^include \"local.kdl\"" "$cfg"'
check "includes theme via ~"         'grep -q "^include \"~/.cache/theme/niri.kdl\"" "$cfg"'

if command -v niri >/dev/null 2>&1; then
    tmp=$(mktemp -d); home="$tmp/user name"
    mkdir -p "$home/.cache/theme" "$home/niri"
    if [ -f "$HOME/.cache/theme/niri.kdl" ]; then cp "$HOME/.cache/theme/niri.kdl" "$home/.cache/theme/"; else echo 'layout {}' > "$home/.cache/theme/niri.kdl"; fi
    cp "$cfg" "$home/niri/config.kdl"; : > "$home/niri/local.kdl"
    check "niri validate (temp HOME)" 'HOME="$home" niri validate -c "$home/niri/config.kdl" >/dev/null 2>&1'
    # Every window animation style, at a speed that is and isn't 1, with the theme's block swapped for it.
    styles_ok() {
        local style speed
        for style in grow slide ink bounce; do for speed in 1.0 0.6; do
            python3 -B -c 'import sys; sys.path.insert(0, "theme"); import niri_animations as n; print(n.block(sys.argv[1], float(sys.argv[2]), "#90d5ff"))' "$style" "$speed" > "$home/.cache/theme/niri.kdl" || return 1
            HOME="$home" niri validate -c "$home/niri/config.kdl" >/dev/null 2>&1 || { echo "  $style at $speed"; return 1; }
        done; done
    }
    check "niri validates every window animation style" 'styles_ok'
    rm -rf "$tmp"
else
    echo "SKIP niri validate (niri not installed)"
fi
exit $fail
