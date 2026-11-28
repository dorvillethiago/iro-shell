#!/usr/bin/env bash
# Runs every shell and Python test. Exit non-zero if any fails.
cd "$(dirname "$0")/.." || exit 1
# shellcheck source=isolate.sh
source tests/isolate.sh
pass=0; fail=0
for t in tests/test_*.sh; do
    if bash "$t"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "!! $t failed"; fi
done
if python3 -m unittest discover -s tests -p 'test_*.py' -q; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "!! python tests failed"; fi
echo "== suites passed: $pass, failed: $fail"
[ "$fail" = 0 ]
