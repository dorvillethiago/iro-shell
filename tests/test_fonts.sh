#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"; source "$REPO_DIR/lib/steps/40-fonts.sh"
    local z; z="$(mktemp -d)/JetBrainsMono.zip"
    python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1], "w").writestr("JetBrainsMonoNerdFont-Regular.ttf", b"fake")' "$z"
    export STUB_CURL_FILE="$z"
    NERD_FONT_SHA256="$(sha256sum "$z" | cut -d' ' -f1)"
}

test_font_present_plans_nothing() {
    setup; export STUB_FONTS="/x/JetBrainsMonoNerdFont-Regular.ttf: JetBrainsMono Nerd Font:style=Regular"
    plan_fonts; assert_eq "${#PLAN[@]}" 0
}
test_font_missing_plans_one_entry() {
    setup; export STUB_FONTS=""
    plan_fonts; assert_eq "${#PLAN[@]}" 1; assert_contains "${PLAN[0]}" "JetBrainsMono Nerd Font"
}
test_apply_unpacks_and_refreshes_cache() {
    setup; export STUB_FONTS=""
    apply_fonts >/dev/null 2>&1; assert_status $? 0
    assert_file "$HOME/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    assert_contains "$(cat "$STUB_LOG")" "fc-cache"
}
test_download_failure_fails_step() {
    setup; export STUB_FONTS="" STUB_CURL_EXIT=22
    apply_fonts >/dev/null 2>&1; assert_ne $? 0
    assert_no_file "$HOME/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
}
test_checksum_mismatch_installs_nothing() {
    setup; export STUB_FONTS=""; NERD_FONT_SHA256="$(printf '%064d' 0)"
    local out; out="$(apply_fonts 2>&1)"; assert_status $? 1
    assert_contains "$out" "checksum"
    assert_no_file "$HOME/.local/share/fonts/JetBrainsMonoNF"
}
test_detects_font_under_pipefail_with_long_output() {
    setup; set -o pipefail
    export STUB_FONTS; STUB_FONTS="x: JetBrainsMono Nerd Font:style=Regular
$(seq 1 5000 | sed "s/^/y: Other Font Family /")"
    plan_fonts; assert_eq "${#PLAN[@]}" 0
}
run_tests
