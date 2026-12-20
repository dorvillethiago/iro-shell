#!/usr/bin/env bash
# Everything CI checks, except the container install, all at the same time. Lint runs in
# containers (docker). The QML lint image is built first, alone: building it beside the
# QML tests made them time out. It is rebuilt each week or when Fedora's image changes.
#   tests/check.sh [DIR]     DIR: a copy of the repo to check instead of this one
set -u
repo="$(cd "${1:-$(dirname "$0")/..}" && pwd)" || exit 1
work="$(mktemp -d)" || exit 1
trap 'rm -rf -- "${work:?}"' EXIT
names=()
step() {    # step NAME COMMAND...: runs in the background; results are printed in order below
    local n="${#names[@]}"; names+=("$1"); shift
    ( "$@" >"$work/$n.log" 2>&1 </dev/null; echo $? >"$work/$n.rc" ) &
}
# Containers get a copy: a :z mount would relabel the live files.
mkdir "$work/src" && cp -R "$repo/." "$work/src/" || exit 1
printf '%s\n' "FROM registry.fedoraproject.org/fedora:latest" "ARG WEEK" \
    'RUN echo $WEEK && dnf install -y -q dnf5-plugins findutils qt6-qtdeclarative-devel && dnf copr enable -y lionheartp/Hyprland && dnf install -y -q quickshell && dnf clean all' |
    timeout 600 docker build -q --pull --build-arg "WEEK=$(date +%G-%V)" -t iro-qmllint - >"$work/image.log" 2>&1
image=$?

# The hygiene tests ask git what is tracked and ignored; a copy made by `git archive` has no git.
[ -e "$repo/.git" ] || { repo="$work/src"; git -C "$repo" init -q && git -C "$repo" add -A || exit 1; }

cd "$repo" || exit 1
step "shell and Python tests" timeout 400 bash tests/run.sh
step "QML tests" timeout 500 python3 -B tests/qml/run.py
step "fonts" python3 -B tests/qml_fonts.py quickshell/.config/quickshell
if [ "$image" = 0 ]; then step "qmllint" timeout 120 docker run --rm -v "$work/src:/src:ro,z" iro-qmllint bash /src/tests/lint_qml.sh
else step "qmllint" sh -c 'cat "$1"; echo "the lint image did not build"; exit 1' _ "$work/image.log"; fi
step "shellcheck" timeout 120 docker run --rm -v "$work/src:/src:ro,z" -w /src --entrypoint sh koalaman/shellcheck-alpine:stable -c \
    'shellcheck -x -S warning bootstrap.sh install.sh lib/*.sh lib/steps/*.sh iros/.local/bin/iros iros/.local/bin/appimage tests/*.sh && echo clean'
step "ruff" timeout 120 docker run --rm -v "$work/src:/src:ro,z" -w /src ghcr.io/astral-sh/ruff:0.17.4 check --no-cache
wait
failed=()
for n in "${!names[@]}"; do
    name="${names[$n]}"; log="$work/$n.log"
    if [ "$(cat "$work/$n.rc" 2>/dev/null)" = 0 ]; then echo "ok   $name: $(tail -n 1 "$log")"
    else failed+=("$name"); echo "FAIL $name"; grep -E '^(FAIL|!!|ERROR)' "$log" | head -n 20; tail -n 5 "$log"; fi
done
echo "== failed: ${#failed[@]} ${failed[*]:-}"
[ "${#failed[@]}" = 0 ]
