#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

setup() {
    export HOME; HOME="$(mk_home)"
    local src="$HOME/src"; mkdir -p "$src"
    git -C "$src" init -q -b main
    printf '#!/bin/sh\necho installer-ran\n' > "$src/install.sh"
    git -C "$src" add . && git -C "$src" -c user.name=t -c user.email=t@t commit -q -m init
    git clone -q --bare "$src" "$HOME/remote.git"
    export DOTS_REPO_URL="file://$HOME/remote.git" DOTS_BOOTSTRAP_DRY=1
}
run_bootstrap() { bash "$REPO_DIR/bootstrap.sh" </dev/null 2>&1; }

test_fresh_home_clones_main() {
    setup; local out; out="$(run_bootstrap)"; assert_status $? 0 "$out"
    assert_file "$HOME/.iro/install.sh"
    assert_eq "$(git -C "$HOME/.iro" branch --show-current)" "main"
    assert_contains "$out" "install.sh"
}
test_existing_clone_pulls() {
    setup; run_bootstrap >/dev/null
    git clone -q "$HOME/remote.git" "$HOME/w"; echo new > "$HOME/w/NEW"
    git -C "$HOME/w" add NEW && git -C "$HOME/w" -c user.name=t -c user.email=t@t commit -q -m new && git -C "$HOME/w" push -q origin main
    local out; out="$(run_bootstrap)"; assert_status $? 0 "$out"
    assert_file "$HOME/.iro/NEW"
}
test_an_install_in_the_old_folder_is_updated_there() {
    setup; git clone -q "$HOME/remote.git" "$HOME/dotfiles"; git -C "$HOME/dotfiles" remote set-url origin "$DOTS_REPO_URL"
    local out; out="$(run_bootstrap)"; assert_status $? 0 "$out"
    assert_contains "$out" "$HOME/dotfiles/install.sh"; assert_no_file "$HOME/.iro"    # which then moves it
}
test_someone_elses_dotfiles_dont_matter() {
    setup; mkdir "$HOME/dotfiles"; echo mine > "$HOME/dotfiles/x"
    local out; out="$(run_bootstrap)"; assert_status $? 0 "$out"; assert_file "$HOME/.iro/install.sh"; assert_eq "$(ls -A "$HOME/dotfiles")" x
}
test_foreign_iro_folder_untouched() {
    setup; mkdir -p "$HOME/.iro"; echo mine > "$HOME/.iro/x"
    local out; out="$(run_bootstrap)"; assert_status $? 1
    assert_contains "$out" "already exists"; assert_eq "$(cat "$HOME/.iro/x")" "mine"
    assert_eq "$(ls -A "$HOME/.iro")" "x"
}
test_same_repo_different_url_form_is_recognised() {
    setup; run_bootstrap >/dev/null
    export DOTS_REPO_URL="file://$HOME/remote.git/"
    local out; out="$(run_bootstrap)"; assert_status $? 0 "$out"
}
test_url_normalisation() {
    source "$REPO_DIR/bootstrap.sh" --source-only
    assert_eq "$(normalize_url git@github.com:me/dotfiles.git)" "github.com/me/dotfiles"
    assert_eq "$(normalize_url https://github.com/me/dotfiles)" "github.com/me/dotfiles"
    assert_eq "$(normalize_url https://github.com/me/dotfiles.git/)" "github.com/me/dotfiles"
}
test_enter_agrees_to_install_git() {
    setup; mkdir "$HOME/bin"; ln -s "$(command -v bash)" "$HOME/bin/bash"
    printf '#!/bin/bash\necho "$*" > "$HOME/sudo.log"\nexit 1\n' > "$HOME/bin/sudo"; chmod +x "$HOME/bin/sudo"
    # The question is read from the terminal itself, so it needs a real one.
    python3 - "$HOME/bin" "$REPO_DIR/bootstrap.sh" >/dev/null <<'PY'
import os, pty, sys
pid, terminal = pty.fork()
if pid == 0:
    os.environ["PATH"] = sys.argv[1]
    os.execv(sys.argv[1] + "/bash", ["bash", sys.argv[2]])
os.write(terminal, b"\n")
try:
    while os.read(terminal, 1024): pass
except OSError: pass
os.waitpid(pid, 0)
PY
    assert_eq "$(cat "$HOME/sudo.log")" "dnf install -y git"
}
run_tests
