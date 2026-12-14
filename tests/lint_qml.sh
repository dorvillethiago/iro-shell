#!/usr/bin/env bash
# Lints the shell's QML and fails on any warning. Needs qmllint
# (qt6-qtdeclarative-devel) and quickshell, which provides the type information.
set -euo pipefail
cd "$(dirname "$0")/../quickshell/.config/quickshell"

qmllint="$(command -v qmllint-qt6 || command -v qmllint || true)"
[ -n "$qmllint" ] || { echo "qmllint not found (sudo dnf install qt6-qtdeclarative-devel)" >&2; exit 1; }

# Turned off:
#   unqualified                  components read `root.themeData` from shell.qml by design
#   uncreatable-type, missing-type, unresolved-type, signal-handler-parameters
#                                quickshell's type information is incomplete
#   unused-imports, redundant-optional-chaining
#                                harmless
off=(unqualified uncreatable-type missing-type unresolved-type signal-handler-parameters
     unused-imports redundant-optional-chaining)
args=(--ignore-settings -I /usr/lib64/qt6/qml --max-warnings 0)
for category in "${off[@]}"; do args+=("--$category" disable); done

# qmllint 6.12 reads only the qmldir in the folder it runs in; the others are named, or
# every singleton they declare looks undeclared.
while IFS= read -r qmldir; do args+=(-i "$qmldir"); done < <(find . -name qmldir | sort)

mapfile -t files < <(find . -name '*.qml' | sort)
"$qmllint" "${args[@]}" "${files[@]}"
echo "qmllint: ${#files[@]} files, no warnings"
