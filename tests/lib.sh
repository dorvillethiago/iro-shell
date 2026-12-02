#!/usr/bin/env bash
# Tiny test harness. A test file sources this, defines test_* functions, and
# ends with `run_tests`. Each test runs in its own subshell; a failed assertion
# fails that test only.
set -u
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export REPO_DIR; REPO_DIR="$(dirname "$TESTS_DIR")"
# shellcheck source=isolate.sh
source "$TESTS_DIR/isolate.sh"

_fail() { printf '    assertion failed: %s\n' "$*" >&2; exit 1; }
assert_eq()       { [ "$1" = "$2" ] || _fail "${3:-expected [$2], got [$1]}"; }
assert_ne()       { [ "$1" != "$2" ] || _fail "${3:-did not expect [$2]}"; }
assert_contains() { case "$1" in *"$2"*) ;; *) _fail "${3:-[$2] not found in output: $1}";; esac; }
assert_not_contains() { case "$1" in *"$2"*) _fail "${3:-[$2] unexpectedly found}";; esac; }
assert_file()     { [ -f "$1" ] || _fail "missing file: $1"; }
assert_no_file()  { [ ! -e "$1" ] && [ ! -L "$1" ] || _fail "unexpected path: $1"; }
assert_link()     { [ -L "$1" ] || _fail "not a symlink: $1"; case "$(readlink -f "$1")" in *"$2"*) ;; *) _fail "$1 -> $(readlink -f "$1") (wanted *$2*)";; esac; }
assert_status()   { [ "$1" = "$2" ] || _fail "${3:-expected exit $2, got $1}"; }

# mk_home: fresh temp HOME whose path contains a space.
mk_home() { local d; d="$(mktemp -d)/user name"; mkdir -p "$d"; printf '%s' "$d"; }

# with_stubs: put fake sudo/dnf/rpm/... first on PATH, logging calls to $STUB_LOG.
with_stubs() {
    export PATH="$TESTS_DIR/stubs:$PATH"
    export STUB_LOG; STUB_LOG="$(mktemp)"
    export STUB_RPM_INSTALLED; STUB_RPM_INSTALLED="$(mktemp)"
    export STUB_GSETTINGS; STUB_GSETTINGS="$(mktemp)"
}

run_tests() {
    local t failed=0 total=0
    for t in $(declare -F | awk '{print $3}' | grep '^test_'); do
        total=$((total + 1))
        if ( "$t" ) >"$DOTS_TEST_TMP/out" 2>&1; then
            echo "ok   $t"
        else
            echo "FAIL $t"; sed 's/^/    /' "$DOTS_TEST_TMP/out"; failed=$((failed + 1))
        fi
    done
    rm -f "$DOTS_TEST_TMP/out"
    echo "# $(basename "$0"): $((total - failed))/$total passed"
    [ "$failed" = 0 ]
}
