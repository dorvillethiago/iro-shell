#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    mkdir -p "$HOME/bin"; printf '#!/bin/sh\necho "$*" >>"$HOME/pkill.log"\n' >"$HOME/bin/pkill"; chmod +x "$HOME/bin/pkill"
    export PATH="$HOME/bin:/usr/bin:/bin"
    script="$REPO_DIR/quickshell/.config/quickshell/scripts/kitty-cursor.sh"
    conf="$HOME/.cache/theme/kitty-cursor.conf"
}
reloads() { cat "$HOME/pkill.log" 2>/dev/null | wc -l; }

test_battery_makes_it_solid_and_the_charger_gives_the_fade_back() {
    setup; "$script" solid; assert_status $? 0
    assert_eq "$(cat "$conf")" "cursor_blink_interval 0"
    assert_eq "$(cat "$HOME/pkill.log")" "-USR1 -x -u $(id -u) kitty"
    "$script" fade; assert_eq "$(grep -v '^#' "$conf")" ""; assert_eq "$(reloads)" 2
}
test_kitty_is_left_alone_when_nothing_changes() {
    setup; "$script" fade; assert_no_file "$conf"; assert_eq "$(reloads)" 0
    "$script" solid; "$script" solid; assert_eq "$(reloads)" 1
}
test_kitty_conf_reads_it_after_its_own_setting() {
    local f="$REPO_DIR/kitty/.config/kitty/kitty.conf"
    assert_eq "$(grep -E '^(cursor_blink_interval|include .*kitty-cursor)' "$f" | cut -d' ' -f1 | paste -sd' ')" "cursor_blink_interval include"
}
run_tests
