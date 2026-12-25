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
all_coprs() { printf 'copr.fedorainfracloud.org/%s\n' "${COPR_REQUIRED[@]}" > "$STUB_COPR_ENABLED"; }

test_package_list_has_core_and_no_comments() {
    setup; local l; l="$(read_package_list "$REPO_DIR/packages/fedora.txt")"
    assert_contains "$l" "niri"; assert_contains "$l" "quickshell"; assert_contains "$l" "swaybg"
    assert_not_contains "$l" "#"; assert_not_contains "$l" "mpvpaper"
}
test_all_installed_plans_nothing() {
    setup; all_installed; all_coprs
    plan_repos && plan_packages; assert_eq "${#PLAN[@]}" 0
}
test_two_missing_one_entry_one_dnf_call() {
    setup; all_installed; all_coprs
    grep -vxE 'niri|kitty' "$STUB_RPM_INSTALLED" > "$STUB_RPM_INSTALLED.n"; mv "$STUB_RPM_INSTALLED.n" "$STUB_RPM_INSTALLED"
    plan_packages; assert_eq "${#PLAN[@]}" 1
    assert_contains "${PLAN[0]}" "niri"; assert_contains "${PLAN[0]}" "kitty"
    apply_packages >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(grep -c '^dnf install' "$STUB_LOG")" 1
    assert_contains "$(grep '^dnf install' "$STUB_LOG")" "niri kitty"
}
test_apps_niri_recommends_and_iro_replaces_stay_out() {
    setup; apply_packages >/dev/null 2>&1; assert_status $? 0
    assert_contains "$(grep '^dnf install' "$STUB_LOG")" "--setopt=exclude_from_weak=alacritty,fuzzel,waybar* "
}
test_new_packages_start_pipewire_in_this_login() {
    setup; apply_packages >/dev/null 2>&1; assert_status $? 0
    assert_contains "$(cat "$STUB_LOG")" "systemctl --user start pipewire.socket pipewire-pulse.socket"
}
test_no_user_services_is_not_a_failure() {   # a container, or an install over ssh without a session
    setup; export STUB_SYSTEMCTL_EXIT=1; apply_packages >/dev/null 2>&1; assert_status $? 0
}
test_dnf_failure_returns_nonzero() {
    setup; export STUB_DNF_EXIT=1
    apply_packages >/dev/null 2>&1; assert_ne $? 0
}
test_coprs_declined_aborts_with_quickshell_message() {
    setup; all_installed; printf 'n\n' > "$DOTS_TTY"
    local out; out="$(plan_repos 2>&1)"; assert_status $? 1; assert_contains "$out" "QuickShell"
}
test_enter_enables_the_copr_quickshell_needs() {
    setup; all_installed; printf '\n' > "$DOTS_TTY"
    plan_repos >/dev/null 2>&1; assert_status $? 0; assert_contains "${PLAN[*]}" "enable COPR lionheartp/Hyprland"
}
test_declined_copr_names_a_command_that_works_from_anywhere() {
    setup; all_installed; printf 'n\n' > "$DOTS_TTY"
    assert_contains "$(plan_repos 2>&1)" "~/dotfiles/install.sh --reconfigure"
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
test_tools_on_path_plan_nothing() {
    setup; mkdir -p "$HOME/bin"; local t
    for t in starship yazi; do printf '#!/bin/sh\n' > "$HOME/bin/$t"; chmod +x "$HOME/bin/$t"; done
    PATH="$HOME/bin:$PATH" plan_binaries; assert_eq "${#PLAN[@]}" 0
}
stub_path() { PATH="$TESTS_DIR/stubs:/usr/bin:/bin"; }
test_starship_missing_installs_to_local_bin() {
    setup; fake_release; stub_path
    plan_binaries; assert_contains "${PLAN[*]}" "starship"
    apply_binaries >/dev/null 2>&1; assert_status $? 0
    assert_file "$HOME/.local/bin/starship"
    assert_contains "$(cat "$STUB_LOG")" "releases/download/$STARSHIP_VERSION/starship-"
}
test_yazi_missing_installs_both_programs_and_nothing_else() {
    setup; fake_release; stub_path
    plan_binaries; assert_contains "${PLAN[*]}" "yazi $YAZI_VERSION"
    apply_binaries >/dev/null 2>&1; assert_status $? 0
    [ -x "$HOME/.local/bin/yazi" ] || _fail "yazi isn't installed as a program"
    [ -x "$HOME/.local/bin/ya" ] || _fail "ya isn't installed as a program"
    assert_no_file "$HOME/.local/bin/README.md"
    assert_contains "$(cat "$STUB_LOG")" "sxyazi/yazi/releases/download/$YAZI_VERSION/yazi-x86_64-unknown-linux-musl.zip"
}
test_yazi_checksum_mismatch_installs_nothing() {
    setup; fake_release; stub_path
    # shellcheck disable=SC2034  # read through ${!sum}
    YAZI_SHA256_x86_64="$(printf '%064d' 0)"
    local out; out="$(apply_binaries 2>&1)"; assert_status $? 1
    assert_contains "$out" "checksum"
    assert_no_file "$HOME/.local/bin/yazi"
}
test_starship_checksum_mismatch_installs_nothing() {
    setup; fake_release; stub_path
    # shellcheck disable=SC2034  # read through ${!sum}
    STARSHIP_SHA256_x86_64="$(printf '%064d' 0)" STARSHIP_SHA256_aarch64="$(printf '%064d' 0)"
    local out; out="$(apply_binaries 2>&1)"; assert_status $? 1
    assert_contains "$out" "checksum"
    assert_no_file "$HOME/.local/bin/starship"
}
test_unsupported_architecture_downloads_nothing() {
    setup; fake_release; stub_path
    local out; out="$(DOTS_ARCH=riscv64 apply_binaries 2>&1)"; assert_status $? 1
    assert_contains "$out" "riscv64"
    assert_not_contains "$(cat "$STUB_LOG")" "curl"
}
test_pins_are_complete() {
    setup; source "$REPO_DIR/lib/steps/40-fonts.sh"
    local v
    for v in STARSHIP_SHA256_x86_64 STARSHIP_SHA256_aarch64 YAZI_SHA256_x86_64 YAZI_SHA256_aarch64 NERD_FONT_SHA256; do
        [[ "${!v}" =~ ^[0-9a-f]{64}$ ]] || _fail "$v is not a SHA-256: ${!v}"
    done
    ! grep -rnE 'releases/latest|install\.sh \||starship\.rs/install' "$REPO_DIR/lib" || _fail "an unpinned download is back"
}
test_copr_detected_under_pipefail_with_long_output() {
    setup; set -o pipefail
    { printf 'copr.fedorainfracloud.org/%s\n' "${COPR_REQUIRED[@]}"; seq 1 200000 | sed 's|^|copr.fedorainfracloud.org/x/|'; } > "$STUB_COPR_ENABLED"
    assert_eq "$(missing_coprs)" ""
}
test_package_list_has_visualizer_runtime() {
    setup; local l; l="$(read_package_list "$REPO_DIR/packages/fedora.txt")"
    for p in python3-gobject-base gstreamer1-plugins-good pipewire-pulseaudio; do assert_contains "$l" "$p"; done
}
test_zen_copr_joins_the_single_question() {
    setup; all_installed; choices_set opt_browser zen; printf 'y\n' > "$DOTS_TTY"
    plan_repos >/dev/null; assert_eq "${#PLAN[@]}" 2
    assert_contains "${PLAN[*]}" "sneexy/zen-browser"
    assert_eq "$(choices_get copr_repos)" "yes"; assert_eq "$(choices_get copr_zen)" "yes"
}
test_zen_copr_pending_under_yes() {
    setup; all_installed; choices_set opt_browser zen; DOTS_ASSUME_DEFAULTS=1
    plan_repos >/dev/null; assert_eq "${PENDING_CONSENT[*]}" "copr_repos copr_zen"
}
test_zen_copr_skipped_when_zen_not_chosen_or_installed() {
    setup; all_installed; choices_set copr_repos yes; choices_set opt_browser firefox
    plan_repos >/dev/null; assert_not_contains "${PLAN[*]}" "zen"
    choices_set opt_browser zen; echo zen-browser >> "$STUB_RPM_INSTALLED"; PLAN=()
    plan_repos >/dev/null; assert_not_contains "${PLAN[*]}" "zen"
}
test_zen_declined_earlier_does_not_block_install() {
    setup; all_installed; choices_set copr_repos yes; choices_set opt_browser zen; choices_set copr_zen no
    plan_repos >/dev/null; assert_status $? 0; assert_not_contains "${PLAN[*]}" "zen"
}
run_tests
