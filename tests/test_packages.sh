#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    export STUB_COPR_ENABLED; STUB_COPR_ENABLED="$(mktemp)"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"
    DOTFILES_DIR="$REPO_DIR"
    # shellcheck disable=SC1090
    for f in "$REPO_DIR"/lib/steps/1*.sh "$REPO_DIR"/lib/steps/2*.sh "$REPO_DIR"/lib/steps/3*.sh; do source "$f"; done
}
all_installed() { read_package_list "$REPO_DIR/packages/fedora.txt" > "$STUB_RPM_INSTALLED"; echo dnf5-plugins >> "$STUB_RPM_INSTALLED"; }
all_coprs() { printf 'copr.fedorainfracloud.org/%s\n' "${COPR_REPOS[@]}" > "$STUB_COPR_ENABLED"; }

test_package_list_has_core_and_no_comments() {
    setup; local l; l="$(read_package_list "$REPO_DIR/packages/fedora.txt")"
    assert_contains "$l" "niri"; assert_contains "$l" "quickshell"; assert_contains "$l" "awww"
    assert_not_contains "$l" "#"; assert_not_contains "$l" "mpvpaper"
}
test_all_installed_plans_nothing() {
    setup; all_installed; all_coprs
    plan_repos && plan_packages; assert_eq "${#PLAN[@]}" 0
}
test_two_missing_one_entry_one_dnf_call() {
    setup; all_installed; all_coprs
    grep -vxE 'niri|alacritty' "$STUB_RPM_INSTALLED" > "$STUB_RPM_INSTALLED.n"; mv "$STUB_RPM_INSTALLED.n" "$STUB_RPM_INSTALLED"
    plan_packages; assert_eq "${#PLAN[@]}" 1
    assert_contains "${PLAN[0]}" "niri"; assert_contains "${PLAN[0]}" "alacritty"
    apply_packages >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(grep -c '^dnf install' "$STUB_LOG")" 1
    assert_contains "$(grep '^dnf install' "$STUB_LOG")" "niri alacritty"
}
test_dnf_failure_returns_nonzero() {
    setup; export STUB_DNF_EXIT=1
    apply_packages >/dev/null 2>&1; assert_ne $? 0
}
test_coprs_declined_aborts_with_quickshell_message() {
    setup; all_installed; printf 'n\n' > "$DOTS_TTY"
    local out; out="$(plan_repos 2>&1)"; assert_status $? 1; assert_contains "$out" "QuickShell"
}
test_coprs_pending_under_yes() {
    setup; all_installed; DOTS_ASSUME_DEFAULTS=1
    plan_repos >/dev/null; assert_status $? 0
    assert_eq "${PENDING_CONSENT[*]}" "copr_repos"
}
test_copr_enabled_once_and_skipped_when_present() {
    setup; all_installed; : > "$STUB_COPR_ENABLED"
    choices_set copr_repos yes
    plan_repos; assert_eq "${#PLAN[@]}" 1
    apply_repos >/dev/null 2>&1
    assert_eq "$(grep -c '^dnf copr enable' "$STUB_LOG")" 1
    assert_contains "$(cat "$STUB_LOG")" "lionheartp/Hyprland"
    all_coprs; PLAN=(); plan_repos; assert_eq "${#PLAN[@]}" 0
}
test_starship_on_path_plans_nothing() {
    setup; mkdir -p "$HOME/bin"; printf '#!/bin/sh\n' > "$HOME/bin/starship"; chmod +x "$HOME/bin/starship"
    PATH="$HOME/bin:$PATH" plan_binaries; assert_eq "${#PLAN[@]}" 0
}
test_starship_missing_installs_to_local_bin() {
    setup; local fake; fake="$(mktemp)"
    printf '#!/bin/sh\n# fake starship installer: last arg pair is -b DIR\nwhile [ $# -gt 0 ]; do [ "$1" = -b ] && d="$2"; shift; done\nmkdir -p "$d"; printf "#!/bin/sh\\n" > "$d/starship"; chmod +x "$d/starship"\n' > "$fake"
    export STUB_CURL_FILE="$fake"
    PATH="$TESTS_DIR/stubs:/usr/bin:/bin" plan_binaries; assert_eq "${#PLAN[@]}" 1
    PATH="$TESTS_DIR/stubs:/usr/bin:/bin" apply_binaries >/dev/null 2>&1; assert_status $? 0
    assert_file "$HOME/.local/bin/starship"
}
test_copr_detected_under_pipefail_with_long_output() {
    setup; set -o pipefail
    { printf 'copr.fedorainfracloud.org/%s\n' "${COPR_REPOS[@]}"; seq 1 200000 | sed 's|^|copr.fedorainfracloud.org/x/|'; } > "$STUB_COPR_ENABLED"
    assert_eq "$(missing_coprs)" ""
}
run_tests
