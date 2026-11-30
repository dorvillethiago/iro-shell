#!/usr/bin/env python3
"""Proves that a QML test notices a bug: breaks a copy of the shell and expects the test to fail.

    tests/break.py CASE FILE OLD NEW       e.g. case_lock components/lock/LockScreen.qml '1 : 0' '1 : 1'

FILE is relative to the config folder. OLD must occur exactly once: a break that changes
nothing proves nothing. CONFIG_DIR=... uses another config folder than this repo's.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent


def run(config, case):
    r = subprocess.run([sys.executable, "-B", HERE / "qml/run.py", config, case], stdin=subprocess.DEVNULL,
                       capture_output=True, text=True, timeout=200)
    return r.returncode, r.stdout + r.stderr


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    case, file, old, new = sys.argv[1:]
    with tempfile.TemporaryDirectory() as tmp:
        config = pathlib.Path(tmp, "c")
        shutil.copytree(os.environ.get("CONFIG_DIR", HERE.parent / "quickshell/.config/quickshell"), config)
        target = config / file
        text = target.read_text()
        if text.count(old) != 1 or old == new:
            sys.exit(f"INVALID: the text occurs {text.count(old)} times in {file}; it has to be exactly 1, and change")
        code, out = run(config, case)
        if code or "# " + case not in out:
            sys.exit(f"INVALID: {case} doesn't pass even before the break\n{out[-1500:]}")
        target.write_text(text.replace(old, new))
        code, out = run(config, case)
    failures = [line for line in out.splitlines() if line.startswith("FAIL")]
    if not code:
        sys.exit("MISSED: the tests pass with the break in place")
    if any("runtime error" in f for f in failures) or not failures:
        sys.exit("INVALID: the break doesn't run, so it isn't what the tests would meet\n" + out[-1500:])
    print("CAUGHT", *failures, sep="\n  ")


if __name__ == "__main__":
    main()
