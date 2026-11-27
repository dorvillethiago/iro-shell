#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR/theme"
    cp "$REPO_DIR/theme/default-wallpaper.png" "$DOTFILES_DIR/theme/"
    printf 'import os\nd=os.path.expanduser("~/.cache/theme"); os.makedirs(d, exist_ok=True)\nopen(os.path.join(d,"niri.kdl"),"w").write("layout {}\\n")\n' > "$DOTFILES_DIR/theme/apply.py"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"
    # shellcheck disable=SC1090
    for f in "$REPO_DIR"/lib/steps/6*.sh "$REPO_DIR"/lib/steps/7*.sh "$REPO_DIR"/lib/steps/8*.sh; do source "$f"; done
}

test_local_kdl_created_only_if_missing() {
    setup; plan_configure; assert_contains "${PLAN[*]}" "local.kdl"
    apply_configure >/dev/null 2>&1; assert_status $? 0
    assert_file "$HOME/.config/niri/local.kdl"
    echo 'output "X" {}' > "$HOME/.config/niri/local.kdl"
    apply_configure >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.config/niri/local.kdl")" 'output "X" {}'
}
test_theme_generated() {
    setup; apply_configure >/dev/null 2>&1; assert_file "$HOME/.cache/theme/niri.kdl"
}
test_wallpaper_seeded_only_into_empty_dir() {
    setup; apply_configure >/dev/null 2>&1
    assert_file "$HOME/Wallpapers/default-wallpaper.png"
    setup; mkdir -p "$HOME/Wallpapers"; echo x > "$HOME/Wallpapers/mine.jpg"
    apply_configure >/dev/null 2>&1
    assert_no_file "$HOME/Wallpapers/default-wallpaper.png"
}
test_second_configure_plans_nothing() {
    setup; apply_configure >/dev/null 2>&1; PLAN=(); plan_configure; assert_eq "${#PLAN[@]}" 0
}
test_optional_defaults_zen_and_zed_on_webapps_off() {
    setup; DOTS_ASSUME_DEFAULTS=1; choose_optional >/dev/null
    assert_eq "$(choices_get opt_webapps)" "no"; assert_eq "$(choices_get opt_zen)" "yes"; assert_eq "$(choices_get opt_zed)" "yes"
}
test_optional_choices_remembered_under_yes() {
    setup; printf '1\n3\n\n' > "$DOTS_TTY"; choose_optional >/dev/null   # web apps on, Zed off
    assert_eq "$(choices_get opt_webapps)" "yes"; assert_eq "$(choices_get opt_zed)" "no"; assert_eq "$(choices_get opt_zen)" "yes"
    DOTS_ASSUME_DEFAULTS=1; choose_optional >/dev/null
    assert_eq "$(choices_get opt_webapps)" "yes"; assert_eq "$(choices_get opt_zed)" "no"
}
test_zen_installed_only_with_copr_consent() {
    setup; choices_set opt_zen yes; choices_set copr_zen yes
    plan_optional >/dev/null; assert_contains "${PLAN[*]}" "Zen Browser"
    PLAN=(); choices_set copr_zen no; plan_optional >/dev/null; assert_not_contains "${PLAN[*]}" "Zen Browser"
}
test_chsh_not_called_under_yes_without_consent() {
    setup; DOTS_ASSUME_DEFAULTS=1 STUB_LOGIN_SHELL=/bin/bash
    plan_shell >/dev/null; assert_contains "${PENDING_CONSENT[*]}" "chsh_zsh"
    apply_shell >/dev/null 2>&1
    assert_not_contains "$(cat "$STUB_LOG")" "chsh"
}
test_chsh_called_with_consent() {
    setup; choices_set chsh_zsh yes; export STUB_LOGIN_SHELL=/bin/bash
    plan_shell; assert_eq "${#PLAN[@]}" 1
    apply_shell >/dev/null 2>&1; assert_contains "$(cat "$STUB_LOG")" "chsh -s"
}
test_zsh_already_login_shell_plans_nothing() {
    setup; export STUB_LOGIN_SHELL=/usr/bin/zsh; plan_shell; assert_eq "${#PLAN[@]}" 0
}
run_tests
