#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    local osr; osr="$(mktemp)"; printf 'NAME="Fedora Linux"\nID=fedora\nVERSION_ID=45\n' > "$osr"
    export DOTS_OS_RELEASE="$osr" DOTS_OSTREE_MARKER="$HOME/no-ostree" DOTS_EUID=1000
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    source "$REPO_DIR/lib/ui.sh"
    source "$REPO_DIR/lib/common.sh"
}

test_preflight_passes_on_fedora() { setup; preflight >/dev/null 2>&1; assert_status $? 0; }
test_preflight_refuses_root() {
    setup; DOTS_EUID=0
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "without sudo"
}
test_preflight_refuses_non_fedora() {
    setup; printf 'ID=ubuntu\n' > "$DOTS_OS_RELEASE"
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "Fedora only"
}
test_preflight_refuses_old_fedora() {
    setup; printf 'ID=fedora\nVERSION_ID=43\n' > "$DOTS_OS_RELEASE"
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "Fedora 44"
}
test_preflight_accepts_rawhide() {
    setup; printf 'ID=fedora\nVERSION_ID=46\nREDHAT_SUPPORT_PRODUCT_VERSION=rawhide\n' > "$DOTS_OS_RELEASE"
    preflight >/dev/null 2>&1; assert_status $? 0
}
test_preflight_refuses_atomic() {
    setup; touch "$DOTS_OSTREE_MARKER"
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "Atomic"
}
test_preflight_no_tty_needs_yes() {
    setup; DOTS_TTY="$HOME/missing-tty"
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "--yes"
    DOTS_ASSUME_DEFAULTS=1; preflight >/dev/null 2>&1; assert_status $? 0
}
test_preflight_offline() {
    setup; export STUB_CURL_EXIT=6
    local out; out="$(preflight 2>&1)"; assert_status $? 1; assert_contains "$out" "internet"
}
test_choices_roundtrip_across_subshells() {
    setup; choices_set shell_zsh yes; choices_set opt_extra no; choices_set shell_zsh no
    assert_eq "$(bash -c 'source "$1/lib/common.sh"; choices_get shell_zsh x' _ "$REPO_DIR")" "no"
    assert_eq "$(choices_get opt_extra x)" "no"
    assert_eq "$(choices_get missing fallback)" "fallback"
    choices_has opt_extra; assert_status $? 0
    choices_has nope; assert_status $? 1
}
test_ask_system_needs_consent_under_yes() {
    setup; DOTS_ASSUME_DEFAULTS=1
    ask_system copr_quickshell "Enable COPR?" >/dev/null; assert_status $? 2
    assert_eq "${PENDING_CONSENT[*]}" "copr_quickshell"
    choices_set copr_quickshell yes
    ask_system copr_quickshell "Enable COPR?" >/dev/null; assert_status $? 0
}
test_ask_system_accept_system_saves_yes() {
    setup; DOTS_ASSUME_DEFAULTS=1 DOTS_ACCEPT_SYSTEM=1
    ask_system chsh_zsh "zsh?" >/dev/null; assert_status $? 0
    assert_eq "$(choices_get chsh_zsh x)" "yes"
}
test_ask_system_interactive_default_no_and_saved() {
    setup; printf '\n' > "$DOTS_TTY"
    ask_system chsh_zsh "zsh?" >/dev/null; assert_status $? 1
    assert_eq "$(choices_get chsh_zsh x)" "no"
}
test_ask_user_uses_default_under_yes() {
    setup; DOTS_ASSUME_DEFAULTS=1
    ask_user opt_extra "Extra?" n >/dev/null; assert_status $? 1
    choices_set opt_extra yes
    ask_user opt_extra "Extra?" n >/dev/null; assert_status $? 0
}
test_plan_add_records_entries() {
    setup; plan_add packages "install niri"; plan_add links "link zsh"
    assert_eq "${#PLAN[@]}" 2; assert_contains "${PLAN[0]}" "packages"
}
test_on_error_names_step_and_log() {
    setup; CURRENT_STEP=packages
    local out; out="$( (on_error 1) 2>&1)"; assert_status $? 1
    assert_contains "$out" "packages"; assert_contains "$out" "install.log"
}
test_ask_system_respects_saved_no() {
    setup; choices_set chsh_zsh no; printf 'y\n' > "$DOTS_TTY"
    ask_system chsh_zsh "zsh?" >/dev/null; assert_status $? 1
}
run_tests
