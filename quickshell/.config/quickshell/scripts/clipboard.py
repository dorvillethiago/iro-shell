#!/usr/bin/env python3
"""The clipboard's history, for the island (components/Clipboard.qml).

    clipboard.py store         keep what is on the clipboard now; run by `wl-paste --watch`
    clipboard.py list
    clipboard.py copy ID       put it on the clipboard again
    clipboard.py pin|unpin|delete ID
    clipboard.py clear         everything that isn't pinned

Every command prints the whole history afterwards: one line of JSON, pinned first, then newest first.

What was copied is private, so it stays in memory ($XDG_RUNTIME_DIR) and is gone after logging out;
only what is pinned is written to disk. What a password manager marks as secret is never kept.
Each entry is two files: ID, what was copied, and ID.json, what the island shows of it.
"""
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import unquote, urlsplit

RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "iro-clipboard"
PINS = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "iro/clipboard"
CURRENT = RUNTIME / "current"           # the entry that is on the clipboard now

KEEP = 50                               # entries, besides the pinned
KEEP_BYTES = 64 * 1024 * 1024           # all of them together: they are in memory
MOST_TEXT = 1024 * 1024
MOST_IMAGE = 32 * 1024 * 1024
SHOWN = 5000                            # characters of a text the island gets, to show and to search

SECRET = "x-kde-passwordManagerHint"
TEXTS = ("text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "STRING")

# Commands known by their name; any other program has to look like a command too
TOOLS = {"cargo", "cd", "chmod", "curl", "dnf", "docker", "flatpak", "git", "go", "journalctl", "mkdir", "niri", "npm",
         "npx", "pip", "pnpm", "podman", "python3", "qs", "rpm", "ssh", "stow", "systemctl", "uv", "yarn"}
# A line of code. Words such as let, class and import start ordinary sentences too, so what follows counts
CODE = re.compile(r"""
      ^\s*(?:(?:async|export|default|public|private|static|pub)\s+)*(?:
          (?:def|func|function|fn)\s*(?:\([^)]*\)\s*)?\w*\s*[(<]
        | (?:const|let|var)\s+(?:\w+|[\[{].*[\]}])\s*[:=]
        | (?:class|struct|enum|interface|impl|trait)\s+\w.*[:{]\s*$
        | import\s+(?:[^"']*\s+from\s+)?["']  | import\s+[\w.]+(?:\s+as\s+\w+)?;?\s*$
      )
    | ^\s*(?:if|for|while|switch|catch)\s*\(.*\)
    | ^\s*(?:from\s+\S+\s+import\s|\#include\s*[<"]|\#!/|@\w+\()
    | [{};]\s*$ | =>\s | ^\s*</?\w+[^<]*>\s*$ | </\w+>\s*$
""", re.X)


def paste(*args):
    return subprocess.run(["wl-paste", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10).stdout


# --- What was copied -------------------------------------------------------------------------

def files_in(uris):
    """The files a file manager copied; none if any line is something else, such as a web address."""
    lines = [line for line in uris.splitlines() if line and not line.startswith("#")]
    if not lines or not all(line.startswith("file://") for line in lines):
        return []
    return [unquote(urlsplit(line).path) for line in lines]


def is_command(text):
    if "\n" in text:
        return False
    words = text.removeprefix("$ ").split()
    if words and words[0] == "sudo":
        words = words[1:]
    if len(words) < 2 or not re.fullmatch(r"[\w./~+-]+", words[0]):
        return False
    if words[0] in TOOLS:
        return True
    looks = any(re.match(r"--?\w|[~.]?/|\||&&|>", word) for word in words[1:])
    return looks and shutil.which(words[0]) is not None


def kind_of(text):
    text = text.strip()
    if re.fullmatch(r"(?:https?|ftp|file)://\S+|mailto:\S+@\S+", text):
        return "url"
    if is_command(text):
        return "command"
    lines = [line for line in text.splitlines() if line.strip()]
    hits = sum(bool(CODE.search(line)) for line in lines)
    return "code" if hits and hits >= len(lines) / 4 else "text"


def count(n, what):
    return f"{n:,} {what}{'' if n == 1 else 's'}"


def size_text(size):
    return f"{size} B" if size < 1024 else f"{size / 1024:.0f} KiB" if size < 1024 * 1024 else f"{size / 1024 / 1024:.1f} MiB"


def describe_text(text):
    kind = kind_of(text)
    name = {"url": "URL", "command": "Command", "code": "Code", "text": "Text"}[kind]
    body = text.strip("\n")
    lines = body.count("\n") + 1
    title = next(line.strip() for line in body.splitlines() if line.strip())
    return {"kind": kind, "title": title[:200], "text": body[:SHOWN] + ("…" if len(body) > SHOWN else ""),
            "about": f"{count(lines, 'line')} · {name}" if lines > 1 else f"{name} · {count(len(body), 'char')}"}


def describe_files(paths):
    names = [os.path.basename(path.rstrip("/")) or path for path in paths]
    return {"kind": "file", "title": names[0] if len(names) == 1 else f"{names[0]} and {len(names) - 1} more",
            "text": "\n".join(paths)[:SHOWN], "about": "File" if len(names) == 1 else count(len(names), "file")}


def describe_image(data, mime, only):
    width, height = struct.unpack(">II", data[16:24]) if data[:8] == b"\x89PNG\r\n\x1a\n" and len(data) >= 24 else (0, 0)
    about = [mime.split("/")[1].split("+")[0].upper(), f"{width}×{height}" if width else "", size_text(len(data))]
    # A screenshot is offered as a picture and nothing else; a browser's picture brings its page along
    return {"kind": "image", "title": "Screenshot" if only else "Image", "text": "", "width": width, "height": height,
            "about": " · ".join(part for part in about if part)}


def read_clipboard():
    """(type, data, what it is), or None for nothing worth keeping."""
    types = paste("--list-types").decode(errors="replace").split("\n")
    types = [t for t in types if t]
    if SECRET in types:
        return None
    if "text/uri-list" in types:
        data = paste("--no-newline", "--type", "text/uri-list")
        paths = files_in(data.decode(errors="replace"))
        if paths and len(data) <= MOST_TEXT:
            return "text/uri-list", data, describe_files(paths)
    mime = next((t for t in TEXTS if t in types), None)
    if mime:
        data = paste("--no-newline", "--type", mime)
        text = data.decode(errors="replace")
        if text.strip() and len(data) <= MOST_TEXT:
            return "text/plain", data, describe_text(text)
        return None
    images = [t for t in types if t.startswith("image/")]
    if images:
        mime = "image/png" if "image/png" in images else images[0]
        data = paste("--type", mime)
        if data and len(data) <= MOST_IMAGE:
            return mime, data, describe_image(data, mime, types == ["image/png"])
    return None


# --- The history -----------------------------------------------------------------------------

def write(path, data):
    """Whole or not at all: another command may be reading."""
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    part = path.with_name(f".{path.name}.{os.getpid()}")
    part.write_bytes(data)
    part.replace(path)


def save(folder, entry, data=None):
    if data is not None:
        write(folder / entry["id"], data)
    write(folder / f"{entry['id']}.json", json.dumps(entry).encode())


def forget(folder, entry_id):
    (folder / f"{entry_id}.json").unlink(missing_ok=True)
    (folder / entry_id).unlink(missing_ok=True)


def entries(folder):
    """Newest first."""
    found = []
    for path in folder.glob("[0-9a-f]*.json"):
        try:
            entry = json.loads(path.read_bytes())
            size = (folder / entry["id"]).stat().st_size
        except (OSError, ValueError, KeyError):
            continue
        found.append({**entry, "size": size, "pinned": folder == PINS, "file": str(folder / entry["id"])})
    return sorted(found, key=lambda e: e["time"], reverse=True)


def folder_of(entry_id):
    if re.fullmatch(r"[0-9a-f]{32}", entry_id):
        for folder in (PINS, RUNTIME):
            if (folder / f"{entry_id}.json").exists():
                return folder
    sys.exit("clipboard.py: that is no longer in the history")


def load(folder, entry_id):
    return json.loads((folder / f"{entry_id}.json").read_bytes())


def store():
    # wl-paste writes the clipboard to this too, in the first type it finds: read it to its end,
    # so the app that copied doesn't write into nothing
    while sys.stdin.buffer.read(1 << 16):
        pass
    state = os.environ.get("CLIPBOARD_STATE", "data")
    got = read_clipboard() if state == "data" else None
    if got is None:
        write(CURRENT, b"")
        return
    mime, data, about = got
    entry_id = hashlib.sha256(mime.encode() + b"\0" + data).hexdigest()[:32]
    write(CURRENT, entry_id.encode())
    if (PINS / f"{entry_id}.json").exists():
        return      # a pinned one keeps its place
    if (RUNTIME / f"{entry_id}.json").exists():
        about = load(RUNTIME, entry_id)     # copied again: as it was, but newest
    save(RUNTIME, {**about, "id": entry_id, "type": mime, "time": time.time()}, data)
    total = 0
    for i, entry in enumerate(entries(RUNTIME)):
        total += entry["size"]
        if i > 0 and (i >= KEEP or total > KEEP_BYTES):
            forget(RUNTIME, entry["id"])


def copy(entry_id):
    folder = folder_of(entry_id)
    with open(folder / entry_id, "rb") as data:
        # It stays behind to serve the clipboard, so it doesn't get this one's output
        subprocess.run(["wl-copy", "--type", load(folder, entry_id)["type"]], stdin=data, check=True, timeout=10,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def move(entry_id, to):
    folder = folder_of(entry_id)
    if folder != to:
        save(to, {**load(folder, entry_id), "time": time.time()}, (folder / entry_id).read_bytes())
        forget(folder, entry_id)


def delete(ids):
    """Off the clipboard too: what someone deletes shouldn't be a paste away, or come back on the next start."""
    current = CURRENT.read_text() if CURRENT.exists() else ""
    for folder, entry_id in ids:
        forget(folder, entry_id)
        if entry_id == current:
            write(CURRENT, b"")
            subprocess.run(["wl-copy", "--clear"], check=False, timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main(args):
    os.umask(0o077)
    match args:
        case ["store"]:
            store()
        case ["list"]:
            pass
        case ["copy", entry_id]:
            copy(entry_id)
        case ["pin", entry_id]:
            move(entry_id, PINS)
        case ["unpin", entry_id]:
            move(entry_id, RUNTIME)
        case ["delete", entry_id]:
            delete([(folder_of(entry_id), entry_id)])
        case ["clear"]:
            delete([(RUNTIME, entry["id"]) for entry in entries(RUNTIME)])
        case _:
            sys.exit(__doc__)
    print(json.dumps(entries(PINS) + entries(RUNTIME)), flush=True)


if __name__ == "__main__":
    main(sys.argv[1:])
