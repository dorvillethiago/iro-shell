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
    export STUB_FLATPAK_INSTALLED; STUB_FLATPAK_INSTALLED="$(mktemp)"
    # The theme engine looks for a system-wide Vesktop here, not on this machine
    export IRO_FLATPAK_SYSTEM; IRO_FLATPAK_SYSTEM="$(mktemp -d)"
    # Firefox's folder, for the web apps' live theme: a fake, never this machine's
    export DOTS_FIREFOX_LIB WEBAPP_FIREFOX_LIBS; DOTS_FIREFOX_LIB="$(mktemp -d)"; WEBAPP_FIREFOX_LIBS="$DOTS_FIREFOX_LIB"
    touch "$DOTS_FIREFOX_LIB/application.ini"
    # Zen's folder: a fake, and no Zen in it until a test installs one
    export DOTS_ZEN_LIB IRO_ZEN_LIBS; DOTS_ZEN_LIB="$(mktemp -d)"; IRO_ZEN_LIBS="$DOTS_ZEN_LIB"
}

# fake_release: the pinned downloads (starship, yazi) as small fakes shaped like the
# real ones, served by the curl stub under their real names, with the checksums
# pointed at them. Yazi's programs sit in a folder named after the build, with
# their exec bits, beside a README.
fake_release() {
    local d s; d="$(mktemp -d)"; s="$(mktemp -d)"
    printf '#!/bin/sh\n' > "$s/starship"; chmod +x "$s/starship"
    tar -czf "$d/starship-x86_64-unknown-linux-musl.tar.gz" -C "$s" starship
    python3 - "$d/yazi-x86_64-unknown-linux-musl.zip" <<'EOF'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    for name, mode in (("yazi", 0o755), ("ya", 0o755), ("README.md", 0o644)):
        info = zipfile.ZipInfo("yazi-x86_64-unknown-linux-musl/" + name)
        info.create_system, info.external_attr = 3, (0o100000 | mode) << 16
        z.writestr(info, "#!/bin/sh\n")
EOF
    export STUB_CURL_DIR="$d" DOTS_ARCH=x86_64
    STARSHIP_SHA256_x86_64="$(sha256sum "$d/starship-x86_64-unknown-linux-musl.tar.gz" | cut -d' ' -f1)"
    YAZI_SHA256_x86_64="$(sha256sum "$d/yazi-x86_64-unknown-linux-musl.zip" | cut -d' ' -f1)"
    export STARSHIP_SHA256_x86_64 YAZI_SHA256_x86_64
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
