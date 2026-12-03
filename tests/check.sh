#!/usr/bin/env bash
# Everything CI checks, except the container install. Lint runs in containers (docker).
#   tests/check.sh [DIR]     DIR: a copy of the repo to check instead of this one
set -u
repo="$(cd "${1:-$(dirname "$0")/..}" && pwd)" || exit 1
work="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${work:?}"' EXIT
failed=()
step() {    # step NAME COMMAND...
    local name="$1"; shift
    if "$@" >"$work/log" 2>&1 </dev/null; then echo "ok   $name: $(tail -n 1 "$work/log")"
    else failed+=("$name"); echo "FAIL $name"; grep -E '^(FAIL|!!|ERROR)' "$work/log" | head -n 20; tail -n 5 "$work/log"; fi
}
# Containers get a copy: a :z mount would relabel the live files.
mkdir "$work/src" && cp -R "$repo/." "$work/src/" || exit 1
fedora='set -e; dnf install -y -q dnf5-plugins findutils qt6-qtdeclarative-devel; dnf copr enable -y lionheartp/Hyprland; dnf install -y -q quickshell; bash /src/tests/lint_qml.sh'

# The hygiene tests ask git what is tracked and ignored; a copy made by `git archive` has no git.
[ -e "$repo/.git" ] || { repo="$work/src"; git -C "$repo" init -q && git -C "$repo" add -A || exit 1; }

cd "$repo" || exit 1
step "shell and Python tests" timeout 400 bash tests/run.sh
step "QML tests" timeout 500 python3 -B tests/qml/run.py
step "fonts" python3 -B tests/qml_fonts.py quickshell/.config/quickshell
step "qmllint" timeout 300 docker run --rm -v "$work/src:/src:ro,z" registry.fedoraproject.org/fedora:latest sh -c "$fedora"
step "shellcheck" timeout 120 docker run --rm -v "$work/src:/src:ro,z" -w /src --entrypoint sh koalaman/shellcheck-alpine:stable -c \
    'shellcheck -x -S warning bootstrap.sh install.sh lib/*.sh lib/steps/*.sh iros/.local/bin/iros tests/*.sh && echo clean'
step "ruff" timeout 120 docker run --rm -v "$work/src:/src:ro,z" -w /src ghcr.io/astral-sh/ruff:0.17.4 check --no-cache
echo "== failed: ${#failed[@]} ${failed[*]:-}"
[ "${#failed[@]}" = 0 ]
