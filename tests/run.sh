#!/usr/bin/env bash
# Runs every shell and Python test, several at a time. Exit non-zero if any fails.
#   TEST_JOBS=N   how many at once (default: one per CPU; 1 runs them one after another)
cd "$(dirname "$0")/.." || exit 1
# shellcheck source=isolate.sh
source tests/isolate.sh
max="${TEST_JOBS:-$(nproc)}"
names=(); i=0
start() {    # start NAME COMMAND...: output and exit code go to files, printed in order at the end
    names+=("$1"); local n=$i; shift; i=$((i + 1))
    while [ "$(jobs -rp | wc -l)" -ge "$max" ]; do wait -n; done
    ( "$@" >"$DOTS_TEST_TMP/$n.log" 2>&1 </dev/null; echo $? >"$DOTS_TEST_TMP/$n.rc" ) &
}
for t in tests/test_*.sh; do start "$t" bash "$t"; done
for t in tests/test_*.py; do start "$t" python3 -m unittest discover -s tests -p "${t#tests/}" -q; done
wait
pass=0; fail=0
for n in "${!names[@]}"; do
    cat "$DOTS_TEST_TMP/$n.log"
    if [ "$(cat "$DOTS_TEST_TMP/$n.rc" 2>/dev/null)" = 0 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "!! ${names[$n]} failed"; fi
done
echo "== suites passed: $pass, failed: $fail"
[ "$fail" = 0 ]
