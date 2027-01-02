#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR"
    local p; for p in kitty fastfetch gtk niri compositors quickshell zsh iros apps webapps cursors yazi nvim gh-dash; do
        [ -d "$REPO_DIR/$p" ] && cp -R "$REPO_DIR/$p" "$DOTFILES_DIR/"
    done
    rm -f "$DOTFILES_DIR/niri/.config/niri/local.kdl" "$DOTFILES_DIR/gtk/.config/gtk-3.0/bookmarks"   # git-ignored, machine-local
    mkdir -p "$DOTFILES_DIR/iros/.local/bin"; [ -f "$DOTFILES_DIR/iros/.local/bin/iros" ] || printf '#!/bin/sh\n' > "$DOTFILES_DIR/iros/.local/bin/iros"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"; source "$REPO_DIR/lib/steps/50-links.sh"
}
backups() { find "$HOME/.dotfiles-backup" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l; }
all_linked() {
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_link "$HOME/.config/iro/niri.kdl" "dotfiles/compositors/.config/iro/niri.kdl"
    assert_link "$HOME/.local/bin/display" "dotfiles/niri"
    assert_no_file "$HOME/.config/niri"    # the user's: 65-compositor.sh
    assert_link "$HOME/.config/quickshell" "dotfiles/quickshell/.config/quickshell"
    assert_link "$HOME/.local/bin/iros" "dotfiles/iros/.local/bin/iros"
    assert_link "$HOME/.local/bin/ghd" "dotfiles/gh-dash/.local/bin/ghd"
}

test_fresh_home_links_everything_without_backups() {
    setup; plan_links; apply_links >/dev/null 2>&1; assert_status $? 0
    all_linked; assert_eq "$(backups)" 0
    assert_eq "$(choices_get stowed)" "kitty,fastfetch,gtk,niri,compositors,quickshell,zsh,iros,apps,cursors,yazi,nvim,gh-dash,webapps"
}
test_existing_real_files_are_backed_up() {
    setup; echo "mine" > "$HOME/.zshrc"; mkdir -p "$HOME/.config/fastfetch"; echo "my fetch" > "$HOME/.config/fastfetch/config.jsonc"
    plan_links; assert_contains "${PLAN[*]}" "back up .zshrc"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(backups)" 1
    local b; b="$(find "$HOME/.dotfiles-backup" -mindepth 1 -maxdepth 1 -type d)"
    assert_eq "$(cat "$b/.zshrc")" "mine"; assert_eq "$(cat "$b/.config/fastfetch/config.jsonc")" "my fetch"
    assert_contains "$(cat "$b/MANIFEST")" $'moved\t.zshrc'
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_link "$HOME/.config/fastfetch/config.jsonc" "dotfiles/fastfetch/.config/fastfetch/config.jsonc"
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
    setup; mkdir -p "$HOME/.config" "$HOME/other"; ln -s "$HOME/other" "$HOME/.config/fastfetch"
    assert_eq "$(classify_target fastfetch .config/fastfetch/config.jsonc)" "backup:.config/fastfetch"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.config/fastfetch" "dotfiles/fastfetch"; assert_eq "$(backups)" 1
}
test_kitty_linked_unfolded_so_its_own_files_stay_out_of_the_repo() {
    setup; apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.config/kitty/kitty.conf" "dotfiles/kitty"
    [ ! -L "$HOME/.config/kitty" ] || _fail "the kitty folder should not be folded"
}
test_update_removes_the_old_alacritty_link() {
    setup; mkdir -p "$HOME/.config"; ln -s ../dotfiles/alacritty/.config/alacritty "$HOME/.config/alacritty"
    plan_links; assert_contains "${PLAN[*]}" "remove the old link .config/alacritty"
    apply_links >/dev/null 2>&1; assert_status $? 0
    [ ! -L "$HOME/.config/alacritty" ] || _fail "the old link is still there"
    assert_eq "$(backups)" 0
    PLAN=(); plan_links; assert_eq "${#PLAN[@]}" 0
}
test_an_alacritty_config_of_ones_own_stays() {
    setup; mkdir -p "$HOME/.config/alacritty" "$HOME/mine"; echo mine > "$HOME/mine/alacritty.toml"
    ln -s "$HOME/mine/alacritty.toml" "$HOME/.config/alacritty/alacritty.toml"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_eq "$(cat "$HOME/.config/alacritty/alacritty.toml")" "mine"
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
test_webapps_linked_unfolded_whatever_was_answered_before() {
    setup; choices_set opt_webapps no; mkdir -p "$HOME/.local/bin"
    apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.local/bin/webapp" "dotfiles/webapps"
    [ ! -L "$HOME/.config/webapps" ] || _fail "webapps dir should not be folded"
    assert_contains "$(choices_get stowed)" "webapps"
}
test_app_defaults_linked_unfolded_on_a_fresh_home() {
    setup; apply_links >/dev/null 2>&1; assert_status $? 0
    local dir="$HOME/.local/share/applications"
    assert_link "$dir/niri-mimeapps.list" "dotfiles/apps"
    echo x > "$dir/other.desktop"   # what another app would write
    assert_no_file "$DOTFILES_DIR/apps/.local/share/applications/other.desktop"
}
test_kdes_video_bridge_stays_out_of_niri_and_systemd_hears_of_it() {
    setup; apply_links >/dev/null 2>&1; assert_status $? 0
    local dir="$HOME/.config/systemd/user" conf='app-org.kde.xwaylandvideobridge@autostart.service.d/iro.conf'
    assert_link "$dir/$conf" "dotfiles/apps"
    assert_contains "$(cat "$dir/$conf")" "ConditionEnvironment=!XDG_CURRENT_DESKTOP=niri"
    [ ! -L "$HOME/.config/systemd" ] && [ ! -L "$dir" ] || _fail "systemd's folder should not be folded"
    assert_contains "$(cat "$STUB_LOG")" "systemctl --user daemon-reload"
}
test_yazi_linked_unfolded_so_its_plugins_stay_out_of_the_repo() {
    setup; apply_links >/dev/null 2>&1; assert_status $? 0
    assert_link "$HOME/.config/yazi/theme.toml" "dotfiles/yazi"
    [ ! -L "$HOME/.config/yazi" ] || _fail "the yazi folder should not be folded"
    mkdir -p "$HOME/.config/yazi/plugins"; echo x > "$HOME/.config/yazi/package.toml"   # what ya pkg writes
    assert_no_file "$DOTFILES_DIR/yazi/.config/yazi/package.toml"
}
test_linked_applications_folder_is_not_moved() {
    setup; mkdir -p "$HOME/.local/share" "$HOME/other"; ln -s "$HOME/other" "$HOME/.local/share/applications"
    assert_eq "$(classify_target apps .local/share/applications/niri-mimeapps.list)" "blocked:.local/share/applications"
}
test_planning_when_linked_does_not_trip_err_trap() {
    setup; apply_links >/dev/null 2>&1
    local out; out="$( (set -Eeuo pipefail; trap 'echo ERR-TRAP-FIRED >&2' ERR; PLAN=(); plan_links; echo "plan=${#PLAN[@]}") 2>&1 )"
    assert_not_contains "$out" "ERR-TRAP-FIRED"; assert_contains "$out" "plan=0"
}
strict() { ( set -Eeuo pipefail; trap 'echo ERR-TRAP-FIRED >&2; exit 1' ERR; "$@" ) 2>&1; }

test_dangling_link_is_backed_up_under_strict_mode() {
    setup; ln -s /nonexistent/dir/zshrc "$HOME/.zshrc"
    plan_and_print() { plan_links; printf '%s\n' "${PLAN[@]}"; }
    out="$(strict plan_and_print)"
    assert_not_contains "$out" "ERR-TRAP-FIRED"; assert_contains "$out" "back up .zshrc"
    out="$(strict apply_links)"; assert_not_contains "$out" "ERR-TRAP-FIRED"
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_contains "$(cat "$HOME"/.dotfiles-backup/*/MANIFEST)" $'moved\t.zshrc'
}
test_symlinked_shared_dir_blocks_instead_of_moving() {
    setup; mkdir -p "$HOME/realcfg/someapp"; ln -s "$HOME/realcfg" "$HOME/.config"
    local out rc=0; out="$(plan_links 2>&1)" || rc=$?
    assert_status "$rc" 1; assert_contains "$out" "~/.config is a link"
    assert_not_contains "${PLAN[*]}" "back up .config"
    [ -L "$HOME/.config" ] || _fail ".config was touched"
    rc=0; apply_links >/dev/null 2>&1 || rc=$?
    assert_status "$rc" 1; [ -L "$HOME/.config" ] || _fail ".config was moved by apply"
    assert_no_file "$HOME/.dotfiles-backup"
}
test_relink_only_does_not_claim_backups() {
    setup; mkdir -p "$HOME/.config"; ln -s "$DOTFILES_DIR/quickshell/.config/quickshell" "$HOME/.config/quickshell"
    local out; out="$(apply_links 2>&1)"
    assert_not_contains "$out" "backed up"; assert_contains "$out" "Replaced 1 hand-made link"
}
test_backup_message_uses_tilde_path() {
    setup; echo mine > "$HOME/.zshrc"
    local out; out="$(apply_links 2>&1)"
    assert_contains "$out" "1 file backed up to ~/.dotfiles-backup/"; assert_not_contains "$out" "$HOME/.dotfiles-backup"
}
test_nvim_theme_linked_unfolded_beside_what_neovim_keeps_there() {
    setup; mkdir -p "$HOME/.local/share/nvim/site/parser"; echo x > "$HOME/.local/share/nvim/site/parser/lua.so"
    apply_links >/dev/null 2>&1; assert_status $? 0
    local site="$HOME/.local/share/nvim/site"
    assert_link "$site/colors/iro.lua" "dotfiles/nvim"
    assert_link "$site/plugin/iro.lua" "dotfiles/nvim"
    [ ! -L "$site/lua" ] || _fail "site/lua should not be folded"
    assert_eq "$(cat "$site/parser/lua.so")" "x"; assert_eq "$(backups)" 0
    echo x > "$site/lua/other.lua"   # what a plugin manager would write
    assert_no_file "$DOTFILES_DIR/nvim/.local/share/nvim/site/lua/other.lua"
}
test_linked_neovim_data_folder_is_never_moved() {
    setup; mkdir -p "$HOME/.local/share" "$HOME/elsewhere"; ln -s "$HOME/elsewhere" "$HOME/.local/share/nvim"
    plan_links >/dev/null 2>&1; assert_status $? 1
    assert_link "$HOME/.local/share/nvim" "elsewhere"
}
test_an_old_niri_link_and_ones_own_config_are_not_touched() {
    setup; mkdir -p "$HOME/.config"; ln -s ../dotfiles/niri/.config/niri "$HOME/.config/niri"
    apply_links >/dev/null 2>&1; assert_status $? 0; assert_link "$HOME/.config/niri" "dotfiles/niri/.config/niri"
    setup; mkdir -p "$HOME/.config/niri"; echo mine > "$HOME/.config/niri/config.kdl"
    apply_links >/dev/null 2>&1; assert_status $? 0; assert_eq "$(cat "$HOME/.config/niri/config.kdl")" mine; assert_eq "$(backups)" 0
}
run_tests
