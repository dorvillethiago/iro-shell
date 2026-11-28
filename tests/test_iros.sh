#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR"
    (cd "$REPO_DIR" && tar --exclude-vcs-ignores --exclude=.git --exclude=.superpowers --exclude=__pycache__ -cf - .) | tar -C "$DOTFILES_DIR" -xf -
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    DOTS="$DOTFILES_DIR/iros/.local/bin/iros"
}
git_fixture() {
    git -C "$DOTFILES_DIR" init -q -b main
    printf 'niri/.config/niri/local.kdl\n' >> "$DOTFILES_DIR/.gitignore"
    git -C "$DOTFILES_DIR" add -A && git -C "$DOTFILES_DIR" -c user.name=t -c user.email=t@t commit -q -m init
}
install_links() {
    ( source "$DOTFILES_DIR/lib/ui.sh"; source "$DOTFILES_DIR/lib/common.sh"; source "$DOTFILES_DIR/lib/steps/50-links.sh"; apply_links ) >/dev/null 2>&1
}

test_help_lists_commands() {
    setup; local out; out="$(bash "$DOTS" help 2>&1)"
    assert_contains "$out" "update"; assert_contains "$out" "doctor"; assert_contains "$out" "uninstall"
}
test_update_refuses_dirty_tracked_tree() {
    setup; git_fixture; echo "// edit" >> "$DOTFILES_DIR/niri/.config/niri/config.kdl"
    local out; out="$(bash "$DOTS" update 2>&1)"; assert_status $? 1
    assert_contains "$out" "uncommitted"
}
test_update_ignores_untracked_local_files() {
    setup; git_fixture; echo 'output "X" {}' > "$DOTFILES_DIR/niri/.config/niri/local.kdl"
    git clone -q --bare "$DOTFILES_DIR" "$HOME/remote.git"; git -C "$DOTFILES_DIR" remote add origin "$HOME/remote.git"
    git -C "$DOTFILES_DIR" fetch -q origin && git -C "$DOTFILES_DIR" branch -q -u origin/main
    printf '#!/bin/sh\necho "install-called $*"\n' > "$DOTFILES_DIR/install.sh"
    git -C "$DOTFILES_DIR" -c user.name=t -c user.email=t@t commit -q -am stub && git -C "$DOTFILES_DIR" push -q origin main
    local out; out="$(bash "$DOTS" update 2>&1)"; assert_status $? 0 "$out"
    assert_contains "$out" "install-called --yes"
}
test_update_reruns_interactively_when_consent_needed() {
    setup; git_fixture
    git clone -q --bare "$DOTFILES_DIR" "$HOME/remote.git"; git -C "$DOTFILES_DIR" remote add origin "$HOME/remote.git"
    git -C "$DOTFILES_DIR" fetch -q origin && git -C "$DOTFILES_DIR" branch -q -u origin/main
    printf '#!/bin/sh\n[ "$1" = --yes ] && exit 3\necho interactive-ok\n' > "$DOTFILES_DIR/install.sh"
    git -C "$DOTFILES_DIR" -c user.name=t -c user.email=t@t commit -q -am stub && git -C "$DOTFILES_DIR" push -q origin main
    local out; out="$(bash "$DOTS" update 2>&1)"; assert_status $? 0 "$out"
    assert_contains "$out" "interactive-ok"
}
test_doctor_reports_broken_link() {
    setup; install_links; rm "$HOME/.zshrc"; echo "not a link" > "$HOME/.zshrc"
    local out; out="$(bash "$DOTS" doctor --no-session 2>&1)"; assert_status $? 1
    assert_contains "$out" "✗"; assert_contains "$out" "zsh"
}
test_doctor_ok_for_links() {
    setup; install_links
    local out; out="$(bash "$DOTS" doctor --no-session 2>&1)"
    assert_contains "$out" "✓ Config files linked"
}
test_uninstall_round_trip_restores_original() {
    setup; printf 'my original zshrc\n' > "$HOME/.zshrc"; local before; before="$(sha256sum < "$HOME/.zshrc")"
    mkdir -p "$HOME/.config"; ln -s "$DOTFILES_DIR/quickshell/.config/quickshell" "$HOME/.config/quickshell"
    install_links; assert_link "$HOME/.zshrc" "dotfiles/zsh"
    local out; out="$(bash "$DOTS" uninstall --yes 2>&1)"; assert_status $? 0 "$out"
    [ ! -L "$HOME/.zshrc" ] || _fail ".zshrc still a link"
    assert_eq "$(sha256sum < "$HOME/.zshrc")" "$before"
    assert_eq "$(readlink "$HOME/.config/quickshell")" "$DOTFILES_DIR/quickshell/.config/quickshell"
    local leftover; leftover="$(find "$HOME" -path "$DOTFILES_DIR" -prune -o -type l -lname '*dotfiles*' -print | grep -v '/.config/quickshell$' || true)"
    assert_eq "$leftover" "" "links into the repo remain"
    assert_contains "$out" "dnf remove"
}
test_uninstall_restores_from_every_backup_folder() {
    setup; printf 'orig zshrc\n' > "$HOME/.zshrc"
    install_links                                    # backup A holds .zshrc
    local b="$HOME/.dotfiles-backup/29991231-235959"  # a later backup B
    mkdir -p "$b/.config"; printf 'orig foo\n' > "$b/.config/foo.conf"; printf 'moved\t.config/foo.conf\n' > "$b/MANIFEST"
    bash "$DOTS" uninstall --yes >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.zshrc")" "orig zshrc"
    assert_eq "$(cat "$HOME/.config/foo.conf")" "orig foo"
}
test_uninstall_prefers_the_earlier_of_two_backups() {
    setup; printf 'orig zshrc\n' > "$HOME/.zshrc"; install_links
    sleep 1.1                                        # backup folders are named by the second
    rm "$HOME/.zshrc"; printf 'rewritten later\n' > "$HOME/.zshrc"; install_links
    local out; out="$(bash "$DOTS" uninstall --yes 2>&1)"; assert_status $? 0 "$out"
    assert_eq "$(cat "$HOME/.zshrc")" "orig zshrc"
    assert_eq "$(cat "$HOME"/.dotfiles-backup/*/.zshrc)" "rewritten later" "the later file should be kept"
}
test_uninstall_does_not_replay_an_earlier_cycle() {
    setup; printf 'first\n' > "$HOME/.zshrc"; install_links; bash "$DOTS" uninstall --yes >/dev/null 2>&1
    sleep 1.1; printf 'second\n' > "$HOME/.zshrc"; install_links; sleep 1.1
    rm "$HOME/.zshrc"; printf 'second, rewritten\n' > "$HOME/.zshrc"; install_links
    bash "$DOTS" uninstall --yes >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.zshrc")" "second"
}
test_uninstall_restores_a_linked_config_folder() {
    setup; mkdir -p "$HOME/.config" "$HOME/mine/niri"; printf 'my niri\n' > "$HOME/mine/niri/config.kdl"
    ln -s "$HOME/mine/niri" "$HOME/.config/niri"; install_links
    echo 'output "X" {}' > "$HOME/.config/niri/local.kdl"
    local out; out="$(bash "$DOTS" uninstall --yes 2>&1)"; assert_status $? 0 "$out"
    assert_eq "$(readlink "$HOME/.config/niri")" "$HOME/mine/niri"
    assert_eq "$(cat "$HOME/.config/niri/config.kdl")" "my niri"
    assert_eq "$(cat "$HOME/.config/niri/local.kdl")" 'output "X" {}'
}
test_uninstall_reports_a_failed_restore() {
    setup; install_links
    local b="$HOME/.dotfiles-backup/29991231-235959"
    mkdir -p "$b/blocker"; printf 'x\n' > "$b/blocker/file"; printf 'moved\tblocker/file\n' > "$b/MANIFEST"
    printf 'a file where a folder is needed\n' > "$HOME/blocker"
    local out; out="$(bash "$DOTS" uninstall --yes 2>&1)"; assert_status $? 1 "$out"
    assert_contains "$out" "Couldn't restore ~/blocker/file"
    assert_file "$b/MANIFEST"; assert_file "$b/blocker/file"
}
test_uninstall_keeps_machine_local_files() {
    setup; install_links
    echo 'output "X" {}' > "$HOME/.config/niri/local.kdl"              # lands in the repo (folded dir)
    echo 'file:///x X' > "$HOME/.config/gtk-3.0/bookmarks"
    bash "$DOTS" uninstall --yes >/dev/null 2>&1
    [ ! -L "$HOME/.config/niri" ] || _fail "niri still linked"
    assert_eq "$(cat "$HOME/.config/niri/local.kdl")" 'output "X" {}'
    assert_eq "$(cat "$HOME/.config/gtk-3.0/bookmarks")" 'file:///x X'
}
test_doctor_checks_audio_visualizer() {
    setup; local out; out="$(bash "$DOTS" doctor --no-session 2>&1)"
    assert_contains "$out" "Audio visualizer"
}
test_doctor_fails_when_picked_editor_missing() {
    setup; install_links
    mkdir -p "$HOME/.config/dotfiles"; printf 'opt_zed=yes\nopt_zen=no\n' > "$HOME/.config/dotfiles/choices"
    local out; out="$(PATH="$TESTS_DIR/stubs:/usr/bin:/bin" bash "$DOTS" doctor --no-session 2>&1)"
    assert_contains "$out" "✗ Zed"; assert_not_contains "$out" "✗ Zen"
}
run_tests
