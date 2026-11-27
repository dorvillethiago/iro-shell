#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR"
    local p; for p in alacritty fastfetch gtk niri quickshell zsh dots webapps claude; do
        [ -d "$REPO_DIR/$p" ] && cp -r "$REPO_DIR/$p" "$DOTFILES_DIR/"
    done
    rm -f "$DOTFILES_DIR/niri/.config/niri/local.kdl" "$DOTFILES_DIR/gtk/.config/gtk-3.0/bookmarks"   # git-ignored, machine-local
    mkdir -p "$DOTFILES_DIR/dots/.local/bin"; [ -f "$DOTFILES_DIR/dots/.local/bin/dots" ] || printf '#!/bin/sh\n' > "$DOTFILES_DIR/dots/.local/bin/dots"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"; source "$REPO_DIR/lib/steps/50-links.sh"
}
backups() { find "$HOME/.dotfiles-backup" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l; }
all_linked() {
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_link "$HOME/.config/niri" "dotfiles/niri/.config/niri"
    assert_link "$HOME/.config/quickshell" "dotfiles/quickshell/.config/quickshell"
    assert_link "$HOME/.local/bin/dots" "dotfiles/dots/.local/bin/dots"
}

test_fresh_home_links_everything_without_backups() {
    setup; plan_links; apply_links >/dev/null 2>&1; assert_status $? 0
    all_linked; assert_eq "$(backups)" 0
    assert_eq "$(choices_get stowed)" "alacritty,fastfetch,gtk,niri,quickshell,zsh,dots"
}
test_existing_real_files_are_backed_up() {
    setup; echo "mine" > "$HOME/.zshrc"; mkdir -p "$HOME/.config/niri"; echo "my niri" > "$HOME/.config/niri/config.kdl"
    plan_links; assert_contains "${PLAN[*]}" "back up .zshrc"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(backups)" 1
    local b; b="$(find "$HOME/.dotfiles-backup" -mindepth 1 -maxdepth 1 -type d)"
    assert_eq "$(cat "$b/.zshrc")" "mine"; assert_eq "$(cat "$b/.config/niri/config.kdl")" "my niri"
    assert_contains "$(cat "$b/MANIFEST")" $'moved\t.zshrc'
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_link "$HOME/.config/niri/config.kdl" "dotfiles/niri/.config/niri/config.kdl"
}
test_absolute_handmade_link_is_relinked() {
    setup; mkdir -p "$HOME/.config"; ln -s "$DOTFILES_DIR/quickshell/.config/quickshell" "$HOME/.config/quickshell"
    assert_eq "$(classify_target quickshell .config/quickshell/shell.qml)" "relink:.config/quickshell"
    plan_links; assert_contains "${PLAN[*]}" "replace hand-made link .config/quickshell"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(readlink "$HOME/.config/quickshell" | cut -c1)" "."   # relative = stow-owned
    assert_contains "$(cat "$HOME"/.dotfiles-backup/*/MANIFEST)" $'relinked\t.config/quickshell'
}
test_link_to_elsewhere_is_backed_up() {
    setup; mkdir -p "$HOME/.config" "$HOME/other"; ln -s "$HOME/other" "$HOME/.config/alacritty"
    assert_eq "$(classify_target alacritty .config/alacritty/alacritty.toml)" "backup:.config/alacritty"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.config/alacritty" "dotfiles/alacritty"; assert_eq "$(backups)" 1
}
test_second_run_is_noop() {
    setup; echo "mine" > "$HOME/.zshrc"
    apply_links >/dev/null 2>&1
    PLAN=(); plan_links; assert_eq "${#PLAN[@]}" 0
    apply_links >/dev/null 2>&1; assert_status $? 0; assert_eq "$(backups)" 1
}
test_interrupted_after_backup_resumes() {
    setup; echo "mine" > "$HOME/.zshrc"
    DOTS_TEST_STOP_AFTER_BACKUP=1 apply_links >/dev/null 2>&1
    assert_no_file "$HOME/.zshrc"
    apply_links >/dev/null 2>&1; assert_status $? 0
    all_linked; assert_eq "$(backups)" 1
    assert_eq "$(cat "$HOME"/.dotfiles-backup/*/.zshrc)" "mine"
}
test_claude_never_linked() {
    setup; apply_links >/dev/null 2>&1
    assert_no_file "$HOME/.claude"; assert_not_contains "$(cat "$STUB_LOG")" "claude"
}
test_webapps_linked_unfolded_when_chosen() {
    setup; choices_set opt_webapps yes; mkdir -p "$HOME/.local/bin"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.local/bin/webapp" "dotfiles/webapps"
    [ ! -L "$HOME/.config/webapps" ] || _fail "webapps dir should not be folded"
    assert_contains "$(choices_get stowed)" "webapps"
}
test_planning_when_linked_does_not_trip_err_trap() {
    setup; apply_links >/dev/null 2>&1
    local out; out="$(set -Eeuo pipefail; trap 'echo ERR-TRAP-FIRED' ERR; PLAN=(); plan_links; echo "plan=${#PLAN[@]}")"
    assert_not_contains "$out" "ERR-TRAP-FIRED"; assert_contains "$out" "plan=0"
}
run_tests
