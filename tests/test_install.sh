#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR"
    (cd "$REPO_DIR" && tar --exclude-vcs-ignores --exclude=.git --exclude=.claude/worktrees --exclude=.superpowers --exclude=__pycache__ -cf - .) | tar -C "$DOTFILES_DIR" -xf -
    local osr; osr="$(mktemp)"; printf 'ID=fedora\nVERSION_ID=45\n' > "$osr"
    export DOTS_OS_RELEASE="$osr" DOTS_OSTREE_MARKER="$HOME/none" DOTS_EUID=1000
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    export STUB_COPR_ENABLED; STUB_COPR_ENABLED="$(mktemp)"
    export STUB_FONTS="x: JetBrainsMono Nerd Font:style=Regular"
    export STUB_LOGIN_SHELL=/bin/bash
    fake_release
    export DOTS_APP_DIRS="$HOME/apps"
    unset DOTS_ASSUME_DEFAULTS DOTS_ACCEPT_SYSTEM DOTS_DRY_RUN DOTS_LOG DOTS_STATE_DIR
}
run_install() { bash "$DOTFILES_DIR/install.sh" "$@" 2>&1; }
snapshot() { find "$HOME" -path "$DOTFILES_DIR" -prune -o -print | sort; }

test_dry_run_changes_nothing() {
    setup; local before; before="$(snapshot)"
    local out; out="$(run_install --dry-run --yes --accept-system)"; assert_status $? 0
    assert_contains "$out" "packages"; assert_contains "$out" "link zsh"
    assert_eq "$(snapshot)" "$before" "dry run modified HOME"
    assert_not_contains "$(cat "$STUB_LOG")" "dnf install"
}
test_full_run_then_nothing_to_do() {
    setup; local out
    out="$(run_install --yes --accept-system)"; assert_status $? 0 "first run failed: $out"
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
    assert_file "$HOME/.config/niri/local.kdl"; assert_file "$HOME/.config/dotfiles/choices"
    assert_contains "$out" "Iro Shell is installed"
    read_pkgs() { sed -e 's/#.*//' -e '/^[[:space:]]*$/d' -e 's/[[:space:]]*$//' "$DOTFILES_DIR/packages/fedora.txt"; }
    { read_pkgs; echo firefox; } > "$STUB_RPM_INSTALLED"
    printf 'copr.fedorainfracloud.org/%s\n' lionheartp/Hyprland > "$STUB_COPR_ENABLED"
    export STUB_LOGIN_SHELL=/usr/bin/zsh
    out="$(run_install --yes)"; assert_status $? 0 "second run failed: $out"
    assert_contains "$out" "Nothing to do"; assert_not_contains "$out" "failed"
}
test_yes_alone_lists_pending_consent() {
    setup; local out; out="$(run_install --yes)"; assert_status $? 3
    assert_contains "$out" "copr_repos"; assert_not_contains "$out" "copr_zen"; assert_contains "$out" "chsh_zsh"; assert_contains "$out" "--accept-system"
    assert_no_file "$HOME/.zshrc"
}
test_no_tty_without_yes_refuses() {
    setup; DOTS_TTY="$HOME/no-tty"; local out; out="$(run_install)"; assert_status $? 1
    assert_contains "$out" "--yes"
}
test_dnf_failure_reports_step_and_links_nothing() {
    setup; export STUB_DNF_EXIT=1; local out; out="$(run_install --yes --accept-system)"; assert_status $? 1
    assert_contains "$out" "failed"; assert_contains "$out" "install.log"
    assert_no_file "$HOME/.zshrc"
}
test_interactive_decline_plan_aborts_cleanly() {
    setup; printf '\ny\ny\nn\n' > "$DOTS_TTY"   # browser: Firefox; coprs: yes; zsh: yes; go ahead: no
    local out; out="$(run_install)"; assert_status $? 0 "$out"
    assert_contains "$out" "Nothing was changed"; assert_no_file "$HOME/.zshrc"
}
test_must_live_in_home_dotfiles() {
    setup; mv "$DOTFILES_DIR" "$HOME/elsewhere"
    local out; out="$(DOTFILES_DIR="$HOME/elsewhere" bash "$HOME/elsewhere/install.sh" --yes 2>&1)"; assert_status $? 1
    assert_contains "$out" "~/dotfiles"
}
test_dangling_dotfile_link_is_backed_up_end_to_end() {
    setup; ln -s /nonexistent/dir/zshrc "$HOME/.zshrc"
    local out; out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_not_contains "$out" "failed"
    assert_link "$HOME/.zshrc" "dotfiles/zsh/.zshrc"
}
test_sudo_run_says_dont_use_sudo() {
    setup; local out; out="$(DOTS_EUID=0 HOME=/root bash "$DOTFILES_DIR/install.sh" 2>&1)"; assert_status $? 1
    assert_contains "$out" "without sudo"; assert_not_contains "$out" "must live at"
}
test_final_screen_only_mentions_backups_when_files_moved() {
    setup; mkdir -p "$HOME/.config"; ln -s "$DOTFILES_DIR/quickshell/.config/quickshell" "$HOME/.config/quickshell"
    local out; out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_not_contains "$out" "in the way"
    setup; echo mine > "$HOME/.zshrc"
    out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_contains "$out" "in the way are in ~/.dotfiles-backup/"
}
test_enter_at_every_question_installs() {
    setup; printf '\n\n\n\n' > "$DOTS_TTY"   # browser, coprs, zsh, go ahead
    local out; out="$(run_install)"; assert_status $? 0 "$out"
    assert_contains "$out" "Iro Shell is installed"; assert_link "$HOME/.local/bin/webapp" "dotfiles/webapps"
    assert_contains "$(grep '^dnf install' "$STUB_LOG")" "chromium"
    assert_not_contains "$(cat "$STUB_LOG")" "chsh"
}
test_final_screen_without_display_manager_explains_niri_session() {
    setup; export DOTS_DM_UNIT="$HOME/no-dm" DOTS_KMSCON_LAUNCHER=not-there
    local out; out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_contains "$out" "with: niri-session"; assert_not_contains "$out" "at your login screen"
}
test_final_screen_on_kmscon_starts_niri_through_its_launcher() {
    setup; export DOTS_DM_UNIT="$HOME/no-dm" DOTS_KMSCON_LAUNCHER=true   # a command that is there
    local out; out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_contains "$out" "with: kmscon-launch-gui niri-session"
}
test_final_screen_with_display_manager_mentions_login_screen() {
    setup; export DOTS_DM_UNIT; DOTS_DM_UNIT="$(mktemp)"
    local out; out="$(run_install --yes --accept-system)"; assert_status $? 0 "$out"
    assert_contains "$out" "at your login screen"; assert_not_contains "$out" "niri-session"
}
run_tests
