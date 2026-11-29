#!/usr/bin/env bash
# The shipped niri config has no machine-specific values and validates.
set -u
cd "$(dirname "$0")/.." || exit 1
cfg=niri/.config/niri/config.kdl
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

check "no absolute home paths"       '[ "$(grep -c /home/ "$cfg")" = 0 ]'
check "no output blocks"             '[ "$(grep -cE "^output " "$cfg")" = 0 ]'
check "lock shortcut uses lock.sh"   'grep -q "Super+Alt+L.*scripts/lock.sh" "$cfg" && [ -x quickshell/.config/quickshell/scripts/lock.sh ]'
check "includes local.kdl"           'grep -q "^include \"local.kdl\"" "$cfg"'
check "includes theme via ~"         'grep -q "^include \"~/.cache/theme/niri.kdl\"" "$cfg"'

if command -v niri >/dev/null 2>&1; then
    tmp=$(mktemp -d); home="$tmp/user name"
    mkdir -p "$home/.cache/theme" "$home/niri"
    if [ -f "$HOME/.cache/theme/niri.kdl" ]; then cp "$HOME/.cache/theme/niri.kdl" "$home/.cache/theme/"; else echo 'layout {}' > "$home/.cache/theme/niri.kdl"; fi
    cp "$cfg" "$home/niri/config.kdl"; : > "$home/niri/local.kdl"
    check "niri validate (temp HOME)" 'HOME="$home" niri validate -c "$home/niri/config.kdl" >/dev/null 2>&1'
    rm -rf "$tmp"
else
    echo "SKIP niri validate (niri not installed)"
fi
exit $fail
