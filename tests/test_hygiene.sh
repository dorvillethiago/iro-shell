#!/usr/bin/env bash
# Repo hygiene: nothing personal or generated is tracked; zsh config is portable.
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

# The compositor is asked and told things in one file per compositor: the shell's in components/, the scripts' in lib/compositor.py.
check "the shell reads the compositor through Compositor.qml" '[ -z "$(grep -rlE "\bNiri\.|niri msg|\"niri\", *\"msg" quickshell --include="*.qml" | grep -vE "components/(Compositor|Niri)\.qml$")" ]'
check "the scripts reach it through lib/compositor.py" '! grep -rnE "\"niri\", *\"msg|NIRI_SOCKET" theme webapps --include="*" -I'
check "the shell finds its files through Paths.qml" '! grep -rnE "env\(\"HOME\"\) \+ \"/\.(iro|config/iro)" quickshell --include="*.qml" | grep -v "components/Paths.qml"'
check "no tracked __pycache__"        '[ "$(git ls-files | grep -c __pycache__)" = 0 ]'
check "gtk bookmarks untracked"       '[ -z "$(git ls-files gtk/.config/gtk-3.0/bookmarks)" ]'
check "gtk bookmarks ignored"         'git check-ignore -q gtk/.config/gtk-3.0/bookmarks'
check "niri local.kdl ignored"        'git check-ignore -q niri/.config/niri/local.kdl'
check "zshrc has no owner name"       '[ "$(grep -c dorville zsh/.zshrc)" = 0 ]'
check "yazi uses only terminal colors" '! grep -qE "#[0-9a-fA-F]{6}\b" yazi/.config/yazi/theme.toml'
check "zshrc parses"                  'zsh -n zsh/.zshrc'
check "fastfetch is a zsh function"   '[ "$(HOME=$(mktemp -d) zsh -c "source zsh/.zshrc >/dev/null 2>&1; whence -w fastfetch")" = "fastfetch: function" ]'
export manual; manual="$(sed -n '/Manual install with GNU Stow/,/^## /p' README.md)"
check "manual install writes a niri config" 'grep -q "> ~/.config/niri/config.kdl" <<<"$manual"'
check "manual install quotes \$HOME"     '! grep -q -- "--target=\$HOME" <<<"$manual"'
check "no OWNER placeholder in bootstrap/README" '! grep -n "OWNER" bootstrap.sh README.md'
check "non-interactive login zsh has ~/.local/bin" '[[ ":$(env -i HOME=/tmp/h ZDOTDIR="$PWD/zsh" PATH=/usr/bin:/bin zsh -lc "print \$PATH"):" == *":/tmp/h/.local/bin:"* ]]'
check "PATH has no duplicate ~/.local/bin in interactive zsh" '[ "$(env -i HOME=/tmp/h ZDOTDIR="$PWD/zsh" PATH=/usr/bin:/bin TERM=dumb zsh -ic "print -l \$path" 2>/dev/null | grep -c "^/tmp/h/.local/bin$")" = 1 ]'
check "zshrc ends cleanly without .zshrc.local" 'HOME=$(mktemp -d) zsh -f -c "source zsh/.zshrc >/dev/null 2>&1"'
check "docs have no personal home paths" '! git grep -q "/home/dorville" -- README.md ":(glob)docs/*.md"'
check "license files present"            '[ -s LICENSE ] && [ -s LICENSES/GPL-3.0-or-later.txt ]'
check "tests leave no cache in stow packages" '[ -z "$(find niri webapps -name __pycache__)" ]'
check "QML files with list delegates are Bound" '[ -z "$(grep -rlE "Repeater \{|delegate:|Variants \{" quickshell --include="*.qml" | xargs grep -L "^pragma ComponentBehavior: Bound")" ]'
# shellcheck disable=SC2034  # used inside the quoted check below
settings_qml=(quickshell/.config/quickshell/components/{SettingsDialog,AppearancePage,ThemesPage,IslandPage,WallpaperPage,WebAppsPage,DefaultAppsPage,DisplayPage,GeneralPage,InputPage,WindowsPage,CreateWebAppDialog}.qml quickshell/.config/quickshell/components/{settings,appearance,wallpaper,webapps,defaultapps,display,general,input,windows,webappdialog})
check "settings text uses the Type roles" '! grep -rnE "font\.pixelSize: *[0-9]" "${settings_qml[@]}"'
check "QML text takes its font from Type"  'python3 -B tests/qml_fonts.py quickshell/.config/quickshell'
check "the kanji is 色 everywhere"        '! git grep -InF "$(printf "\351\201\223")" && git grep -q "色" -- fastfetch theme/apply.py'
check "every list with a scroll marker fades its edges" '[ -z "$(grep -rl "ScrollPill {" quickshell --include="*.qml" | xargs grep -L "ScrollFade {")" ]'
check "QML tests don't use generators"    '! grep -nE "function ?\*|yield " tests/qml/*.qml'
exit $fail
