#!/usr/bin/env bash
# Tests for iros/.local/bin/appimage. The AppImages are small fakes: shell scripts that
# answer --appimage-extract like the real runtime, from a folder of files.
source "$(dirname "$0")/lib.sh"
TOOL="$REPO_DIR/iros/.local/bin/appimage"

setup() {
    export HOME; HOME="$(mk_home)"
    unset XDG_DATA_HOME
    APPS="$HOME/.local/share/applications"; ICONS="$HOME/.local/share/icons/appimage"
    mkdir -p "$HOME/Downloads"
}

# tool ARGS...: the real script, except that a fake counts as a Linux program.
tool() { bash -c 'source "$1"; shift; is_elf() { :; }; main "$@"' _ "$TOOL" "$@"; }

# fake NAME: an empty fake in ~/Downloads with its payload folder; add files to "$PAYLOAD".
fake() {
    PAYLOAD="$HOME/payload-$1"; mkdir -p "$PAYLOAD"
    FAKE="$HOME/Downloads/$1"
    cat > "$FAKE" <<EOF
#!/usr/bin/env bash
[ "\$1" = --appimage-extract ] || exit 1
out="\$PWD/squashfs-root"
cd $(printf '%q' "$PAYLOAD") || exit 1
find . \\( -type f -o -type l \\) -printf '%P\\n' | while IFS= read -r p; do
    case "\$p" in \$2) mkdir -p "\$out/\$(dirname "\$p")"; cp -P "\$p" "\$out/\$p" ;; esac
done
EOF
}

# electron_fake: shaped like CurseForge's: own entry with arguments, a window class,
# link types and an action; icon named by Icon= at the top.
electron_fake() {
    fake "Demo-App-2.4.1-x86_64.AppImage"
    cat > "$PAYLOAD/demo.desktop" <<'EOF'
[Desktop Entry]
Name=Demo App
Exec=AppRun --no-sandbox %U
TryExec=AppRun
Icon=demo
StartupWMClass=DemoApp
MimeType=x-scheme-handler/demo;
Categories=Game;
X-AppImage-Version=2.4.1
Actions=new;

[Desktop Action new]
Name=New Window
Exec=AppRun --new-window
EOF
    printf '\x89PNG fake' > "$PAYLOAD/demo.png"
}

test_install_moves_and_makes_runnable() {
    setup; electron_fake
    local out; out="$(tool install "$FAKE" 2>&1)"; assert_status $? 0 "$out"
    local app="$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage"
    assert_no_file "$FAKE"; assert_file "$app"
    [ -x "$app" ] || _fail "not runnable: $app"
}

test_entry_keeps_the_apps_own_fields() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    local e="$APPS/demo-app.desktop"; assert_file "$e"
    local body; body="$(cat "$e")"
    assert_contains "$body" "Exec=\"$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage\" --no-sandbox %U"
    assert_contains "$body" "Exec=\"$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage\" --new-window"
    assert_contains "$body" "StartupWMClass=DemoApp"
    assert_contains "$body" "MimeType=x-scheme-handler/demo;"
    assert_contains "$body" "Categories=Game;"
    assert_contains "$body" "Name=New Window"
    assert_not_contains "$body" "TryExec"; assert_not_contains "$body" "X-AppImage"
    assert_not_contains "$body" "AppRun"
}

test_icon_is_copied_out() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    assert_file "$ICONS/demo-app.png"
    assert_eq "$(cat "$ICONS/demo-app.png")" "$(cat "$PAYLOAD/demo.png")"
    assert_contains "$(cat "$APPS/demo-app.desktop")" "Icon=$ICONS/demo-app.png"
}

test_diricon_symlinks_are_followed() {
    setup; fake "linked.AppImage"
    printf '[Desktop Entry]\nName=Linked\nExec=AppRun\nIcon=missing\n' > "$PAYLOAD/linked.desktop"
    mkdir -p "$PAYLOAD/usr/share/icons"; printf '<svg xmlns="http://www.w3.org/2000/svg"/>' > "$PAYLOAD/usr/share/icons/real.svg"
    ln -s usr/share/icons/step.svg "$PAYLOAD/.DirIcon"
    ln -s real.svg "$PAYLOAD/usr/share/icons/step.svg"
    tool install "$FAKE" >/dev/null 2>&1
    assert_file "$ICONS/linked.svg"
    assert_eq "$(cat "$ICONS/linked.svg")" "$(cat "$PAYLOAD/usr/share/icons/real.svg")"
}

test_without_an_own_entry_a_plain_one_is_written() {
    setup; fake "tool-latest-linux.AppImage"
    tool install "$FAKE" >/dev/null 2>&1
    local body; body="$(cat "$APPS/tool.desktop")"
    assert_contains "$body" "Name=tool"
    assert_contains "$body" "Exec=\"$HOME/Applications/tool-latest-linux.AppImage\" %U"
    assert_contains "$body" "Icon=application-x-executable"
}

test_name_option_wins() {
    setup; electron_fake; tool install "$FAKE" --name "My Demo" >/dev/null 2>&1
    local body; body="$(cat "$APPS/demo-app.desktop")"
    assert_contains "$body" "Name=My Demo"
    assert_contains "$body" "Name=New Window"    # the action keeps its own name
}

test_refuses_what_is_not_a_program() {
    setup; printf '<html>404</html>' > "$HOME/Downloads/broken.AppImage"
    local out; out="$(bash "$TOOL" install "$HOME/Downloads/broken.AppImage" 2>&1)"; assert_status $? 1
    assert_contains "$out" "not a Linux program"
    assert_file "$HOME/Downloads/broken.AppImage"; assert_no_file "$HOME/Applications/broken.AppImage"
}

test_refuses_to_overwrite() {
    setup; electron_fake; mkdir -p "$HOME/Applications"; echo old > "$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage"
    local out; out="$(tool install "$FAKE" 2>&1)"; assert_status $? 1
    assert_contains "$out" "already exists"
    assert_eq "$(cat "$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage")" old
    assert_file "$FAKE"
}

test_installing_in_place_works() {
    setup; electron_fake; mkdir -p "$HOME/Applications"
    mv "$FAKE" "$HOME/Applications/"; FAKE="$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage"
    local out; out="$(tool install "$FAKE" 2>&1)"; assert_status $? 0 "$out"
    assert_file "$FAKE"; assert_file "$APPS/demo-app.desktop"
}

test_slug_drops_only_whole_words() {
    local s
    s="$(bash -c 'source "$1"; slug "$2"' _ "$TOOL" "curseforge-latest-linux.AppImage")"; assert_eq "$s" curseforge
    s="$(bash -c 'source "$1"; slug "$2"' _ "$TOOL" "Go-Live-1.1.10.AppImage")"; assert_eq "$s" go-live
    s="$(bash -c 'source "$1"; slug "$2"' _ "$TOOL" "Fox64_v2.0_x86_64.appimage")"; assert_eq "$s" fox64
    s="$(bash -c 'source "$1"; slug "$2"' _ "$TOOL" "1.0.AppImage")"; assert_eq "$s" app
}

test_list_shows_entries() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    printf '#!/bin/sh\n' > "$HOME/Applications/Other.AppImage"
    local out; out="$(tool list)"
    assert_contains "$out" "demo-app.desktop"
    assert_contains "$out" "(not in the launcher)"
}

test_remove_deletes_app_entry_and_icon() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    local out; out="$(echo y | tool remove demo 2>&1)"; assert_status $? 0 "$out"
    assert_no_file "$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage"
    assert_no_file "$APPS/demo-app.desktop"; assert_no_file "$ICONS/demo-app.png"
}

test_remove_keeps_everything_without_a_yes() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    local out; out="$(tool remove demo </dev/null 2>&1)"; assert_status $? 0 "$out"
    assert_contains "$out" "Nothing deleted"
    assert_file "$HOME/Applications/Demo-App-2.4.1-x86_64.AppImage"; assert_file "$APPS/demo-app.desktop"
}

test_remove_leaves_icons_it_did_not_make() {
    setup; mkdir -p "$HOME/Applications" "$APPS" "$HOME/icons"
    printf '#!/bin/sh\n' > "$HOME/Applications/Hand.AppImage"; echo keep > "$HOME/icons/hand.png"
    printf '[Desktop Entry]\nExec=%s\nIcon=%s\n' "$HOME/Applications/Hand.AppImage" "$HOME/icons/hand.png" > "$APPS/hand.desktop"
    tool remove hand --yes >/dev/null 2>&1
    assert_no_file "$APPS/hand.desktop"; assert_file "$HOME/icons/hand.png"
}

test_remove_refuses_a_vague_name() {
    setup; mkdir -p "$HOME/Applications"
    printf '#!/bin/sh\n' > "$HOME/Applications/Alpha.AppImage"; printf '#!/bin/sh\n' > "$HOME/Applications/Alps.AppImage"
    local out; out="$(tool remove alp --yes 2>&1)"; assert_status $? 1
    assert_contains "$out" "more than one"
    assert_file "$HOME/Applications/Alpha.AppImage"; assert_file "$HOME/Applications/Alps.AppImage"
}

test_remove_does_not_match_the_folder_name() {
    setup; mkdir -p "$HOME/Applications"; printf '#!/bin/sh\n' > "$HOME/Applications/Zed.AppImage"
    local out; out="$(tool remove applic --yes 2>&1)"; assert_status $? 1
    assert_file "$HOME/Applications/Zed.AppImage"
}

# field LIST FILE KEY: from `list --json`, LIST being installed or downloads
field() { tool list --json | python3 -c 'import json,sys; print(next((a[sys.argv[3]] for a in json.load(sys.stdin)[sys.argv[1]] if a["file"] == sys.argv[2]), "none"))' "$@"; }

test_json_lists_installed_and_downloads() {
    setup; electron_fake; tool install "$FAKE" --name 'Say "hi"' >/dev/null 2>&1
    printf '12345' > "$HOME/Applications/other tool-2.0.AppImage"
    printf '123' > "$HOME/Downloads/krita-5.3.0-x86_64.AppImage"
    local app="Demo-App-2.4.1-x86_64.AppImage"
    assert_eq "$(field installed "$app" title)" 'Say "hi"'
    assert_eq "$(field installed "$app" launcher)" True
    assert_eq "$(field installed "$app" icon)" "$ICONS/demo-app.png"
    assert_eq "$(field installed "other tool-2.0.AppImage" title)" "Other Tool"
    assert_eq "$(field installed "other tool-2.0.AppImage" launcher)" False
    assert_eq "$(field installed "other tool-2.0.AppImage" size)" 5
    assert_eq "$(field downloads "krita-5.3.0-x86_64.AppImage" title)" Krita
    assert_eq "$(field downloads "$app" title)" none
}

test_json_never_runs_a_download_and_waits_for_it_to_finish() {
    setup; mkdir -p "$HOME/Applications"
    printf '#!/bin/sh\ntouch "$HOME/ran"\n' > "$HOME/Downloads/Evil.AppImage"; chmod +x "$HOME/Downloads/Evil.AppImage"
    echo x > "$HOME/Downloads/Coming.AppImage"; echo x > "$HOME/Downloads/Coming.AppImage.part"
    assert_eq "$(field downloads Evil.AppImage title)" Evil
    assert_eq "$(field downloads Coming.AppImage title)" none
    assert_no_file "$HOME/ran"
    # with the real check, what isn't a program isn't offered
    local out; out="$(bash "$TOOL" list --json)"
    assert_contains "$out" '"downloads": []'
}

test_open_starts_the_launcher_entry() {
    setup; electron_fake; tool install "$FAKE" >/dev/null 2>&1
    mkdir -p "$HOME/bin"; printf '#!/bin/sh\necho "$@" > "$HOME/gio.log"\n' > "$HOME/bin/gio"; chmod +x "$HOME/bin/gio"
    PATH="$HOME/bin:$PATH" tool open demo; assert_status $? 0
    timeout 5 sh -c 'until [ -s "$HOME/gio.log" ]; do sleep 0.05; done'
    assert_eq "$(cat "$HOME/gio.log")" "launch $APPS/demo-app.desktop"
    local out; out="$(tool open nothing 2>&1)"; assert_status $? 1
    assert_contains "$out" "no AppImage"
}

test_refuses_the_same_app_under_another_name() {
    setup; electron_fake; cp "$FAKE" "$HOME/Downloads/Demo (1).AppImage"; tool install "$FAKE" >/dev/null 2>&1
    local out; out="$(tool install "$HOME/Downloads/Demo (1).AppImage" 2>&1)"; assert_status $? 1
    assert_contains "$out" "already installed, as Demo-App-2.4.1-x86_64.AppImage"
    assert_file "$HOME/Downloads/Demo (1).AppImage"
    assert_eq "$(ls "$HOME/Applications" | wc -l)" 1
    echo "# newer" >> "$HOME/Downloads/Demo (1).AppImage"
    tool install "$HOME/Downloads/Demo (1).AppImage" >/dev/null 2>&1; assert_status $? 0 "another version is another file"
}

run_tests
