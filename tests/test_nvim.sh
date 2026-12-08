#!/usr/bin/env bash
# Neovim's "iro" color scheme (package nvim), run headless in a temp HOME.
source "$(dirname "$0")/lib.sh"

if ! command -v nvim >/dev/null; then echo "SKIP Neovim theme (nvim not installed)"; exit 0; fi

setup() {
    export HOME; HOME="$(mk_home)"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_CONFIG_DIRS XDG_DATA_DIRS NVIM_APPNAME VIMINIT
    mkdir -p "$HOME/.local/share/nvim"
    cp -R "$REPO_DIR/nvim/.local/share/nvim/site" "$HOME/.local/share/nvim/"
}
theme() {   # theme ACCENT: what apply.py writes, replaced the way it replaces it
    mkdir -p "$HOME/.cache/theme"
    printf '{"accent": "%s", "background": "#111111"}\n' "$1" > "$HOME/.cache/theme/.new"
    mv "$HOME/.cache/theme/.new" "$HOME/.cache/theme/theme.json"
}
config() { mkdir -p "$HOME/.config/nvim"; printf '%s\n' "$1" > "$HOME/.config/nvim/init.lua"; }
# nv LUA: run LUA in Neovim after startup and print what it writes
nv() { (cd "$HOME" && timeout 20 nvim --headless -i NONE -c "lua $1" -c 'qa!' 2>&1); }
SCHEME='io.stdout:write(vim.g.colors_name or "none")'
ACCENT='("#%06x"):format(vim.api.nvim_get_hl(0, { name = "CursorLineNr" }).fg)'

test_iro_is_used_when_no_config_chose_a_scheme() {
    setup; theme "#e0936a"
    assert_eq "$(nv "$SCHEME")" "iro"
}
test_a_scheme_from_the_config_wins() {
    setup; theme "#e0936a"; config 'vim.cmd.colorscheme("habamax")'
    assert_eq "$(nv "$SCHEME")" "habamax"
}
test_nothing_happens_without_the_desktops_theme() {
    setup
    assert_eq "$(nv "$SCHEME")" "none"
    assert_eq "$(nv "vim.cmd.colorscheme('iro'); $SCHEME")" "iro"   # still there to pick
}
test_plugin_managers_that_skip_plugin_files_keep_their_choice() {
    setup; theme "#e0936a"; config 'vim.go.loadplugins = false'   # what lazy.nvim does
    assert_eq "$(nv "$SCHEME")" "none"
}
test_colors_follow_the_accent() {
    setup; theme "#e0936a"; local warm; warm="$(nv "io.stdout:write($ACCENT)")"
    assert_eq "$warm" "$(nv 'io.stdout:write(require("iro").palette().accent)')" "line number isn't the accent"
    theme "#6a9be0"; local cold; cold="$(nv "io.stdout:write($ACCENT)")"
    assert_ne "$warm" "$cold"
}
test_recolors_when_the_desktop_changes_accent() {
    setup; theme "#e0936a"
    local cold; cold="$(theme "#6a9be0"; nv "io.stdout:write($ACCENT)")"; theme "#e0936a"
    local out; out="$(nv "
      local f = '$HOME/.cache/theme/'
      vim.fn.writefile({ '{\"accent\": \"#6a9be0\", \"background\": \"#111111\"}' }, f .. '.new')
      vim.uv.fs_rename(f .. '.new', f .. 'theme.json')
      vim.wait(3000, function() return $ACCENT == '$cold' end, 20)
      io.stdout:write($ACCENT)")"
    assert_eq "$out" "$cold"
}
test_a_scheme_picked_later_is_not_replaced_on_change() {
    setup; theme "#e0936a"
    local out; out="$(nv "
      vim.cmd.colorscheme('habamax')
      local f = '$HOME/.cache/theme/'
      vim.fn.writefile({ '{\"accent\": \"#6a9be0\", \"background\": \"#111111\"}' }, f .. '.new')
      vim.uv.fs_rename(f .. '.new', f .. 'theme.json')
      vim.wait(500, function() return false end, 20)
      $SCHEME")"
    assert_eq "$out" "habamax"
}
test_palette_stays_readable_for_every_accent() {
    local out; out="$(nvim --clean -l "$REPO_DIR/tests/nvim_palette.lua" 2>&1)"; assert_status $? 0 "$out"
}
run_tests
