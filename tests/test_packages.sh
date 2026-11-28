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
# fake_release: a tarball shaped like the real downloads, served by the curl stub,
# with the pinned checksums pointed at it.
fake_release() {
    local d; d="$(mktemp -d)"
    mkdir -p "$d/zed.app/bin" "$d/zed.app/share/applications" "$d/zed.app/share/icons/hicolor/512x512/apps"
    printf '#!/bin/sh\n' > "$d/starship"; printf '#!/bin/sh\n' > "$d/zed.app/bin/zed"; chmod +x "$d/starship" "$d/zed.app/bin/zed"
    printf '[Desktop Entry]\nExec=zed %%U\nIcon=zed\n' > "$d/zed.app/share/applications/dev.zed.Zed.desktop"
    tar -czf "$d.tar.gz" -C "$d" starship zed.app
    export STUB_CURL_FILE="$d.tar.gz"
    local sum; sum="$(sha256sum "$d.tar.gz" | cut -d' ' -f1)"
    STARSHIP_SHA256_x86_64="$sum"; STARSHIP_SHA256_aarch64="$sum"; ZED_SHA256_x86_64="$sum"; ZED_SHA256_aarch64="$sum"
}
stub_path() { PATH="$TESTS_DIR/stubs:/usr/bin:/bin"; }
test_starship_missing_installs_to_local_bin() {
    setup; fake_release; stub_path
    plan_binaries; assert_eq "${#PLAN[@]}" 1
    apply_binaries >/dev/null 2>&1; assert_status $? 0
    assert_file "$HOME/.local/bin/starship"
    assert_contains "$(cat "$STUB_LOG")" "releases/download/$STARSHIP_VERSION/starship-"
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
test_zed_installs_with_launcher_and_link() {
    setup; source "$REPO_DIR/lib/steps/70-optional.sh"; fake_release; stub_path
    choices_set opt_zed yes
    apply_optional >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.local/bin/zed" ".local/zed.app/bin/zed"
    local entry; entry="$(cat "$HOME/.local/share/applications/dev.zed.Zed.desktop")"
    assert_contains "$entry" "Exec=$HOME/.local/zed.app/bin/zed %U"
    assert_contains "$entry" "Icon=$HOME/.local/zed.app/share/icons/hicolor/512x512/apps/zed.png"
}
test_zed_checksum_mismatch_installs_nothing() {
    setup; source "$REPO_DIR/lib/steps/70-optional.sh"; fake_release; stub_path
    choices_set opt_zed yes
    ZED_SHA256_x86_64="$(printf '%064d' 0)"; ZED_SHA256_aarch64="$ZED_SHA256_x86_64"
    apply_optional >/dev/null 2>&1; assert_ne $? 0
    assert_no_file "$HOME/.local/zed.app"; assert_no_file "$HOME/.local/bin/zed"
}
test_pins_are_complete() {
    setup; source "$REPO_DIR/lib/steps/40-fonts.sh"; source "$REPO_DIR/lib/steps/70-optional.sh"
    local v
    for v in STARSHIP_SHA256_x86_64 STARSHIP_SHA256_aarch64 ZED_SHA256_x86_64 ZED_SHA256_aarch64 NERD_FONT_SHA256; do
        [[ "${!v}" =~ ^[0-9a-f]{64}$ ]] || _fail "$v is not a SHA-256: ${!v}"
    done
    ! grep -rnE 'releases/latest|install\.sh \||zed\.dev/install|starship\.rs/install' "$REPO_DIR/lib" || _fail "an unpinned download is back"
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
    setup; all_installed; choices_set opt_zen yes; printf 'y\n' > "$DOTS_TTY"
    plan_repos >/dev/null; assert_eq "${#PLAN[@]}" 2
    assert_contains "${PLAN[*]}" "sneexy/zen-browser"
    assert_eq "$(choices_get copr_repos)" "yes"; assert_eq "$(choices_get copr_zen)" "yes"
}
test_zen_copr_pending_under_yes() {
    setup; all_installed; choices_set opt_zen yes; DOTS_ASSUME_DEFAULTS=1
    plan_repos >/dev/null; assert_eq "${PENDING_CONSENT[*]}" "copr_repos copr_zen"
}
test_zen_copr_skipped_when_zen_not_chosen_or_installed() {
    setup; all_installed; choices_set copr_repos yes; choices_set opt_zen no
    plan_repos >/dev/null; assert_not_contains "${PLAN[*]}" "zen"
    choices_set opt_zen yes; echo zen-browser >> "$STUB_RPM_INSTALLED"; PLAN=()
    plan_repos >/dev/null; assert_not_contains "${PLAN[*]}" "zen"
}
test_zen_declined_earlier_does_not_block_install() {
    setup; all_installed; choices_set copr_repos yes; choices_set opt_zen yes; choices_set copr_zen no
    plan_repos >/dev/null; assert_status $? 0; assert_not_contains "${PLAN[*]}" "zen"
}
run_tests
