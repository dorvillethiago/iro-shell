"""Safe file I/O shared by the Python scripts in this repo."""

import json
import os
import sys
import tempfile
import time


def atomic_write_bytes(path, data: bytes) -> None:
    """Replaces `path` in one step, so readers never see a half-written file.

    Writes through symlinks and keeps the permissions of an existing file.
    """
    path = os.path.realpath(path)
    try:
        mode = os.stat(path).st_mode & 0o7777
    except FileNotFoundError:
        umask = os.umask(0)
        os.umask(umask)
        mode = 0o666 & ~umask
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=f".{os.path.basename(path)}.", suffix=".tmp")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def atomic_write_text(path, text: str) -> None:
    atomic_write_bytes(path, text.encode("utf-8"))


def load_json_object(path) -> dict:
    """Reads a JSON object; a missing file is {}.

    A damaged file is renamed to `<path>.damaged-<timestamp>` before returning {},
    so the next write can't destroy what was in it. Other read errors are raised.
    """
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return {}
    except ValueError:
        data = None
    if isinstance(data, dict):
        return data

    kept = f"{path}.damaged-{time.strftime('%Y%m%d-%H%M%S')}-{os.getpid()}"
    try:
        os.replace(path, kept)
    except FileNotFoundError:  # another process moved it first
        return {}
    print(f"Warning: {path} was damaged; kept it as {kept}", file=sys.stderr)
    return {}
