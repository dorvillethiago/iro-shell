#!/usr/bin/env bash
# scripts/lock.sh, with stand-ins for the lock screen and swaylock. Anything but status 42
# from the lock screen has to bring up swaylock.
source "$(dirname "$0")/lib.sh"

LOCK="$REPO_DIR/quickshell/.config/quickshell/scripts/lock.sh"

setup() {
    export HOME XDG_RUNTIME_DIR; HOME="$(mk_home)"; XDG_RUNTIME_DIR="$HOME/run"
    mkdir -p "$XDG_RUNTIME_DIR" "$HOME/bin"
    export PATH="$HOME/bin:$PATH"
    # The lock screen: what it does is in $HOME/qs, run with its arguments.
    printf '#!/bin/sh\necho $$ >>"$HOME/pids"\necho "qs $*" >>"$HOME/log"\n. "$HOME/qs"\n' >"$HOME/bin/qs"
    # swaylock: each run ends when $HOME/swaylock.end exists, with the status in it.
    printf '#!/bin/sh\necho $$ >>"$HOME/pids"\necho "swaylock $*" >>"$HOME/log"\nwhile [ ! -e "$HOME/swaylock.end" ]; do sleep 0.05; done\nr=$(cat "$HOME/swaylock.end"); exit "$r"\n' >"$HOME/bin/swaylock"
    chmod +x "$HOME/bin/qs" "$HOME/bin/swaylock"
    : >"$HOME/log"; : >"$HOME/pids"; : >"$HOME/pam"; export IRO_PAM_FILE="$HOME/pam"
    trap finish EXIT
}
# Ends only what this test started, by process ID: a pattern could match a real lock.
finish() {
    case "$HOME" in "$DOTS_TEST_TMP"/*) ;; *) return 1 ;; esac
    local pid
    echo 0 >"$HOME/swaylock.end"; : >"$HOME/end"
    for pid in $(cat "$XDG_RUNTIME_DIR/iro-lock.pid" 2>/dev/null) $(cat "$HOME/pids"); do kill -KILL "$pid" 2>/dev/null; done
    sleep 0.1
}
lock_screen_pid() { head -n1 "$HOME/pids"; }
qs_does() { printf '%s\n' "$1" >"$HOME/qs"; }
LOCKED=': >"$IRO_LOCK_READY"; while [ ! -e "$HOME/end" ]; do sleep 0.05; done; exit "$(cat "$HOME/end.status" 2>/dev/null || echo 42)"'
runs() { grep -c "^$1" "$HOME/log"; }
until_true() { local n=100; while [ "$n" -gt 0 ]; do n=$((n - 1)); "$@" && return 0; sleep 0.1; done; return 1; }
held() { ! flock -n "$XDG_RUNTIME_DIR/iro-lock.flock" true; }
free() { ! held; }
swaylock_runs() { [ "$(runs swaylock)" -ge "$1" ]; }

test_returns_once_locked_and_stays_locked() {
    setup; qs_does "sleep 0.5; $LOCKED"
    "$LOCK"; assert_status $? 0
    assert_file "$XDG_RUNTIME_DIR/iro-lock.ready"
    held || _fail "nothing holds the lock"
    assert_contains "$(cat "$HOME/log")" "qs -p "; assert_contains "$(cat "$HOME/log")" "lock.qml"
    assert_eq "$(runs swaylock)" 0
}
test_locking_again_starts_nothing() {
    setup; qs_does "$LOCKED"
    "$LOCK"; "$LOCK"; assert_status $? 0
    assert_eq "$(runs qs)" 1; assert_eq "$(runs swaylock)" 0
}
test_two_at_once_start_one() {
    setup; qs_does "sleep 0.3; $LOCKED"
    "$LOCK" & local a=$!; "$LOCK" & local b=$!
    wait $a; assert_status $? 0; wait $b; assert_status $? 0
    assert_eq "$(runs qs)" 1
}
test_a_correct_password_ends_it_without_swaylock() {
    setup; qs_does "$LOCKED"; "$LOCK"
    : >"$HOME/end"; until_true free || _fail "still held"
    assert_eq "$(runs swaylock)" 0; assert_no_file "$XDG_RUNTIME_DIR/iro-lock.ready"
}
test_it_can_lock_again_afterwards() {
    setup; qs_does "$LOCKED"; "$LOCK"; : >"$HOME/end"; until_true free
    rm "$HOME/end"; "$LOCK"; assert_status $? 0
    assert_eq "$(runs qs)" 2; held || _fail "not locked"
}
test_any_other_ending_brings_up_swaylock() {
    local status
    for status in 0 1 41 43 127 139; do
        setup; qs_does "$LOCKED"; echo $status >"$HOME/end.status"
        "$LOCK"; : >"$HOME/end"
        until_true swaylock_runs 1 || _fail "no swaylock after status $status"
        held || _fail "let go after status $status"
        finish
    done
}
test_a_killed_lock_screen_brings_up_swaylock() {
    local signal
    for signal in KILL TERM SEGV; do
        setup; qs_does "$LOCKED"; "$LOCK"
        kill -"$signal" "$(lock_screen_pid)"
        until_true swaylock_runs 1 || _fail "no swaylock after SIG$signal"
        finish
    done
}
test_if_it_never_starts_swaylock_does() {
    setup; qs_does 'exit 1'
    "$LOCK"; assert_status $? 0
    assert_eq "$(runs swaylock)" 1
}
test_if_it_hangs_before_locking_it_is_stopped() {
    setup; qs_does 'while :; do sleep 0.1; done'
    "$LOCK"; assert_status $? 0
    assert_eq "$(runs swaylock)" 1
    kill -0 "$(lock_screen_pid)" 2>/dev/null && _fail "still running"; true
}
test_status_42_before_locking_counts_as_unlocked() {
    setup; qs_does 'exit 42'
    "$LOCK" & local pid=$!
    until_true free; kill $pid 2>/dev/null
    assert_eq "$(runs swaylock)" 0
}
test_a_crashing_swaylock_is_started_again() {
    setup; qs_does 'exit 1'; "$LOCK"
    echo 1 >"$HOME/swaylock.end"; until_true swaylock_runs 2 || _fail "not started again"
    held || _fail "let go"
}
test_swaylock_unlocking_ends_it() {
    setup; qs_does 'exit 1'; "$LOCK"
    echo 0 >"$HOME/swaylock.end"; until_true free || _fail "still held"
    assert_eq "$(runs swaylock)" 1
}
test_says_so_if_nothing_could_lock() {
    setup; qs_does 'exit 1'; echo 1 >"$HOME/swaylock.end"
    local start=$SECONDS; "$LOCK"; assert_status $? 1
    [ $((SECONDS - start)) -le 12 ] || _fail "took $((SECONDS - start)) s to say so"
}
test_nothing_keeps_the_lock_after_the_holder_dies() {
    setup; qs_does "$LOCKED"; "$LOCK"
    kill -KILL "$(cat "$XDG_RUNTIME_DIR/iro-lock.pid")"; until_true free || _fail "a child still holds it"
}
test_swaylock_does_not_keep_the_lock_either() {
    setup; qs_does 'exit 1'; "$LOCK"
    kill -KILL "$(cat "$XDG_RUNTIME_DIR/iro-lock.pid")"; until_true free || _fail "swaylock still holds it"
}
test_a_leftover_marker_does_not_count_as_locked() {
    setup; : >"$XDG_RUNTIME_DIR/iro-lock.ready"; qs_does "sleep 1; $LOCKED"
    local start=$SECONDS; "$LOCK"; assert_status $? 0
    [ $((SECONDS - start)) -ge 1 ] || _fail "returned before it was locked"
}
test_a_lock_screen_that_ends_early_is_not_waited_for() {
    setup; qs_does 'exit 1'
    local start=$SECONDS; "$LOCK"
    [ $((SECONDS - start)) -le 2 ] || _fail "took $((SECONDS - start)) s"
}
test_does_not_lock_without_pam_rules() {
    assert_eq "${DBUS_SESSION_BUS_ADDRESS:-}" disabled:   # it notifies, which must not reach a desktop
    setup; qs_does "$LOCKED"; rm "$HOME/pam"
    local out; out="$("$LOCK" 2>&1)"; assert_status $? 1
    assert_contains "$out" "install swaylock"
    assert_eq "$(runs qs)" 0; assert_eq "$(runs swaylock)" 0; free || _fail "held"
}
test_fades_unless_asked_not_to() {
    setup; qs_does "echo \"instant=\${IRO_LOCK_INSTANT:-no}\" >>\"\$HOME/log\"; $LOCKED"
    "$LOCK"; assert_contains "$(cat "$HOME/log")" "instant=no"
    finish; setup; qs_does "echo \"instant=\${IRO_LOCK_INSTANT:-no}\" >>\"\$HOME/log\"; $LOCKED"
    "$LOCK" --now; assert_status $? 0; assert_contains "$(cat "$HOME/log")" "instant=1"
}
test_locking_while_it_unlocks_locks_again() {
    setup; qs_does 'rm -f "$HOME/end"; : >"$IRO_LOCK_READY"; while [ ! -e "$HOME/end" ]; do sleep 0.05; done; rm -f "$IRO_LOCK_READY"; sleep 1; exit 42'
    "$LOCK"; : >"$HOME/end"
    until_true [ ! -e "$XDG_RUNTIME_DIR/iro-lock.ready" ]   # unlocked, still fading out
    held || _fail "too late to test"
    "$LOCK" --now; assert_status $? 0
    assert_eq "$(runs qs)" 2; held || _fail "not locked again"; assert_file "$XDG_RUNTIME_DIR/iro-lock.ready"
}
run_tests
