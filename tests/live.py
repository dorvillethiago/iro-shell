#!/usr/bin/env python3
"""Is the running shell really running the files on disk? Exits 1 if not.

    tests/live.py            compare the last reload with the newest file, list unwatched files
    tests/live.py --reload   make it reload first, also for files it doesn't watch

The lock screen is left out: it is a process of its own, started anew for every lock.
"""
import datetime
import pathlib
import re
import subprocess
import sys
import time

CONFIG = pathlib.Path.home() / ".config/quickshell"


def qs(*args):
    return subprocess.run(["qs", *args], capture_output=True, text=True, timeout=15).stdout


def instance():
    for block in qs("list", "--all").split("Instance ")[1:]:
        if f"Config path: {CONFIG}/shell.qml" in block:
            return re.search(r"Process ID: (\d+)", block)[1]
    sys.exit("No running shell found")


def log(pid):
    text = re.sub(r"\x1b\[[0-9;]*m", "", qs("log", "--pid", pid, "--log-times"))
    return re.findall(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\S* *(.*)$", text, re.M)


def loads(entries):
    return [i for i, (_, text) in enumerate(entries) if "Configuration Loaded" in text]


def force_reload(pid):
    shell = CONFIG / "shell.qml"
    before = shell.read_bytes()
    count = len(loads(log(pid)))
    # A newer date isn't enough, the contents have to differ. Put back at once, which reloads again.
    try:
        shell.write_bytes(before + b"\n")
        time.sleep(4)
    finally:
        shell.write_bytes(before)
    time.sleep(4)
    if len(loads(log(pid))) < count + 2:
        print("FAIL the shell didn't reload; see `qs log`")


def main():
    pid = instance()
    if "--reload" in sys.argv[1:]:
        force_reload(pid)
    entries = log(pid)
    done = loads(entries)
    if not done:
        sys.exit("FAIL no 'Configuration Loaded' in the log")
    loaded = datetime.datetime.strptime(entries[done[-1]][0], "%Y-%m-%d %H:%M:%S")
    files = [f for f in CONFIG.resolve().rglob("*") if f.name == "qmldir" or f.suffix == ".qml"]
    files = [f for f in files if f.name != "lock.qml" and f.parent.name != "lock"]
    newer = [f for f in files if int(f.stat().st_mtime) > loaded.timestamp()]
    errors = [text for _, text in entries[done[-1]:] if text.startswith("ERROR")]
    watched = set()
    for info in pathlib.Path(f"/proc/{pid}/fdinfo").iterdir():
        try:
            watched.update(int(i, 16) for i in re.findall(r"ino:([0-9a-f]+)", info.read_text()))
        except OSError:
            continue
    unwatched = sorted(str(f.relative_to(CONFIG.resolve())) for f in files if f.suffix == ".qml" and f.stat().st_ino not in watched)
    print(f"last reload  {loaded}")
    print("unwatched    " + (", ".join(unwatched) or "none"))
    for f in newer:
        print(f"FAIL newer than the reload: {f.name}")
    for e in errors:
        print(f"FAIL {e}")
    if newer or errors:
        sys.exit(1)
    print("ok   the running shell has the files on disk")


if __name__ == "__main__":
    main()
