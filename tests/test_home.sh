#!/usr/bin/env bash
# lib/home.sh: an install in ~/dotfiles moves to ~/.iro, with everything that points at it.
source "$(dirname "$0")/lib.sh"
repo="$REPO_DIR"
OLD_PKGS=(kitty niri quickshell zsh iros compositors webapps)
setup() {
    export HOME; HOME="$(mk_home)"; with_stubs; OLD="$HOME/dotfiles"; mkdir -p "$OLD" "$HOME/.config" "$HOME/.local/bin" "$HOME/bin"
    export IRO_DIR="$OLD" DOTS_LOG="$HOME/log" UI_NO_COLOR=1; export PATH="$HOME/bin:$PATH"
    printf '#!/bin/sh\nexit 1\n' >"$HOME/bin/pgrep"; chmod +x "$HOME/bin/pgrep"    # no shell is running
    cp -R "$repo/lib" "$repo/install.sh" "$repo/iros" "$repo/theme" "$repo/settings" "$OLD/"
    local p; for p in kitty niri quickshell zsh compositors webapps; do cp -R "$repo/$p" "$OLD/"; done
    source "$repo/lib/ui.sh"; source "$repo/lib/common.sh"; source "$repo/lib/home.sh"; source "$repo/lib/steps/50-links.sh"
    CORE_PACKAGES=("${OLD_PKGS[@]}")
    # shellcheck disable=SC2046
    for p in "${OLD_PKGS[@]}"; do stow $(stow_flags "$p") -d "$OLD" -t "$HOME" "$p" || _fail "stow $p"; done
    mkdir -p "$HOME/.config/dotfiles" "$HOME/.cache/dotfiles" "$HOME/.dotfiles-backup/1"
    echo '{"caps":"escape"}' >"$HOME/.config/dotfiles/settings.json"; echo generated >"$HOME/.config/dotfiles/niri.kdl"
    echo opt_browser=zen >"$HOME/.config/dotfiles/choices"; echo log >"$HOME/.cache/dotfiles/install.log"
    printf 'relinked\t.zshrc\t%s/zsh/.zshrc\nmoved\t.config/x\n' "$OLD" >"$HOME/.dotfiles-backup/1/MANIFEST"
}

test_everything_moves_and_every_link_is_stows_own() {
    setup; move_home; assert_status $? 0
    assert_file "$HOME/.iro/install.sh"; assert_eq "$(readlink "$HOME/dotfiles")" .iro
    assert_eq "$(find "$HOME" -path "$HOME/.iro" -prune -o -type l -lname '*dotfiles/*' -print)" ""
    IRO_DIR="$HOME/.iro"; assert_eq "$(link_actions)" "" ; assert_link "$HOME/.zshrc" ".iro/zsh/.zshrc"
    local p
    # shellcheck disable=SC2046
    for p in "${OLD_PKGS[@]}"; do stow -n -D $(stow_flags "$p") -d "$HOME/.iro" -t "$HOME" "$p" 2>/dev/null || _fail "stow doesn't own $p"; done
    stow -D -d "$HOME/.iro" -t "$HOME" zsh; assert_no_file "$HOME/.zshrc"
}
test_the_choices_log_and_backups_move() {
    setup; move_home
    assert_contains "$(cat "$HOME/.config/iro/settings.json")" escape; assert_eq "$(cat "$HOME/.config/iro/settings.kdl")" generated
    assert_link "$HOME/.config/iro/niri.kdl" ".iro/compositors"
    assert_eq "$(cat "$HOME/.config/dotfiles/choices")" opt_browser=zen    # for what still runs
    assert_file "$HOME/.cache/iro/install.log"
    assert_contains "$(cat "$HOME/.iro-backup/1/MANIFEST")" "$HOME/.iro/zsh/.zshrc"; assert_contains "$(cat "$HOME/.iro-backup/1/MANIFEST")" $'moved\t.config/x'
}
test_something_in_the_way_changes_nothing() {
    setup; mkdir "$HOME/.iro"; local out; out="$(move_home 2>&1)"; assert_status $? 1; assert_contains "$out" "already"
    [ -d "$HOME/dotfiles" ] && [ ! -L "$HOME/dotfiles" ] || _fail "moved anyway"; assert_eq "$(ls -A "$HOME/.iro")" ""
    setup; echo mine >"$HOME/.config/iro/choices"; move_home >/dev/null 2>&1; assert_status $? 1
    [ ! -L "$HOME/dotfiles" ] || _fail "moved anyway"; assert_eq "$(cat "$HOME/.config/iro/choices")" mine
}
test_someone_elses_links_and_files_stay() {
    setup; ln -s dotfiles-of-mine/x "$HOME/.mine"; rm "$HOME/.zshrc"; ln -s /elsewhere/dotfiles/zsh/.zshrc "$HOME/.zshrc"
    move_home; assert_eq "$(readlink "$HOME/.zshrc")" /elsewhere/dotfiles/zsh/.zshrc; assert_eq "$(readlink "$HOME/.mine")" dotfiles-of-mine/x
    setup; rm -rf "$HOME/dotfiles"; mkdir "$HOME/dotfiles"; echo mine >"$HOME/dotfiles/x"
    lives_in_old_home "$HOME/dotfiles" && _fail "took someone's own ~/dotfiles for Iro"; return 0
}
test_an_absolute_link_made_by_hand_follows() {
    setup; rm "$HOME/.zshrc"; ln -s "$HOME/dotfiles/zsh/.zshrc" "$HOME/.zshrc"; move_home
    assert_eq "$(readlink "$HOME/.zshrc")" "$HOME/.iro/zsh/.zshrc"
}
test_the_old_names_go_after_a_restart() {
    setup; move_home; IRO_DIR="$HOME/.iro"
    export DOTS_PROC_STAT="$HOME/stat"; echo "btime $(($(date +%s) - 1000))" >"$DOTS_PROC_STAT"; assert_eq "$(old_names)" ""
    echo "btime $(($(date +%s) + 10))" >"$DOTS_PROC_STAT"; assert_eq "$(old_names | paste -sd' ')" "dotfiles .config/dotfiles"
    PLAN=(); plan_links >/dev/null; assert_contains "${PLAN[*]}" "remove the old link dotfiles"
    apply_links >/dev/null 2>&1; assert_no_file "$HOME/dotfiles"; assert_no_file "$HOME/.config/dotfiles"; assert_file "$HOME/.config/iro/choices"
    mkdir "$HOME/dotfiles"; assert_eq "$(old_names)" ""; unset DOTS_PROC_STAT
}
test_the_installer_moves_then_goes_on_from_there() {
    setup; unset IRO_DIR; printf '#!/bin/sh\necho "went on from $0 $*"\n' >"$HOME/next"
    local out; out="$(bash "$HOME/dotfiles/install.sh" --dry-run 2>&1)"; assert_contains "$out" "would move"; [ ! -L "$HOME/dotfiles" ] || _fail "a dry run moved it"
    out="$(DOTS_OS_RELEASE=/dev/null bash "$HOME/dotfiles/install.sh" --yes 2>&1)"
    assert_contains "$out" "Moved"; assert_contains "$out" "Fedora only"; assert_not_contains "$out" "must live at"; assert_eq "$(readlink "$HOME/dotfiles")" .iro
}
run_tests
