#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$REPO_DIR/lib/ui.sh"

tty_with() { local f; f="$(mktemp)"; printf "$1" > "$f"; export DOTS_TTY="$f"; unset UI_FD; }

test_confirm_empty_takes_default_yes() { tty_with '\n'; ui_confirm "Go?" y >/dev/null; assert_status $? 0; }
test_confirm_empty_takes_default_no()  { tty_with '\n'; ui_confirm "Go?" n >/dev/null; assert_status $? 1; }
test_confirm_y_is_yes()                { tty_with 'y\n'; ui_confirm "Go?" n >/dev/null; assert_status $? 0; }
test_confirm_eof_takes_default()       { tty_with '';   ui_confirm "Go?" n >/dev/null; assert_status $? 1; }
test_confirm_reprompts_on_garbage()    { tty_with 'maybe\nn\n'; ui_confirm "Go?" y >/dev/null; assert_status $? 1; }
test_two_prompts_read_successive_lines() {
    tty_with 'n\ny\n'
    ui_confirm "A?" y >/dev/null; assert_status $? 1
    ui_confirm "B?" n >/dev/null; assert_status $? 0
}
test_checklist_toggles_item() {
    tty_with '\e[B \n'
    local -a picked=()
    ui_checklist picked "a|Alpha|on" "b|Beta|off" "c|Gamma|off" >/dev/null
    assert_eq "${picked[*]}" "a b"
}
test_checklist_space_turns_an_item_off() {
    tty_with ' \e[B\n'
    local -a picked=()
    ui_checklist picked "a|Alpha|on" "b|Beta|on" >/dev/null
    assert_eq "${picked[*]}" "b"
}
test_checklist_defaults_when_confirmed() {
    tty_with '\n'
    local -a picked=()
    ui_checklist picked "a|Alpha|off" "b|Beta|on" >/dev/null
    assert_eq "${picked[*]}" "b"
}
test_choose_moves_with_arrows_and_takes_default() {
    local got=""
    tty_with '\e[B\n'; ui_choose got a "a|Alpha" "b|Beta" >/dev/null; assert_eq "$got" b
    tty_with '\n'; ui_choose got b "a|Alpha" "b|Beta" >/dev/null; assert_eq "$got" b
    tty_with '7x\e[A\e[A\n'; ui_choose got b "a|Alpha" "b|Beta" >/dev/null; assert_eq "$got" a
    tty_with '\e[B\e[B\e[B\n'; ui_choose got a "a|Alpha" "b|Beta" "c|Gamma" >/dev/null; assert_eq "$got" c
    tty_with 'kj\n'; ui_choose got b "a|Alpha" "b|Beta" >/dev/null; assert_eq "$got" b
    tty_with ''; ui_choose got b "a|Alpha" "b|Beta" >/dev/null; assert_eq "$got" b
}
test_spin_returns_command_status_and_logs() {
    export DOTS_LOG; DOTS_LOG="$(mktemp)"
    ui_spin "doing x" bash -c 'echo hello-log; exit 3' >/dev/null
    assert_status $? 3
    assert_contains "$(cat "$DOTS_LOG")" "hello-log"
}
test_no_escape_codes_when_piped() {
    local out; out="$(ui_header "Title"; ui_ok "fine"; ui_warn "hmm")"
    assert_not_contains "$out" $'\e['
}
run_tests
