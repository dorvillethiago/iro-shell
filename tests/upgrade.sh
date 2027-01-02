#!/usr/bin/env bash
# An existing install becomes this one: in a clean Fedora container, the version at a git ref is
# installed in the folder it used, then `iros update` brings in this tree (uncommitted files too).
#   tests/upgrade.sh [REF]     default: origin/main
set -euo pipefail
cd "$(dirname "$0")/.."
ref="${1:-origin/main}"; git_dir="${GIT_FROM:-.}"
engine="$(command -v podman || command -v docker)" || { echo "need podman or docker" >&2; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf -- "${work:?}"' EXIT
mkdir "$work/new" "$work/w"
tar --exclude-vcs-ignores --exclude=.git -cf - . | tar -C "$work/new" -xf -
git -C "$git_dir" archive "$ref" | tar -C "$work/w" -xf -
g() { git -C "$work/w" -c user.name=t -c user.email=t@t "$@"; }
g init -q -b main && g add -A && g commit -q -m old && git clone -q --bare "$work/w" "$work/remote.git"
git -C "$work/w" remote add origin "$work/remote.git"
find "$work/w" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf -- {} + && cp -R "$work/new/." "$work/w/"
g add -A && g commit -q -m new && g push -q origin HEAD:next
chmod -R a+rX "$work"

"$engine" run --rm -i --security-opt label=disable -v "$work:/in:ro" "${IMAGE:-registry.fedoraproject.org/fedora:latest}" bash -euo pipefail <<'INNER'
printf 'minrate=500k\ntimeout=15\n' >> /etc/dnf/dnf.conf
dnf install -y -q sudo git util-linux-user >/dev/null
id tester >/dev/null 2>&1 || useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/tester
git config --system --add safe.directory '*'
cp -R /in/remote.git /home/tester/remote.git; chown -R tester: /home/tester/remote.git
run() { su - tester -c "$1"; }
say() { echo "== $*"; }
bad() { echo "FAIL $*"; failed=1; }
failed=0
folder=.iro; git --git-dir=/home/tester/remote.git grep -q 'TARGET="$HOME/dotfiles"' main -- bootstrap.sh && folder=dotfiles
say "the old version, in ~/$folder"
run "git clone -q --branch main ~/remote.git ~/$folder && cd ~/$folder && ./install.sh --yes --accept-system" >/tmp/old.log 2>&1 || { tail -n 30 /tmp/old.log; exit 1; }
run "python3 ~/$folder/settings/settings.py set repeat_rate=40 column_width=half >/dev/null; echo '// my monitors' >> ~/.config/niri/local.kdl"
say "the update"
run 'git --git-dir=$HOME/remote.git update-ref refs/heads/main refs/heads/next'
run '~/.local/bin/iros update' || bad "iros update"
say "after it"
run '~/.local/bin/iros doctor --no-session' || bad "doctor"
run 'grep -q "my monitors" ~/.config/niri/local.kdl' || bad "the monitor settings"
run 'grep -q "repeat-rate 40" ~/.config/iro/settings.kdl && python3 ~/.iro/settings/settings.py get | grep -q "\"column_width\": \"half\""' || bad "the choices"
run 'niri validate' || bad "niri's config"
run 'test ! -L ~/.config/niri && test ! -L ~/.config/niri/config.kdl' || bad "the niri config isn't the user's own"
left="$(run 'find ~ -path ~/.iro -prune -o -type l -lname "*dotfiles/*" -print')"; [ -z "$left" ] || bad "links to the old folder: $left"
run 'cd ~/.iro && git status --short' | head
out="$(run '~/.iro/install.sh --yes' 2>&1)" || bad "a second install"; grep -q "Nothing to do" <<<"$out" || { bad "a second install had something to do"; echo "$out" | tail -n 20; }
if [ "$folder" = dotfiles ]; then
    run 'touch -h -d "2001-01-01" ~/dotfiles ~/.config/dotfiles; ~/.iro/install.sh --yes' >/dev/null 2>&1 || bad "the install after a restart"
    run 'test ! -e ~/dotfiles && test ! -e ~/.config/dotfiles && niri validate && ~/.local/bin/iros doctor --no-session >/dev/null' || bad "without the old names"
    say "uninstall"
    run '~/.local/bin/iros uninstall --yes' | tail -n 4 || bad "uninstall"
fi
[ "$failed" = 0 ] && echo "upgrade: OK"; exit "$failed"
INNER
