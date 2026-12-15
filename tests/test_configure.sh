#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR/theme"
    cp "$REPO_DIR/theme/default-wallpaper.png" "$DOTFILES_DIR/theme/"
    printf 'import os\nd=os.path.expanduser("~/.cache/theme"); os.makedirs(d, exist_ok=True)\nopen(os.path.join(d,"niri.kdl"),"w").write("layout {}\\n")\n' > "$DOTFILES_DIR/theme/apply.py"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"; source "$REPO_DIR/lib/browser.sh"
    export DOTS_APP_DIRS="$HOME/apps"; mkdir -p "$DOTS_APP_DIRS"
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
test_apps_set_to_dark_mode() {
    setup; plan_configure; assert_contains "${PLAN[*]}" "dark mode"
    apply_configure >/dev/null 2>&1
    assert_eq "$(gsettings get org.gnome.desktop.interface color-scheme)" "'prefer-dark'"
}
test_dark_mode_not_claimed_when_it_was_not_saved() {
    setup; export STUB_GSETTINGS=/dev/null   # like gsettings without a session bus: exits 0, keeps nothing
    local out; out="$(apply_configure 2>&1)"
    assert_contains "$out" "Couldn't save dark mode"
}
test_apps_set_to_iro_cursor() {
    setup; plan_configure; assert_contains "${PLAN[*]}" "cursor"
    apply_configure >/dev/null 2>&1
    assert_eq "$(gsettings get org.gnome.desktop.interface cursor-theme)" "'Windows-11-Cursors-Concept-Dark'"
    assert_eq "$(gsettings get org.gnome.desktop.interface cursor-size)" "'24'"
}
test_cursor_named_alike_everywhere_and_shipped() {
    setup
    local t="$REPO_DIR/cursors/.local/share/icons/$CURSOR_THEME"
    assert_file "$t/index.theme"; assert_file "$t/cursors/default"; assert_file "$t/cursors/pointer"; assert_file "$t/cursors/text"
    assert_file "${t%-Dark}-Light/cursors/default"   # kept for a later light option
    assert_contains "$(cat "$REPO_DIR/niri/.config/niri/config.kdl")" "xcursor-theme \"$CURSOR_THEME\""
    assert_contains "$(cat "$REPO_DIR/niri/.config/niri/config.kdl")" "xcursor-size $CURSOR_SIZE"
    local v; for v in 3.0 4.0; do
        assert_contains "$(cat "$REPO_DIR/gtk/.config/gtk-$v/settings.ini")" "gtk-cursor-theme-name=$CURSOR_THEME"
    done
}
test_cursor_not_claimed_when_it_was_not_saved() {
    setup; export STUB_GSETTINGS=/dev/null
    local out; out="$(apply_configure 2>&1)"
    assert_contains "$out" "Couldn't save the cursor"
}
test_apps_set_to_papirus_icons() {
    setup; plan_configure; assert_contains "${PLAN[*]}" "Papirus"
    apply_configure >/dev/null 2>&1
    assert_eq "$(gsettings get org.gnome.desktop.interface icon-theme)" "'Papirus-Dark'"
    local v; for v in 3.0 4.0; do
        assert_contains "$(cat "$REPO_DIR/gtk/.config/gtk-$v/settings.ini")" "gtk-icon-theme-name=$ICON_THEME"
    done
    assert_contains "$(cat "$REPO_DIR/packages/fedora.txt")" "papirus-icon-theme-dark"
}
test_icons_not_claimed_when_they_were_not_saved() {
    setup; export STUB_GSETTINGS=/dev/null
    local out; out="$(apply_configure 2>&1)"
    assert_contains "$out" "Couldn't save the icons"
}
test_btop_seeded_only_if_missing() {
    setup; plan_configure; assert_contains "${PLAN[*]}" "btop"
    apply_configure >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.config/btop/btop.conf")" "$(printf '%s\n' 'color_theme = "iro"' 'theme_background = false')"
    echo 'theme_background = true' > "$HOME/.config/btop/btop.conf"
    apply_configure >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.config/btop/btop.conf")" "theme_background = true"
}
test_btop_on_default_switched_once() {
    setup; mkdir -p "$HOME/.config/btop"
    printf '%s\n' 'color_theme = "Default"' 'update_ms = 2000' > "$HOME/.config/btop/btop.conf"
    plan_configure; assert_contains "${PLAN[*]}" "btop"
    apply_configure >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.config/btop/btop.conf")" "$(printf '%s\n' 'color_theme = "iro"' 'update_ms = 2000')"
    assert_contains "$(cat "$STUB_LOG")" "pkill -USR2 -x -u $(id -u) btop"
    sed -i 's/"iro"/"Default"/' "$HOME/.config/btop/btop.conf"
    PLAN=(); plan_configure; apply_configure >/dev/null 2>&1
    assert_eq "${PLAN[*]}" ""
    assert_contains "$(cat "$HOME/.config/btop/btop.conf")" 'color_theme = "Default"'
}
test_btop_other_theme_left_alone() {
    setup; mkdir -p "$HOME/.config/btop"; echo 'color_theme = "nord"' > "$HOME/.config/btop/btop.conf"
    apply_configure >/dev/null 2>&1
    assert_eq "$(cat "$HOME/.config/btop/btop.conf")" 'color_theme = "nord"'
}
test_btop_seed_counts_as_the_switch() {
    setup; apply_configure >/dev/null 2>&1
    sed -i 's/"iro"/"Default"/' "$HOME/.config/btop/btop.conf"
    apply_configure >/dev/null 2>&1
    assert_contains "$(cat "$HOME/.config/btop/btop.conf")" 'color_theme = "Default"'
}
test_second_configure_plans_nothing() {
    setup; apply_configure >/dev/null 2>&1; PLAN=(); plan_configure; assert_eq "${#PLAN[@]}" 0
}
add_browser() { printf '[Desktop Entry]\nExec=x\nCategories=Network;WebBrowser;\nMimeType=text/html;x-scheme-handler/https;\n' > "$DOTS_APP_DIRS/$1"; }
set_default() { mkdir -p "$HOME/.config"; printf '[Default Applications]\nx-scheme-handler/https=%s;\n' "$1" > "$HOME/.config/mimeapps.list"; }
unattended() { DOTS_ASSUME_DEFAULTS=1 choose_optional >/dev/null; }
pick() { choices_get opt_browser; }
# fresh: setup again within one test.
fresh() { setup; unset UI_FD DOTS_CHOICES; DOTS_STATE_DIR="$HOME/.config/dotfiles"; DOTS_CHOICES="$DOTS_STATE_DIR/choices"; }

test_unattended_takes_firefox_without_a_browser() {
    setup; unattended; assert_eq "$(pick)" firefox; assert_eq "$(choices_get opt_webapps)" no
    plan_optional; assert_contains "${PLAN[*]}" "install Firefox"
}
test_unattended_keeps_an_existing_browser() {
    setup; add_browser brave.desktop; unattended; assert_eq "$(pick)" keep
    plan_optional; assert_eq "${#PLAN[@]}" 0
    apply_optional >/dev/null 2>&1; assert_eq "$(grep -cE '^(dnf|gio)' "$STUB_LOG")" 0
}
test_other_https_handlers_are_not_browsers() {
    setup; printf '[Desktop Entry]\nCategories=Network;\nMimeType=x-scheme-handler/https;\n' > "$DOTS_APP_DIRS/meet.desktop"
    unattended; assert_eq "$(pick)" firefox
}
test_old_zen_answers_carry_over() {
    setup; choices_set opt_zen yes; unattended; assert_eq "$(pick)" zen
    fresh; choices_set opt_zen no; unattended; assert_eq "$(pick)" none
    fresh; choices_set opt_zen no; add_browser brave.desktop; unattended; assert_eq "$(pick)" keep
}
test_keep_is_offered_only_with_a_browser() {
    setup; printf '\e[A\e[A\e[A\n\n' > "$DOTS_TTY"; choose_optional >/dev/null; assert_eq "$(pick)" firefox
    fresh; add_browser brave.desktop; printf '\e[A\e[A\e[A\n\n' > "$DOTS_TTY"; choose_optional >/dev/null; assert_eq "$(pick)" keep
}
test_picked_browser_and_extras_are_remembered() {
    setup; printf '\e[B\n \n' > "$DOTS_TTY"; choose_optional >/dev/null   # Zen; web apps on
    assert_eq "$(pick)" zen; assert_eq "$(choices_get opt_webapps)" yes
    unattended; assert_eq "$(pick)" zen; assert_eq "$(choices_get opt_webapps)" yes
}
test_kept_browser_gone_later_installs_nothing_unattended() {
    setup; choices_set opt_browser keep; unattended; plan_optional
    assert_eq "$(pick)" keep; assert_eq "${#PLAN[@]}" 0
}
test_zen_installed_only_with_copr_consent() {
    setup; choices_set opt_browser zen; choices_set copr_zen yes
    plan_optional; assert_contains "${PLAN[*]}" "Zen Browser"
    PLAN=(); choices_set copr_zen no; plan_optional; assert_eq "${#PLAN[@]}" 0
    apply_optional >/dev/null 2>&1; assert_not_contains "$(cat "$STUB_LOG")" "dnf install"
}
test_picked_browser_becomes_default_when_none_is_set() {
    setup; choices_set opt_browser firefox; echo firefox > "$STUB_RPM_INSTALLED"; add_browser org.mozilla.firefox.desktop
    plan_optional; assert_contains "${PLAN[*]}" "make Firefox the default"
    apply_optional >/dev/null 2>&1; assert_status $? 0
    assert_contains "$(cat "$STUB_LOG")" "gio mime x-scheme-handler/https org.mozilla.firefox.desktop"
    assert_contains "$(cat "$STUB_LOG")" "gio mime text/html org.mozilla.firefox.desktop"
}
test_a_default_already_set_is_left_alone() {
    setup; choices_set opt_browser firefox; echo firefox > "$STUB_RPM_INSTALLED"; add_browser org.mozilla.firefox.desktop
    add_browser brave.desktop; set_default brave.desktop
    plan_optional; assert_eq "${#PLAN[@]}" 0
    apply_optional >/dev/null 2>&1; assert_eq "$(grep -c '^gio' "$STUB_LOG")" 0
}
test_a_default_that_is_gone_counts_as_unset() {
    setup; choices_set opt_browser firefox; echo firefox > "$STUB_RPM_INSTALLED"; add_browser org.mozilla.firefox.desktop
    set_default gone.desktop; plan_optional; assert_contains "${PLAN[*]}" "make Firefox the default"
}
test_vesktop_is_off_unless_asked_for() {
    setup; unattended; assert_eq "$(choices_get opt_vesktop)" no
    plan_optional; assert_not_contains "${PLAN[*]}" "Vesktop"
}
test_vesktop_is_installed_for_the_user_and_themed_before_its_first_start() {
    setup; choices_set opt_browser keep; choices_set opt_vesktop yes
    plan_optional; assert_contains "${PLAN[*]}" "install Vesktop"
    apply_optional >/dev/null 2>&1; assert_status $? 0
    assert_contains "$(cat "$STUB_LOG")" "flatpak install --user -y --noninteractive flathub dev.vencord.Vesktop"
    assert_not_contains "$(cat "$STUB_LOG")" "sudo flatpak"
    assert_file "$HOME/.cache/theme/niri.kdl"   # the theme engine (a fake here) ran after it; test_apply.py covers what it writes
}
test_vesktop_already_there_is_not_installed_again() {
    setup; choices_set opt_browser keep; choices_set opt_vesktop yes; echo dev.vencord.Vesktop > "$STUB_FLATPAK_INSTALLED"
    plan_optional; assert_eq "${#PLAN[@]}" 0
    apply_optional >/dev/null 2>&1; assert_not_contains "$(cat "$STUB_LOG")" "flatpak install"
}
# same_file A B: without cmp, which CI's Fedora lacks
same_file() { python3 -c 'import filecmp, sys; sys.exit(not filecmp.cmp(sys.argv[1], sys.argv[2], shallow=False))' "$1" "$2"; }
# with_web_apps: web apps picked, their files in the repo, a fake webapp that logs its call
with_web_apps() {
    choices_set opt_browser keep; choices_set opt_webapps yes; echo chromium > "$STUB_RPM_INSTALLED"
    cp -R "$REPO_DIR/theme/firefox" "$DOTFILES_DIR/theme/"
    mkdir -p "$HOME/.local/bin"; printf '#!/bin/sh\necho "webapp $*" >> "$STUB_LOG"\n' > "$HOME/.local/bin/webapp"
    chmod +x "$HOME/.local/bin/webapp"
}
test_web_apps_get_the_live_theme_in_firefoxs_folder() {
    setup; with_web_apps
    plan_optional; assert_contains "${PLAN[*]}" "without a restart"
    apply_optional >/dev/null 2>&1; assert_status $? 0
    same_file "$REPO_DIR/theme/firefox/iro.cfg" "$DOTS_FIREFOX_LIB/iro-webapps.cfg" || _fail "the script isn't in Firefox's folder"
    same_file "$REPO_DIR/theme/firefox/iro-webapps.js" "$DOTS_FIREFOX_LIB/defaults/pref/iro-webapps.js" || _fail "the pref that runs it isn't"
    assert_contains "$(cat "$STUB_LOG")" "sudo install"
    # the profiles are brought in line after it
    assert_eq "$(grep -n -e 'sudo install' -e 'webapp sync' "$STUB_LOG" | tail -1 | cut -d: -f2-)" "webapp sync"
    PLAN=(); plan_optional; assert_eq "${#PLAN[@]}" 0
}
test_live_theme_stays_out_beside_another_startup_script() {
    setup; with_web_apps; mkdir -p "$DOTS_FIREFOX_LIB/defaults/pref"
    echo 'pref("general.config.filename", "mine.cfg");' > "$DOTS_FIREFOX_LIB/defaults/pref/mine.js"
    plan_optional; assert_eq "${#PLAN[@]}" 0
    local out; out="$(apply_optional 2>&1)"; assert_status $? 0 "$out"
    assert_contains "$out" "another startup script"
    [ ! -e "$DOTS_FIREFOX_LIB/iro-webapps.cfg" ] || _fail "installed beside someone else's script"
}
test_live_theme_taken_out_when_web_apps_are_turned_off() {
    setup; with_web_apps; apply_optional >/dev/null 2>&1
    choices_set opt_webapps no; PLAN=(); plan_optional; assert_contains "${PLAN[*]}" "theme out of Firefox"
    apply_optional >/dev/null 2>&1; assert_status $? 0
    [ ! -e "$DOTS_FIREFOX_LIB/iro-webapps.cfg" ] && [ ! -e "$DOTS_FIREFOX_LIB/defaults/pref/iro-webapps.js" ] || _fail "still in Firefox's folder"
    PLAN=(); plan_optional; assert_eq "${#PLAN[@]}" 0
}
# with_zen: Zen installed, Iro's script in the repo, a theme engine that logs its runs
with_zen() {
    choices_set opt_browser keep; touch "$DOTS_ZEN_LIB/application.ini"
    cp -R "$REPO_DIR/theme/firefox" "$DOTFILES_DIR/theme/"
    printf 'import os\nopen(os.environ["STUB_LOG"], "a").write("apply.py\\n")\n' > "$DOTFILES_DIR/theme/apply.py"
}
test_zen_gets_the_live_theme_and_the_theme_runs_again() {
    setup; with_zen
    plan_optional; assert_contains "${PLAN[*]}" "Zen change colors without a restart"
    apply_optional >/dev/null 2>&1; assert_status $? 0
    same_file "$REPO_DIR/theme/firefox/iro.cfg" "$DOTS_ZEN_LIB/iro-zen.cfg" || _fail "the script isn't in Zen's folder"
    same_file "$REPO_DIR/theme/firefox/iro-zen.js" "$DOTS_ZEN_LIB/defaults/pref/iro-zen.js" || _fail "the pref that runs it isn't"
    # after it, so the profiles lose the CSS that would win over the live one
    assert_eq "$(grep -n -e 'sudo install' -e 'apply.py' "$STUB_LOG" | tail -1 | cut -d: -f2-)" "apply.py"
    [ ! -e "$DOTS_FIREFOX_LIB/iro-webapps.cfg" ] || _fail "web apps weren't picked"
    PLAN=(); plan_optional; assert_eq "${#PLAN[@]}" 0
}
test_without_zen_nothing_goes_into_its_folder() {
    setup; choices_set opt_browser keep; cp -R "$REPO_DIR/theme/firefox" "$DOTFILES_DIR/theme/"
    plan_optional; assert_eq "${#PLAN[@]}" 0
    apply_optional >/dev/null 2>&1; [ ! -e "$DOTS_ZEN_LIB/iro-zen.cfg" ] || _fail "installed without Zen"
}
test_zen_live_theme_stays_out_beside_another_startup_script() {
    setup; with_zen; mkdir -p "$DOTS_ZEN_LIB/defaults/pref"
    echo 'pref("general.config.filename", "mine.cfg");' > "$DOTS_ZEN_LIB/defaults/pref/mine.js"
    plan_optional; assert_eq "${#PLAN[@]}" 0
    local out; out="$(apply_optional 2>&1)"; assert_status $? 0 "$out"
    assert_contains "$out" "another startup script"
    [ ! -e "$DOTS_ZEN_LIB/iro-zen.cfg" ] || _fail "installed beside someone else's script"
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
