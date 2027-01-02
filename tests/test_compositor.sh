#!/usr/bin/env bash
# niri's config uses Iro and stays the user's: what the installer does with each kind it finds.
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    with_stubs
    export DOTS_TTY; DOTS_TTY="$(mktemp)"
    export DOTFILES_DIR="$HOME/dotfiles"; mkdir -p "$DOTFILES_DIR" "$HOME/.config" "$HOME/bin" "$HOME/.cache/dotfiles"
    cp -R "$REPO_DIR"/{niri,compositors,settings,lib,iros} "$DOTFILES_DIR/"
    rm -f "$DOTFILES_DIR/niri/.config/niri/local.kdl"    # git-ignored, machine-local
    # A niri that refuses a config with Iro in it while what Iro brings has the word REFUSED
    printf '#!/bin/sh\n! { grep -qs "iro/niri.kdl" "$3" && grep -qs REFUSED "$HOME/.config/iro/niri.kdl"; }\n' > "$HOME/bin/niri"; chmod +x "$HOME/bin/niri"
    export PATH="$HOME/bin:$PATH" DOTS_NIRI_DEFAULT="$HOME/default-config.kdl"
    printf 'binds {\n    Mod+T { spawn "alacritty"; }\n}\n' > "$DOTS_NIRI_DEFAULT"
    source "$REPO_DIR/lib/ui.sh"; source "$REPO_DIR/lib/common.sh"
    source "$REPO_DIR/lib/steps/50-links.sh"; source "$REPO_DIR/lib/steps/65-compositor.sh"
    C="$HOME/.config/niri/config.kdl"
}
old_install() { ln -s ../dotfiles/niri/.config/niri "$HOME/.config/niri"; }    # as stow linked it
own_config() { mkdir -p "$HOME/.config/niri"; printf 'binds {\n    Mod+Q { close-window; }\n    Super+D { spawn "fuzzel"; }\n    // Mod+V { spawn "x"; }\n}' > "$C"; }
plan() { PLAN=(); plan_compositor; printf '%s\n' "${PLAN[@]}"; }
apply() { apply_compositor >/dev/null 2>&1; }
count() { grep -cF -- "$1" "$C"; }
is_settled() { assert_eq "$(niri_config_state)" ready; assert_eq "$(plan)" ""; local b; b="$(sha256sum < "$C")"; apply; assert_eq "$(sha256sum < "$C")" "$b"; }

test_the_starter_still_works_linked_after_only_a_git_pull() {
    setup; old_install
    local path; path="$(sed -nE 's/^include "~\/(.*iro\/niri\.kdl)"$/\1/p' "$C")"
    assert_file "$HOME/$path"
}
test_fresh_home_gets_the_starter() {
    setup; assert_contains "$(plan)" "start from"; apply; assert_status $? 0
    [ ! -L "$C" ] || _fail "should be a file"; assert_eq "$(count "$IRO_LINE")" 1
    assert_not_contains "$(cat "$C")" "~/dotfiles/compositors"; assert_contains "$(cat "$C")" "Mod+Q"
    assert_eq "$(choices_get niri_config)" starter; is_settled
}
test_a_linked_folder_becomes_the_users_with_everything_in_it() {
    setup; old_install; echo 'output "X" {}' > "$HOME/.config/niri/local.kdl"; echo mine > "$HOME/.config/niri/other.kdl"
    assert_contains "$(plan)" "your own file"; apply; assert_status $? 0
    [ ! -L "$HOME/.config/niri" ] && [ ! -L "$C" ] || _fail "still a link"
    assert_eq "$(cat "$HOME/.config/niri/local.kdl")" 'output "X" {}'; assert_eq "$(cat "$HOME/.config/niri/other.kdl")" mine
    assert_eq "$(stat -c %a "$HOME/.config/niri")" 755; assert_eq "$(count "$IRO_LINE")" 1
    assert_eq "$(find "$HOME/.config" -maxdepth 1 -name '.niri.*' | wc -l)" 0
    assert_eq "$(cat "$DOTFILES_DIR/niri/.config/niri/local.kdl")" 'output "X" {}' "the repo's copy stays, to go back"
    cmp -s "$REPO_DIR/niri/.config/niri/config.kdl" "$DOTFILES_DIR/niri/.config/niri/config.kdl" || _fail "the repo's starter changed"
    is_settled
}
test_a_linked_folder_moves_without_mv_exchange_too() {
    setup; old_install; echo x > "$HOME/.config/niri/local.kdl"
    printf '#!/bin/sh\n[ "$1" = --exchange ] && exit 1\nexec /usr/bin/mv "$@"\n' > "$HOME/bin/mv"; chmod +x "$HOME/bin/mv"
    apply; assert_status $? 0; assert_file "$HOME/.config/niri/local.kdl"; is_settled
}
test_a_linked_file_becomes_the_users() {
    setup; mkdir -p "$HOME/.config/niri"; echo x > "$HOME/.config/niri/local.kdl"; ln -s "$DOTFILES_DIR/niri/.config/niri/config.kdl" "$C"
    apply; assert_status $? 0; [ ! -L "$C" ] || _fail "still a link"
    assert_eq "$(cat "$HOME/.config/niri/local.kdl")" x; assert_eq "$(ls -A "$HOME/.config/niri" | wc -l)" 2; is_settled
}
test_an_edit_to_the_starter_survives_an_update() {
    setup; apply; echo '// mine' >> "$C"; echo '// newer' >> "$DOTFILES_DIR/niri/.config/niri/config.kdl"
    is_settled; assert_contains "$(cat "$C")" "// mine"; assert_not_contains "$(cat "$C")" "// newer"
}
test_niris_default_config_is_replaced_and_kept() {
    setup; mkdir -p "$HOME/.config/niri"; cp "$DOTS_NIRI_DEFAULT" "$C"
    assert_contains "$(plan)" "default config"; apply; assert_status $? 0
    cmp -s "$HOME"/.dotfiles-backup/*/.config/niri/config.kdl "$DOTS_NIRI_DEFAULT" || _fail "no backup"; is_settled
}
test_ones_own_config_only_gains_the_lines() {
    setup; own_config; local before; before="$(cat "$C")"
    local p; p="$(plan)"; assert_contains "$p" "add Iro to your niri config"
    assert_contains "$p" "become Iro's: Mod+D"; assert_not_contains "$p" "Mod+Q"; assert_not_contains "$p" "Mod+V"
    apply; assert_status $? 0
    assert_eq "$(head -n 5 "$C")" "$before"; assert_eq "$(tail -n +6 "$C")" "$IRO_COMMENT"$'\n'"$IRO_LINE"$'\n'"$MONITORS_LINE"
    assert_eq "$(cat "$HOME"/.dotfiles-backup/*/.config/niri/config.kdl)" "$before"
    assert_contains "$(cat "$DOTS_STATE_DIR/settings.json")" '"key_guide": false'
    assert_eq "$(choices_get niri_config)" own; is_settled
}
test_ones_own_config_in_a_linked_folder_stays_there() {
    setup; own_config; mkdir "$HOME/mine"; mv "$HOME/.config/niri" "$HOME/mine/niri"; ln -s "$HOME/mine/niri" "$HOME/.config/niri"
    apply; assert_status $? 0; assert_link "$HOME/.config/niri" "mine/niri"; assert_eq "$(grep -cF "$IRO_LINE" "$HOME/mine/niri/config.kdl")" 1
}
test_a_config_niri_would_refuse_is_left_as_it_was() {
    setup; own_config; mkdir -p "$HOME/.config/iro"; echo REFUSED > "$HOME/.config/iro/niri.kdl"
    local b; b="$(sha256sum < "$C")"; apply; assert_status $? 1; assert_eq "$(sha256sum < "$C")" "$b"
}
test_a_config_that_starts_the_shell_itself_is_not_touched() {
    setup; own_config; printf '\nspawn-at-startup "qs"\n' >> "$C"; local b; b="$(sha256sum < "$C")"
    assert_contains "$(plan_compositor 2>&1)" "two shells"; apply; assert_eq "$(sha256sum < "$C")" "$b"
}
test_a_dangling_config_is_kept_and_replaced() {
    setup; ln -s /nonexistent/niri "$HOME/.config/niri"; apply; assert_status $? 0
    assert_eq "$(readlink "$HOME"/.dotfiles-backup/*/.config/niri)" /nonexistent/niri; is_settled
}
test_uninstall_takes_the_lines_out_of_ones_own_config() {
    setup; own_config; echo >> "$C"; local b; b="$(sha256sum < "$C")"; apply; niri_leave_iro >/dev/null 2>&1
    assert_eq "$(sha256sum < "$C")" "$b"
}
test_uninstall_moves_the_starter_out_of_the_way() {
    setup; apply; echo '// mine' >> "$C"; niri_leave_iro >/dev/null 2>&1; assert_no_file "$C"; assert_contains "$(cat "$C.iro")" "// mine"
}
test_uninstall_of_an_install_that_was_never_moved() {
    setup; old_install; echo x > "$HOME/.config/niri/local.kdl"; niri_leave_iro; assert_no_file "$HOME/.config/niri"; assert_file "$DOTFILES_DIR/niri/.config/niri/local.kdl"
}
run_tests
