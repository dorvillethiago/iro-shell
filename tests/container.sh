#!/usr/bin/env bash
# Real end-to-end install in a fresh Fedora container, as a non-root user.
# Usage: tests/container.sh [fedora image tag, default: latest]
# INSTALL_LIMIT: how long the first install may take (default 10m, inside CI's 15 minutes).
set -euo pipefail
cd "$(dirname "$0")/.."
engine="$(command -v podman || command -v docker)" || { echo "need podman or docker" >&2; exit 1; }
image="registry.fedoraproject.org/fedora:${1:-latest}"

"$engine" run --rm -i -e INSTALL_LIMIT="${INSTALL_LIMIT:-10m}" -v "$PWD:/src:ro" "$image" bash -euo pipefail <<'INNER'
# A mirror slower than this for 15 seconds is left for another: one slow file once held the install past CI's limit.
printf 'minrate=500k\ntimeout=15\n' >> /etc/dnf/dnf.conf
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
rc=0; timeout -k 10 "$INSTALL_LIMIT" su - tester -c 'cd ~/dotfiles && ./install.sh --yes --accept-system' || rc=$?
echo "::endgroup::"
if [ "$rc" -ne 0 ]; then
    # The installer keeps dnf's output in a log, which is gone with the container.
    for log in /home/tester/.cache/dotfiles/install.log /var/log/dnf5.log; do
        echo "== the end of $log"; tail -n 60 "$log" || true
    done
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then echo "the install took longer than $INSTALL_LIMIT" >&2
    else echo "the install failed (exit $rc)" >&2; fi
    exit 1
fi

for app in alacritty fuzzel waybar; do
    if rpm -q --whatprovides "$app" >/dev/null; then echo "$app was installed: Iro doesn't use it" >&2; exit 1; fi
done

echo "::group::doctor"
run '~/.local/bin/iros doctor --no-session'
echo "::endgroup::"

echo "::group::second install must be a no-op"
rc=0; out="$(run 'cd ~/dotfiles && ./install.sh --yes' 2>&1)" || rc=$?; echo "$out"; echo "(exit $rc)"
grep -q "Nothing to do" <<<"$out" || { echo "second run was not a no-op" >&2; exit 1; }
echo "::endgroup::"
echo "container install: OK"
INNER
