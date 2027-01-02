#!/usr/bin/env python3
"""
Keeps the wallpapers and their collections the same on several computers, through a folder that
something else carries between them (OneDrive, Dropbox, Syncthing, a USB drive).

  shared.py use FOLDER    make the Iro folder in FOLDER, and print FOLDER as Settings keeps it
  shared.py sync          copy what is new, both ways (the folder is Settings' wallpaper_folder)

The desktop never reads from that folder: it may be slow, or not there. Pictures are copied
between ~/Wallpapers and FOLDER/Iro/Wallpapers, and the collections are merged. No picture is ever
deleted or replaced: one put in the trash here stays away here and is kept elsewhere.

Only `use` makes the Iro folder. Where a drive isn't mounted there is often an empty folder, and
writing into that would keep the drive from being mounted: without the Iro folder, sync does nothing.
"""

import contextlib
import errno
import fcntl
import json
import os
import shutil
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text  # noqa: E402

HOME = os.path.expanduser("~")
WALLPAPER_DIR = os.path.join(HOME, "Wallpapers")
CONFIG_DIR = os.path.join(HOME, ".config/dotfiles")
SETTINGS = os.path.join(CONFIG_DIR, "settings.json")
COLLECTIONS = os.path.join(CONFIG_DIR, "wallpaper-collections.json")
FAVORITES = os.path.join(CONFIG_DIR, "wallpaper-favorites.json")     # the collections of before: WallpaperCollections.qml
LAST = os.path.join(CONFIG_DIR, "wallpaper-folder.json")             # how both sides were after the last sync
STATUS = os.path.join(HOME, ".cache/theme/wallpaper-folder.json")    # for Settings
SHIPPED = os.path.join(os.path.dirname(os.path.realpath(__file__)), "wallpapers")
NAME = "Iro"
EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".mp4", ".webm", ".mkv", ".mov"}     # wallpaper.py's
SETTLE = 2.0    # a file changed this lately may still be being written


class Problem(Exception):
    """Something to tell the user."""


def read_json(path):
    """The object in it, or None without the file. ValueError when it makes no sense."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return None
    if not isinstance(data, dict):
        raise ValueError(path)
    return data


def write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    atomic_write_text(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def short(path):
    return "~" + path[len(HOME):] if path == HOME or path.startswith(HOME + "/") else path


# ---- Pictures

def pictures(folder):
    """{name without case: name}. OneDrive and USB drives don't tell a.jpg from A.jpg."""
    found = {}
    for name in sorted(os.listdir(folder)):
        if not name.startswith(".") and os.path.splitext(name)[1].lower() in EXTS and os.path.isfile(os.path.join(folder, name)):
            found.setdefault(name.casefold(), name)
    return found


def settled(path):
    """Its size, or None while it is empty or still being written."""
    before = os.stat(path)
    if abs(time.time() - before.st_mtime) < SETTLE:
        time.sleep(SETTLE)
    after = os.stat(path)
    return after.st_size if after.st_size and (after.st_size, after.st_mtime_ns) == (before.st_size, before.st_mtime_ns) else None


def copy(source, dest):
    """Copies it whole or not at all, and never over another one."""
    size = settled(source)
    if size is None:
        return False
    folder, name = os.path.split(dest)
    part = os.path.join(folder, f".{name}.iro-part")    # the same each time: one left by a crash is written over
    try:
        shutil.copyfile(source, part)
        if os.path.getsize(part) != size or os.path.getsize(source) != size or os.path.lexists(dest):
            return False
        os.replace(part, dest)
        return True
    finally:
        with contextlib.suppress(OSError):
            os.remove(part)


def copy_pictures(there, known):
    """Copies what one side has and the other never had. Returns (known, got, gave, failed)."""
    here_names, there_names = pictures(WALLPAPER_DIR), pictures(there)
    shipped = {n.casefold() for n in os.listdir(SHIPPED)}    # every Iro has these already
    counts = [0, 0]
    said = False
    failed = 0
    full = set()
    for side, (names, others, source, dest) in enumerate((
            (there_names, here_names, there, WALLPAPER_DIR), (here_names, there_names, WALLPAPER_DIR, there))):
        for key, name in names.items():
            if key in others or key in known or key in shipped or dest in full:
                continue
            if not said:
                write_json(STATUS, {"state": "working"})
                said = True
            try:
                done = copy(os.path.join(source, name), os.path.join(dest, name))
            except OSError as e:
                if e.errno in (errno.ENOSPC, errno.EDQUOT):
                    full.add(dest)
                done = False
            if done:
                counts[side] += 1
            else:
                failed += 1
    here_names, there_names = pictures(WALLPAPER_DIR), pictures(there)
    both, either = here_names.keys() & there_names.keys(), here_names.keys() | there_names.keys()
    # One that went from one side stays known, so it isn't copied back; gone from both, it is forgotten
    return sorted(both | (set(known) & either)), counts[0], counts[1], failed


# ---- Collections

def collections_in(data):
    """As WallpaperCollections.qml reads them."""
    if not isinstance(data.get("collections"), list):
        raise ValueError("no collections")
    return [{"name": c["name"], "pictures": [p for p in c["pictures"] if isinstance(p, str)]} for c in data["collections"]
            if isinstance(c, dict) and isinstance(c.get("name"), str) and c["name"].strip() and isinstance(c.get("pictures"), list)]


def merge(last, mine, theirs, is_here):
    """Both lists in one. `last` tells what was added on one side from what was removed on the other."""
    def by_name(collections):
        return {c["name"].casefold(): c for c in collections}
    last, ours, others = by_name(last), by_name(mine), by_name(theirs)
    merged = []
    for key in [*ours, *(k for k in others if k not in ours)]:
        before = set(last[key]["pictures"]) if key in last else set()
        if key in ours and key in others:
            a, b = ours[key]["pictures"], others[key]["pictures"]
            # Taken out here: out everywhere, unless it is only missing because its file is (the trash)
            new = [p for p in b if p not in a and (p not in before or not is_here(p))]
            merged.append({"name": ours[key]["name"], "pictures": new + [p for p in a if p in b or p not in before]})
            continue
        one = ours.get(key) or others[key]
        # Deleted on the other side, unless pictures were added to it since
        if key not in last or set(one["pictures"]) - before:
            merged.append(one)
    return merged


def rotating(name, before, after):
    """The collection that rotates here, also after another computer renamed it."""
    if not name or any(c["name"] == name for c in after):
        return name
    old = next((c for c in before if c["name"] == name), None)
    names = {c["name"] for c in before}
    return next((c["name"] for c in after if old and c["name"] not in names
                 and (c["pictures"] == old["pictures"] or c["name"].casefold() == name.casefold())), None)


def my_collections():
    """(what the file holds, its collections); the stars of before count while there is no file."""
    data = read_json(COLLECTIONS)
    if data is not None:
        return data, collections_in(data)
    stars = (read_json(FAVORITES) or {}).get("favorites")
    names = [n for n in stars if isinstance(n, str)] if isinstance(stars, list) else []
    return None, [{"name": "Favorites", "pictures": names}] if names else []


def merge_collections(path, last):
    """Merges the two files. Returns what both hold now; ValueError when one makes no sense."""
    shared = read_json(path)
    theirs = collections_in(shared) if shared is not None else []
    for _ in range(5):
        data, mine = my_collections()
        # A file that is gone isn't a file with everything taken out
        base = last if data is not None and shared is not None else []
        merged = merge(base, mine, theirs, lambda name: os.path.isfile(os.path.join(WALLPAPER_DIR, name)))
        if my_collections() != (data, mine):
            continue    # changed in Settings or the island just now
        if merged != mine or (data is None and merged):
            turns = (data or {}).get("rotates")
            write_json(COLLECTIONS, {**(data or {}), "collections": merged,
                                     "rotates": rotating(turns, mine, merged) if isinstance(turns, str) else None})
        break
    else:
        raise ValueError("the collections keep changing")
    if merged != theirs or (shared is None and merged):
        write_json(path, {"collections": merged})    # which one rotates is each computer's own
    return merged


# ---- Commands

def use(folder):
    full = os.path.realpath(os.path.expanduser(folder))
    if os.path.basename(full).casefold() == NAME.casefold() and os.path.isdir(os.path.join(full, "Wallpapers")):
        full = os.path.dirname(full)    # the Iro folder itself was picked
    if not os.path.isdir(full):
        raise Problem("that folder isn't there")
    for own in (WALLPAPER_DIR, CONFIG_DIR, os.path.dirname(STATUS)):
        own = os.path.realpath(own)
        if full == own or full.startswith(own + "/"):
            raise Problem("choose a folder outside Iro's own")
    try:
        os.makedirs(os.path.join(full, NAME, "Wallpapers"), exist_ok=True)
    except OSError as e:
        raise Problem(f"couldn't make a folder there: {e.strerror}") from None
    write_json(STATUS, {"state": "new"})    # there from now on, so Settings can watch it
    return short(full)


def sync():
    """What Settings shows: {state: off, missing, ok or partial (new and working before), got, gave, failed}."""
    try:
        place = (read_json(SETTINGS) or {}).get("wallpaper_folder")
    except ValueError:
        place = None
    if not isinstance(place, str) or not place:
        return {"state": "off"}
    folder = os.path.join(os.path.expanduser(place), NAME)
    there = os.path.join(folder, "Wallpapers")
    if not os.path.isdir(folder):
        return {"state": "missing"}
    os.makedirs(WALLPAPER_DIR, exist_ok=True)
    try:
        last = read_json(LAST) or {}
    except ValueError:
        last = {}
    if last.get("folder") != place:
        last = {}
    known = [k for k in last.get("pictures", []) if isinstance(k, str)]
    if not os.path.isdir(there):
        os.mkdir(there)    # not makedirs: the drive may have gone just now
        known = []
    known, got, gave, failed = copy_pictures(there, known)
    collections = last.get("collections", [])
    try:
        collections = merge_collections(os.path.join(folder, "wallpaper-collections.json"), collections)
    except ValueError:
        failed += 1     # left as they are, both
    write_json(LAST, {"folder": place, "pictures": known, "collections": collections})
    return {"state": "partial" if failed else "ok", "got": got, "gave": gave, "failed": failed}


def main(args):
    if len(args) == 2 and args[0] == "use":
        try:
            print(use(args[1]))
        except Problem as e:
            print(f"Error: {e}", file=sys.stderr)
            return 1
        return 0
    if args != ["sync"]:
        print(__doc__, file=sys.stderr)
        return 2
    os.makedirs(CONFIG_DIR, exist_ok=True)
    with open(LAST + ".lock", "a", encoding="utf-8") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return 0    # one is running; never wait for it, a drive can hang
        try:
            result = sync()
        except OSError as e:    # the drive went away in the middle, say
            result = {"state": "missing", "why": e.strerror or str(e)}
        write_json(STATUS, {**result, "at": int(time.time() * 1000)})
        print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
