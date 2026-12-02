#!/usr/bin/env bash
# Real end-to-end install in a fresh Fedora container, as a non-root user.
# Usage: tests/container.sh [fedora image tag, default: latest]
set -euo pipefail
cd "$(dirname "$0")/.."
engine="$(command -v podman || command -v docker)" || { echo "need podman or docker" >&2; exit 1; }
image="registry.fedoraproject.org/fedora:${1:-latest}"

"$engine" run --rm -i -v "$PWD:/src:ro" "$image" bash -euo pipefail <<'INNER'
dnf install -y -q sudo git tar util-linux-user >/dev/null
useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/tester
mkdir -p /home/tester/dotfiles
tar -C /src --exclude-vcs-ignores --exclude=.git --exclude=.superpowers -cf - . | tar -C /home/tester/dotfiles -xf -
chown -R tester: /home/tester/dotfiles
# tar was only for the copy above; a minimal Fedora install has none, so the installer must bring its own.
dnf remove -y -q tar >/dev/null
if command -v tar >/dev/null; then echo "tar is still installed" >&2; exit 1; fi
run() { su - tester -c "$1"; }

echo "::group::first install"
run 'cd ~/dotfiles && ./install.sh --yes --accept-system'
echo "::endgroup::"

echo "::group::doctor"
run '~/.local/bin/iros doctor --no-session'
echo "::endgroup::"

echo "::group::second install must be a no-op"
rc=0; out="$(run 'cd ~/dotfiles && ./install.sh --yes' 2>&1)" || rc=$?; echo "$out"; echo "(exit $rc)"
grep -q "Nothing to do" <<<"$out" || { echo "second run was not a no-op" >&2; exit 1; }
echo "::endgroup::"
echo "container install: OK"
INNER
