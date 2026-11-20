#!/usr/bin/env python3
"""
Wallpaper Engine for dorville's dotfiles.
Handles live wallpaper switching (mpvpaper via UNIX IPC socket),
dynamic discovery from ~/Wallpapers, thumbnail generation, and state persistence.
Strictly respects the Zero Git Pollution rule: state lives in ~/.cache/theme/
"""

import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import time

WALLPAPER_DIR = os.path.expanduser("~/Wallpapers")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
WALLPAPER_CACHE = os.path.join(CACHE_DIR, "wallpapers")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
THEME_JSON = os.path.join(CACHE_DIR, "theme.json")
WALLPAPERS_JSON = os.path.join(CACHE_DIR, "wallpapers.json")
SYMLINK_PATH = os.path.join(CACHE_DIR, "active-wallpaper")
SOCKET_PATH = "/tmp/mpvpaper-socket"

VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov"}
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}


def ensure_dirs():
    os.makedirs(WALLPAPER_DIR, exist_ok=True)
    os.makedirs(CACHE_DIR, exist_ok=True)
    os.makedirs(WALLPAPER_CACHE, exist_ok=True)


def atomic_write_json(filepath: str, data: dict):
    """Atomically writes JSON to filepath using a temporary file in the same directory."""
    ensure_dirs()
    tmp = f"{filepath}.tmp.{os.getpid()}"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp, filepath)


def get_active_wallpaper() -> str:
    """Returns the absolute path to the active wallpaper, or a sensible default."""
    ensure_dirs()
    if os.path.exists(STATE_JSON):
        try:
            with open(STATE_JSON, "r") as f:
                state = json.load(f)
            wp = state.get("wallpaper")
            if wp and os.path.isfile(wp):
                return wp
        except Exception:
            pass

    # Check symlink
    if os.path.islink(SYMLINK_PATH):
        try:
            target = os.path.realpath(SYMLINK_PATH)
            if os.path.isfile(target):
                return target
        except Exception:
            pass

    # Default to Tree.mp4 if present
    default_tree = os.path.join(WALLPAPER_DIR, "Tree.mp4")
    if os.path.isfile(default_tree):
        return default_tree

    # Find first available wallpaper
    files = list_available_files()
    if files:
        return files[0]

    return default_tree


def list_available_files() -> list:
    """Lists all valid wallpaper files in ~/Wallpapers sorted by name."""
    if not os.path.isdir(WALLPAPER_DIR):
        return []
    valid = []
    for f in sorted(os.listdir(WALLPAPER_DIR)):
        if f.startswith("."):
            continue
        ext = os.path.splitext(f)[1].lower()
        if ext in VIDEO_EXTS or ext in IMAGE_EXTS:
            valid.append(os.path.join(WALLPAPER_DIR, f))
    return valid


def get_thumbnail(path: str) -> str:
    """Returns a thumbnail path for a wallpaper (generating via ffmpeg for videos if needed)."""
    ensure_dirs()
    filename = os.path.basename(path)
    base_name, ext = os.path.splitext(filename)
    ext = ext.lower()

    if ext in {".png", ".jpg", ".jpeg"}:
        return path

    thumb_file = os.path.join(WALLPAPER_CACHE, f"{filename}.jpg")
    if os.path.isfile(thumb_file) and os.path.getsize(thumb_file) > 0:
        return thumb_file

    # Check for a sibling thumbnail in cache (e.g. Tree.mp4.jpg for Tree.webp)
    sibling_thumb = os.path.join(WALLPAPER_CACHE, f"{base_name}.mp4.jpg")
    if os.path.isfile(sibling_thumb) and os.path.getsize(sibling_thumb) > 0:
        try:
            shutil.copyfile(sibling_thumb, thumb_file)
            return thumb_file
        except Exception:
            return sibling_thumb

    # Check for sibling static images in ~/Wallpapers
    for s_ext in [".png", ".jpg", ".jpeg"]:
        sibling_img = os.path.join(WALLPAPER_DIR, f"{base_name}{s_ext}")
        if os.path.isfile(sibling_img):
            return sibling_img

    # Extract 1st frame with ffmpeg
    try:
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-ss",
                "00:00:01",
                "-i",
                path,
                "-vframes",
                "1",
                "-update",
                "1",
                "-vf",
                "scale=480:-1",
                thumb_file,
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
            timeout=5,
        )
        if os.path.isfile(thumb_file) and os.path.getsize(thumb_file) > 0:
            return thumb_file
    except Exception:
        pass

    return path


def list_wallpapers_data() -> dict:
    """Returns a structured dictionary of all wallpapers with metadata and active state."""
    active = get_active_wallpaper()
    files = list_available_files()
    items = []

    for path in files:
        filename = os.path.basename(path)
        base_name, ext = os.path.splitext(filename)
        ext = ext.lower()
        is_video = ext in VIDEO_EXTS

        # Format user-friendly name (e.g. 'Tree-Still' -> 'Tree Still')
        display_name = base_name.replace("-", " ").replace("_", " ")

        thumb = get_thumbnail(path)
        is_active = os.path.realpath(path) == os.path.realpath(active)

        items.append({
            "name": display_name,
            "filename": filename,
            "path": path,
            "type": "video" if is_video else "image",
            "format": ext.lstrip(".").upper(),
            "thumb": thumb,
            "active": is_active,
        })

    data = {
        "active": active,
        "count": len(items),
        "wallpapers": items,
    }
    try:
        atomic_write_json(WALLPAPERS_JSON, data)
    except Exception:
        pass

    return data


def send_mpv_command(cmd_list: list) -> bool:
    """Sends a JSON command to the mpvpaper IPC socket."""
    if not os.path.exists(SOCKET_PATH):
        return False
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(0.8)
        sock.connect(SOCKET_PATH)
        payload = json.dumps({"command": cmd_list}) + "\n"
        sock.sendall(payload.encode("utf-8"))
        sock.close()
        return True
    except Exception:
        return False


def switch_wallpaper(path: str) -> bool:
    """Switches mpvpaper to the new wallpaper via IPC or process restart."""
    if not os.path.isfile(path):
        return False

    # 1. Try zero-flicker IPC switch
    if send_mpv_command(["loadfile", path, "replace"]):
        return True

    # 2. Socket failed or mpvpaper not running: spawn clean process
    try:
        subprocess.run(["pkill", "-x", "mpvpaper"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.1)
    except Exception:
        pass

    if os.path.exists(SOCKET_PATH):
        try:
            os.remove(SOCKET_PATH)
        except Exception:
            pass

    cmd = [
        "mpvpaper",
        "-o",
        f"no-audio loop hwdec=auto panscan=1.0 image-display-duration=inf input-ipc-server={SOCKET_PATH}",
        "ALL",
        path,
    ]
    try:
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return True
    except Exception as e:
        print(f"Error launching mpvpaper: {e}", file=sys.stderr)
        return False


def set_wallpaper(path: str) -> bool:
    """Sets the active wallpaper, saves state, and updates the live display."""
    ensure_dirs()
    path = os.path.abspath(os.path.expanduser(path))
    if not os.path.isfile(path):
        print(f"Error: Wallpaper file not found: {path}", file=sys.stderr)
        return False

    # 1. Update symlink ~/.cache/theme/active-wallpaper
    try:
        if os.path.islink(SYMLINK_PATH) or os.path.exists(SYMLINK_PATH):
            os.remove(SYMLINK_PATH)
        os.symlink(path, SYMLINK_PATH)
    except Exception as e:
        print(f"Warning updating symlink: {e}", file=sys.stderr)

    # 2. Update ~/.cache/theme/state.json atomically
    state = {}
    if os.path.exists(STATE_JSON):
        try:
            with open(STATE_JSON, "r") as f:
                state = json.load(f)
        except Exception:
            state = {}
    state["wallpaper"] = path
    try:
        atomic_write_json(STATE_JSON, state)
    except Exception as e:
        print(f"Warning writing state.json: {e}", file=sys.stderr)

    # 3. Live switch mpvpaper via UNIX socket (immediate, zero flicker)
    success = switch_wallpaper(path)

    # 4. Fast in-memory update for wallpapers.json without re-running ffmpeg
    try:
        if os.path.exists(WALLPAPERS_JSON):
            with open(WALLPAPERS_JSON, "r") as f:
                cached = json.load(f)
            cached["active"] = path
            for item in cached.get("wallpapers", []):
                item["active"] = (os.path.realpath(item.get("path", "")) == os.path.realpath(path))
            atomic_write_json(WALLPAPERS_JSON, cached)
    except Exception:
        pass

    print(f"Wallpaper set to: {path} (IPC switch: {success})")
    return success
    return success


def start_daemon():
    """Starts mpvpaper with the active wallpaper and IPC socket enabled."""
    active = get_active_wallpaper()
    switch_wallpaper(active)


def main():
    parser = argparse.ArgumentParser(description="Wallpaper Manager for Dorville Dotfiles")
    parser.add_argument("--list", action="store_true", help="Output JSON list of available wallpapers")
    parser.add_argument("--set", type=str, help="Set active wallpaper to the specified file path")
    parser.add_argument("--active", action="store_true", help="Print the active wallpaper path")
    parser.add_argument("--start", action="store_true", help="Start or restart mpvpaper with IPC socket")
    args = parser.parse_args()

    if args.list:
        data = list_wallpapers_data()
        print(json.dumps(data))
        return

    if args.active:
        print(get_active_wallpaper())
        return

    if args.set:
        success = set_wallpaper(args.set)
        sys.exit(0 if success else 1)

    if args.start:
        start_daemon()
        return

    parser.print_help()


if __name__ == "__main__":
    main()
