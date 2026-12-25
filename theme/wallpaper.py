#!/usr/bin/env python3
"""
Wallpaper engine for Iro Shell.
Shows the wallpaper with swaybg (one still picture per screen, no frames kept in memory),
optionally tints it to the active curated theme with a color grade (grade.py; cached per wallpaper + theme),
finds wallpapers in ~/Wallpapers, makes thumbnails and saves the choice. The shell fades
between wallpapers (WallpaperFade.qml); without a shell they are swapped directly.
Strictly respects the Zero Git Pollution rule: state lives in ~/.cache/theme/
"""

import argparse
import hashlib
import json
import os
import signal
import subprocess
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from fileio import atomic_write_bytes, atomic_write_text, load_json_object, locked  # noqa: E402
import grade  # noqa: E402

WALLPAPER_DIR = os.path.expanduser("~/Wallpapers")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
WALLPAPER_CACHE = os.path.join(CACHE_DIR, "wallpapers")
GRADE_CACHE = os.path.join(WALLPAPER_CACHE, "grades")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
COLORS_JSON = os.path.join(os.path.dirname(os.path.realpath(__file__)), "colors.json")
WALLPAPERS_JSON = os.path.join(CACHE_DIR, "wallpapers.json")
SIZES_JSON = os.path.join(CACHE_DIR, "wallpaper-sizes.json")   # asking ffprobe takes ~0.1 s a picture
SYMLINK_PATH = os.path.join(CACHE_DIR, "active-wallpaper")
BLUR_WALLPAPER = os.path.join(CACHE_DIR, "wallpaper_blur.jpg")
SHOWN_LINK = os.path.join(CACHE_DIR, "shown-wallpaper")   # the picture on the desktop, tinted or not: the lock screen's
# Wallhaven/Bing pictures tried without downloading: the last few, to go back to.
TRY_DIR = os.path.join(CACHE_DIR, "wallhaven-try")
TRIED_KEPT = 6   # also in WallpaperPage.qml
# Shipped fallback, used when ~/Wallpapers is empty.
DEFAULT_WALLPAPER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "wallpapers", "night-clouds.jpg")

# swaybg draws one still picture per screen. Its PID is kept so the next one can replace it.
WALL_BIN = "swaybg"
PID_FILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or CACHE_DIR, "iro-wallpaper.pid")
# What swaybg reads as it is; anything else is shown as a still frame (see resolve_displayable_image).
STILL_EXTS = {".png", ".jpg", ".jpeg"}
THUMB_W, THUMB_H = 540, 304   # what the gallery's cards ask for (WallpaperCard.qml)

VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov"}
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}


def ensure_dirs():
    os.makedirs(WALLPAPER_DIR, exist_ok=True)
    os.makedirs(CACHE_DIR, exist_ok=True)
    os.makedirs(WALLPAPER_CACHE, exist_ok=True)


def atomic_write_json(filepath: str, data: dict):
    """Atomically writes JSON to filepath using a temporary file in the same directory."""
    ensure_dirs()
    atomic_write_text(filepath, json.dumps(data, indent=2) + "\n")


def _load_json(path: str) -> dict:
    try:
        return load_json_object(path)
    except OSError:   # a damaged file is set aside and reads as {}
        return {}


def get_active_wallpaper() -> str:
    """Returns the absolute path to the active raw wallpaper, or a sensible default."""
    ensure_dirs()
    wp = _load_json(STATE_JSON).get("wallpaper")
    if isinstance(wp, str) and os.path.isfile(wp):
        return wp

    if os.path.islink(SYMLINK_PATH):
        try:
            target = os.path.realpath(SYMLINK_PATH)
            if os.path.isfile(target):
                return target
        except Exception:
            pass

    files = list_available_files()
    if files:
        return files[0]

    return DEFAULT_WALLPAPER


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


def _ffmpeg_to_file(args: list, dest: str, timeout: float) -> bool:
    """Runs ffmpeg into a temporary file; replaces `dest` only if it finished cleanly."""
    folder, name = os.path.split(dest)
    tmp = os.path.join(folder, f".{name}.{os.getpid()}.tmp.jpg")
    try:
        res = subprocess.run(["ffmpeg", "-y", *args, tmp], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, check=False, timeout=timeout)
        if res.returncode == 0 and os.path.isfile(tmp) and os.path.getsize(tmp) > 0:
            os.replace(tmp, dest)
            return True
    except (OSError, subprocess.SubprocessError):
        pass
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return False


def _gif_frames(f):
    """Yields once per frame of an open GIF, reading no further than it has to."""
    header = f.read(13)
    if header[:6] not in (b"GIF87a", b"GIF89a") or len(header) < 13:
        return
    if header[10] & 0x80:
        f.seek(3 << ((header[10] & 7) + 1), os.SEEK_CUR)   # global palette
    while block := f.read(1):
        if block == b"\x21":        # extension
            f.read(1)
        elif block == b"\x2c":      # frame
            descriptor = f.read(9)
            if len(descriptor) < 9:
                return
            if descriptor[8] & 0x80:
                f.seek(3 << ((descriptor[8] & 7) + 1), os.SEEK_CUR)
            f.read(1)
            yield True
        else:
            return
        while (size := f.read(1)) and size != b"\0":
            f.seek(size[0], os.SEEK_CUR)


def is_animated(path: str) -> bool:
    """Whether this file moves: a GIF with several frames or an animated WebP. It is shown still."""
    try:
        with open(path, "rb") as f:
            ext = os.path.splitext(path)[1].lower()
            if ext == ".gif":
                frames = _gif_frames(f)
                return next(frames, False) and next(frames, False)
            if ext == ".webp":
                head = f.read(21)
                return head[:4] == b"RIFF" and head[8:16] == b"WEBPVP8X" and bool(head[20:] and head[20] & 0x02)
    except OSError:
        pass
    return False


def wait_until_settled(limit: float = 60.0, pause: float = 0.7) -> bool:
    """Waits while files are still being copied or downloaded into ~/Wallpapers."""
    def snapshot():
        found = {}
        for path in list_available_files():
            try:
                st = os.stat(path)
                found[path] = (st.st_size, st.st_mtime_ns)
            except OSError:
                continue
        return found

    before, end = snapshot(), time.monotonic() + limit
    while time.monotonic() < end:
        time.sleep(pause)
        now = snapshot()
        if now == before:
            return True
        before = now
    return False


def _is_fresh(thumb: str, path: str) -> bool:
    """A usable cached file that isn't older than what it was made from."""
    try:
        t = os.stat(thumb)
        return t.st_size > 0 and t.st_mtime >= os.stat(path).st_mtime
    except OSError:
        return False


def get_thumbnail(path: str) -> str:
    """Returns a thumbnail path for a wallpaper (generating via ffmpeg for videos if needed)."""
    ensure_dirs()
    filename = os.path.basename(path)
    base_name, ext = os.path.splitext(filename)
    ext = ext.lower()

    if ext in STILL_EXTS:
        small = still_thumb_name(path)
        return small if _is_fresh(small, path) else path

    thumb_file = os.path.join(WALLPAPER_CACHE, f"{filename}.jpg")
    if _is_fresh(thumb_file, path):
        return thumb_file

    sibling_thumb = os.path.join(WALLPAPER_CACHE, f"{base_name}.mp4.jpg")
    if _is_fresh(sibling_thumb, path):
        try:
            with open(sibling_thumb, "rb") as f:
                atomic_write_bytes(thumb_file, f.read())
            return thumb_file
        except Exception:
            return sibling_thumb

    for s_ext in [".png", ".jpg", ".jpeg"]:
        sibling_img = os.path.join(WALLPAPER_DIR, f"{base_name}{s_ext}")
        if os.path.isfile(sibling_img):
            return sibling_img

    for seek in (["-ss", "00:00:01"], []):
        args = [*seek, "-i", path, "-vframes", "1", "-update", "1", "-vf", "scale=480:-1"]
        if _ffmpeg_to_file(args, thumb_file, timeout=5):
            return thumb_file
    return path


def still_thumb_name(path: str) -> str:
    return os.path.join(WALLPAPER_CACHE, f"{os.path.basename(path)}.thumb.jpg")


def make_still_thumb(path: str) -> bool:
    """A 540 x 304 JPEG covering the card the gallery shows it in, keeping its shape."""
    args = ["-i", path, "-vframes", "1", "-vf", f"scale={THUMB_W}:{THUMB_H}:force_original_aspect_ratio=increase",
            "-q:v", "3", "-update", "1"]
    return _ffmpeg_to_file(args, still_thumb_name(path), timeout=20)


LUT_STRENGTH_DEFAULT = 50


def theme_palette(theme_id: str = None) -> tuple:
    """Returns (theme_id, theme_wallpaper_enabled, strength_pct)."""
    catalog = _load_json(COLORS_JSON)
    themes = catalog.get("themes", {})
    default_cfg = catalog.get("default", {})
    default_id = default_cfg.get("theme", "iro")
    state = _load_json(STATE_JSON)

    chosen = theme_id or state.get("theme") or default_id
    if chosen not in themes:
        chosen = default_id if default_id in themes else next(iter(themes), "iro")

    enabled = state.get("theme_wallpaper", default_cfg.get("theme_wallpaper", False))
    if not isinstance(enabled, bool):
        enabled = False

    raw_strength = state.get("theme_wallpaper_strength", default_cfg.get("theme_wallpaper_strength", LUT_STRENGTH_DEFAULT))
    if isinstance(raw_strength, (int, float)) and not isinstance(raw_strength, bool):
        strength = min(100, max(10, int(raw_strength)))
    else:
        strength = LUT_STRENGTH_DEFAULT

    return chosen, enabled, strength


def theme_entry(theme_id: str) -> dict:
    """The theme's own entry in colors.json, or {}."""
    return _load_json(COLORS_JSON).get("themes", {}).get(theme_id, {}) or {}


def grade_applies(theme_id: str) -> bool:
    """False for a theme that leaves pictures as they are (Iro): its pictures need no tinted copy."""
    entry = theme_entry(theme_id)
    return bool(entry) and grade.changes(entry)


def themed_copy_name(picture: str, theme_id: str, strength: int = LUT_STRENGTH_DEFAULT) -> str:
    digest = hashlib.sha256(os.path.realpath(picture).encode("utf-8", errors="replace")).hexdigest()[:8]
    sig = grade.signature(theme_entry(theme_id))
    return os.path.join(WALLPAPER_CACHE, f"{os.path.basename(picture)}.{digest}.{theme_id}.{sig}.grade-{strength}.jpg")


def grade_cube(theme_id: str, strength: int) -> str:
    """The theme's grade at `strength`, made once and kept (in the wallpaper cache)."""
    entry = theme_entry(theme_id)
    path = os.path.join(GRADE_CACHE, f"{theme_id}.{grade.signature(entry)}.{strength}.cube")
    if not os.path.isfile(path):
        os.makedirs(GRADE_CACHE, exist_ok=True)
        atomic_write_text(path, grade.cube(entry, strength / 100.0))
    return path


def _filter_path(path: str) -> str:
    """A file name as one quoted ffmpeg filter value."""
    return "'" + path.replace("\\", "\\\\").replace("'", "'\\''") + "'"


def themed_image(path: str, theme_id: str = None, enabled: bool = None, make: bool = True,
                 screens: list = None, strength: int = None) -> str:
    """Returns the displayable wallpaper color-graded for the active theme (grade.py; cached).

    Falls back to the un-themed displayable image when theme_wallpaper is off, when the theme
    leaves pictures as they are, when grading fails, or when `make=False` and no fresh cached
    copy exists yet.
    """
    displayable = resolve_displayable_image(path, make=make, screens=screens)
    if not displayable or not os.path.isfile(displayable) or os.path.splitext(displayable)[1].lower() not in STILL_EXTS:
        return displayable

    tid, state_enabled, state_strength = theme_palette(theme_id)
    use_lut = state_enabled if enabled is None else bool(enabled)
    if not use_lut or not grade_applies(tid):
        return displayable

    pct = state_strength if strength is None else min(100, max(10, int(strength)))

    ensure_dirs()
    dest = themed_copy_name(displayable, tid, pct)
    if _is_fresh(dest, displayable):
        return dest
    if not make:
        return displayable

    try:
        cube = grade_cube(tid, pct)
    except (OSError, KeyError, ValueError) as e:
        print(f"Warning: couldn't make the {tid} grade: {e}", file=sys.stderr)
        return displayable
    if _ffmpeg_to_file(["-i", displayable, "-vf", f"lut3d=file={_filter_path(cube)}", "-q:v", "2"], dest, timeout=30):
        return dest
    print(f"Warning: couldn't tint {os.path.basename(displayable)} for {tid}", file=sys.stderr)
    return displayable


def list_wallpapers_data() -> dict:
    """Returns a structured dictionary of all wallpapers with metadata and active state."""
    ensure_dirs()
    files = list_available_files()
    items = []
    screens = _screens()
    missing = False
    sizes = _load_sizes()
    known = dict(sizes)
    tid, use_lut, lut_strength = theme_palette()
    grades = use_lut and grade_applies(tid)

    for path in files:
        filename = os.path.basename(path)
        base_name, ext = os.path.splitext(filename)
        ext = ext.lower()
        is_video = ext in VIDEO_EXTS
        display_name = base_name.replace("-", " ").replace("_", " ")

        thumb = get_thumbnail(path)
        missing = missing or (ext in STILL_EXTS and thumb == path)

        base_display = path
        if ext in STILL_EXTS:
            size = _known_size(path, sizes) if screens else None
            plan = size and screen_copy_plan(size, screens)
            if plan:
                copy = _copy_name(path, plan)
                base_display = copy if _is_fresh(copy, path) else path
                missing = missing or base_display == path
        else:
            still = os.path.join(WALLPAPER_CACHE, f"{filename}.still.jpg")
            base_display = still if _is_fresh(still, path) else thumb
            missing = missing or base_display == thumb

        display = base_display
        themed = False
        if use_lut and grades and os.path.splitext(base_display)[1].lower() in STILL_EXTS:
            lut_copy = themed_copy_name(base_display, tid, lut_strength)
            if _is_fresh(lut_copy, base_display):
                display = lut_copy
                themed = True
            else:
                missing = True

        items.append({
            "name": display_name,
            "filename": filename,
            "path": path,
            "still": is_video or is_animated(path),
            "thumb": thumb,
            "display": display,
            "themed": themed,
        })

    data = {"wallpapers": items}
    if missing:
        try:
            subprocess.Popen(["nice", "-n", "10", sys.executable, os.path.realpath(__file__), "--prepare"],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            pass
    try:
        saved = load_json_object(WALLPAPERS_JSON)
    except OSError:
        saved = None
    if saved != data:
        try:
            atomic_write_json(WALLPAPERS_JSON, data)
        except Exception:
            pass
    sizes = {p: v for p, v in sizes.items() if p in files}
    if sizes != known:
        try:
            atomic_write_json(SIZES_JSON, sizes)
        except Exception:
            pass

    return data


def _screens() -> list:
    """The (width, height) in pixels of each screen, from niri. Empty outside niri."""
    try:
        res = subprocess.run(["niri", "msg", "--json", "outputs"], capture_output=True, text=True, timeout=2)
        outputs = json.loads(res.stdout) if res.returncode == 0 else {}
    except (OSError, subprocess.SubprocessError, ValueError):
        return []
    screens = []
    for o in outputs.values() if isinstance(outputs, dict) else []:
        try:
            mode = o["modes"][o["current_mode"]]
            w, h = int(mode["width"]), int(mode["height"])
        except (KeyError, IndexError, TypeError, ValueError):
            continue
        if "90" in str((o.get("logical") or {}).get("transform", "")) or "270" in str((o.get("logical") or {}).get("transform", "")):
            w, h = h, w
        screens.append((w, h))
    return screens


def _load_sizes() -> dict:
    try:
        return load_json_object(SIZES_JSON)
    except OSError:
        return {}


def _known_size(path: str, sizes: dict):
    """The picture's size, measured once for each version of the file."""
    try:
        st = os.stat(path)
    except OSError:
        return None
    stamp = [st.st_size, st.st_mtime_ns]
    seen = sizes.get(path)
    if isinstance(seen, list) and len(seen) == 4 and seen[:2] == stamp:
        return tuple(seen[2:])
    size = _picture_size(path)
    if size:
        sizes[path] = stamp + list(size)
    return size


def _picture_size(path: str):
    try:
        res = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                              "-of", "csv=p=0", path], capture_output=True, text=True, timeout=5)
        w, h = (int(n) for n in res.stdout.split()[0].split(",")[:2])
        return (w, h) if w > 0 and h > 0 else None
    except (OSError, subprocess.SubprocessError, ValueError, IndexError):
        return None


def screen_copy_plan(size: tuple, screens: list):
    """How to cut a picture of `size` down to what "fill" shows of it on `screens`."""
    w, h = size
    if not screens:
        return None
    ratio = w / h
    parts = [(w * min(1.0, (sw / sh) / ratio), h * min(1.0, ratio / (sw / sh)), sw) for sw, sh in screens]
    crop_w, crop_h = max(p[0] for p in parts), max(p[1] for p in parts)
    scale = min(1.0, max(sw / pw for pw, _, sw in parts))
    out_w, out_h = int(crop_w * scale) // 2 * 2, int(crop_h * scale) // 2 * 2
    if out_w * out_h >= 0.9 * w * h:
        return None
    return int(crop_w) // 2 * 2, int(crop_h) // 2 * 2, out_w, out_h


def _copy_name(picture: str, plan: tuple) -> str:
    return os.path.join(WALLPAPER_CACHE, f"{os.path.basename(picture)}.{plan[2]}x{plan[3]}.screen.jpg")


def screen_copy(picture: str, make: bool = True, screens: list = None) -> str:
    """A copy of a big picture cut to the screens, which decodes quickly; else `picture`."""
    screens = _screens() if screens is None else screens
    size = _picture_size(picture)
    plan = size and screen_copy_plan(size, screens)
    if not plan:
        return picture
    copy = _copy_name(picture, plan)
    if _is_fresh(copy, picture):
        return copy
    if make:
        crop_w, crop_h, out_w, out_h = plan
        if _ffmpeg_to_file(["-i", picture, "-vf", f"crop={crop_w}:{crop_h},scale={out_w}:{out_h}", "-q:v", "2"], copy, timeout=30):
            return copy
    return picture


def resolve_displayable_image(path: str, make: bool = True, screens: list = None) -> str:
    """What swaybg and the grade read: a still picture, cut to the screens if it's big."""
    still = _still_picture(path)
    if not still or not os.path.isfile(still) or os.path.splitext(still)[1].lower() not in STILL_EXTS:
        return still
    return screen_copy(still, make=make, screens=screens)


def _still_picture(path: str) -> str:
    """PNG and JPEG as they are, one full-size frame of anything else."""
    if not path or not os.path.isfile(path):
        return path
    path = os.path.abspath(os.path.expanduser(path))
    if os.path.splitext(path)[1].lower() in STILL_EXTS:
        return path
    ensure_dirs()
    still = os.path.join(WALLPAPER_CACHE, f"{os.path.basename(path)}.still.jpg")
    if _is_fresh(still, path):
        return still
    for seek in (["-ss", "00:00:01"], []):
        if _ffmpeg_to_file([*seek, "-i", path, "-vframes", "1", "-update", "1", "-q:v", "2"], still, timeout=20):
            return still
    return path


def generate_blurred_backdrop(path: str, pre_resolved: bool = False) -> str:
    """Generates an ultra-fast blurred background for Niri's overview backdrop (~150-250ms)."""
    ensure_dirs()
    if not path or not os.path.exists(path):
        return BLUR_WALLPAPER

    displayable = path if pre_resolved else themed_image(path)
    args = ["-i", displayable, "-vframes", "1", "-update", "1",
            "-vf", "scale=1920:-1:flags=fast_bilinear,boxblur=25:5", "-q:v", "3"]
    if _ffmpeg_to_file(args, BLUR_WALLPAPER, timeout=5):
        _tell_shell_blurred()
    return BLUR_WALLPAPER


def _tell_shell_blurred():
    """Asks the shell to load the blurred overview backdrop again."""
    try:
        subprocess.run(["qs", "ipc", "call", "backdrop", "reload"], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.0)
    except Exception:
        pass


def _pids(name: str) -> list:
    """This user's processes called `name`, read from /proc (pgrep isn't always installed)."""
    pids = []
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            if os.stat(f"/proc/{entry}").st_uid != os.getuid():
                continue
            with open(f"/proc/{entry}/comm") as f:
                if f.read().strip() == name:
                    pids.append(int(entry))
        except OSError:
            continue
    return pids


def _alive(pid: int) -> bool:
    """Whether `pid` is a running swaybg, not one that has exited."""
    try:
        with open(f"/proc/{pid}/comm") as f:
            if f.read().strip() != WALL_BIN:
                return False
        with open(f"/proc/{pid}/stat") as f:
            return f.read().rsplit(")", 1)[1].split()[0] not in ("Z", "X")
    except (OSError, IndexError):
        return False


def _swaybg_pid():
    """The PID of the swaybg we started last, if it's still running."""
    try:
        with open(PID_FILE) as f:
            pid = int(f.read().split()[0])
    except (OSError, ValueError, IndexError):
        return None
    return pid if _alive(pid) else None


def _spawn_swaybg(picture: str):
    """Starts swaybg in niri's session, so a shell reload never touches it. Returns its PID."""
    cmd = ["env", f"IRO_WALLPAPER={PID_FILE}", WALL_BIN, "-o", "*", "-m", "fill", "-i", picture]
    marker = f"{PID_FILE}.{os.getpid()}.new"
    try:
        os.remove(marker)
    except OSError:
        pass
    try:
        if not os.environ.get("NIRI_SOCKET"):
            raise OSError("not in a niri session")
        res = subprocess.run(["niri", "msg", "action", "spawn", "--", "sh", "-c", 'echo $$ > "$0"; exec "$@"', marker, *cmd],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
        if res.returncode == 0:
            for _ in range(50):
                try:
                    with open(marker) as f:
                        pid = int(f.read().split()[0])
                    os.remove(marker)
                    return pid
                except (OSError, ValueError, IndexError):
                    time.sleep(0.05)
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        return subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True).pid
    except OSError as e:
        print(f"Error launching {WALL_BIN}: {e}", file=sys.stderr)
        return None


def _ours(pid: int) -> bool:
    """Started by this wallpaper.py for this PID file: never someone else's swaybg, or a test's."""
    try:
        with open(f"/proc/{pid}/environ", "rb") as f:
            return f"IRO_WALLPAPER={PID_FILE}".encode() in f.read().split(b"\0")
    except OSError:
        return False


def _stop_other_swaybgs(keep: int) -> None:
    """Stops every swaybg we started but `keep`: a stray one from a race can't outlive a change."""
    for pid in _pids(WALL_BIN):
        if pid != keep and _ours(pid):
            try:
                os.kill(int(pid), signal.SIGTERM)
            except OSError:
                pass


def show_wallpaper(path: str, pre_resolved: bool = False) -> bool:
    """Shows `path` with a new swaybg, then stops every other one."""
    picture = path if pre_resolved else themed_image(path)
    if not picture or not os.path.isfile(picture):
        return False
    with locked(PID_FILE):
        old = _swaybg_pid()
        pid = _spawn_swaybg(picture)
        time.sleep(0.4)
        if not pid or not _alive(pid):
            return False
        atomic_write_text(PID_FILE, f"{pid}\n")
        if old and old != pid:
            try:
                os.kill(old, signal.SIGTERM)
            except OSError:
                pass
        _stop_other_swaybgs(keep=pid)
    return True


def _fade_to(picture: str, how: str = "change") -> bool:
    """Asks the shell to fade to `picture` ("start": at login, with no swaybg yet); it then starts swaybg."""
    try:
        res = subprocess.run(["qs", "ipc", "call", "wallpaper", how, picture],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
        return res.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def _stop_awww() -> None:
    """Stops the wallpaper daemon Iro used before swaybg, if it's still running from an old setup."""
    for pid in _pids("awww-daemon"):
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass


def _link(target: str, link: str) -> None:
    """Points `link` at `target`, in one step."""
    tmp = f"{link}.tmp.{os.getpid()}"
    try:
        os.symlink(target, tmp)
        os.replace(tmp, link)
    except OSError as e:
        print(f"Warning updating {os.path.basename(link)}: {e}", file=sys.stderr)


def reapply_for_theme(path: str = None, theme_id: str = None, enabled: bool = None,
                      strength: int = None) -> str:
    """Recolors the active wallpaper for the chosen theme (when enabled) and refreshes the overview
    backdrop. Returns the resolved image path."""
    ensure_dirs()
    target = path or get_active_wallpaper()
    if not target or not os.path.isfile(target):
        return ""
    shown_pic = themed_image(target, theme_id=theme_id, enabled=enabled, strength=strength)
    _link(shown_pic, SHOWN_LINK)
    generate_blurred_backdrop(shown_pic, pre_resolved=True)
    return shown_pic


def set_wallpaper(path: str, shown: bool = False, follow_theme: bool = True) -> bool:
    """Sets the active wallpaper, saves state, and updates the live display.

    shown=True: the shell is already fading to it (the Wallpaper page asks it first).
    follow_theme: with a theme made from the wallpaper (Chameleon) active, apply it again for
    the new picture; apply.py, which sets the wallpaper itself and then makes the theme, passes False.
    """
    ensure_dirs()
    path = os.path.abspath(os.path.expanduser(path))
    if not os.path.isfile(path):
        print(f"Error: Wallpaper file not found: {path}", file=sys.stderr)
        return False

    with locked(STATE_JSON):
        success = _show_wallpaper(path, shown)
    if not success:
        print(f"couldn't show {os.path.basename(path)}, so nothing was changed", file=sys.stderr)
        return False

    print(f"Wallpaper set to: {path}")
    if follow_theme and theme_entry(theme_palette()[0]).get("dynamic"):
        apply_py = os.path.join(os.path.dirname(os.path.realpath(__file__)), "apply.py")
        try:
            subprocess.run([sys.executable, apply_py], stdout=subprocess.DEVNULL, check=False, timeout=90)
        except (OSError, subprocess.SubprocessError) as e:
            print(f"Warning: the theme didn't follow the wallpaper: {e}", file=sys.stderr)
    return True


def _show_wallpaper(path: str, shown: bool = False) -> bool:
    """Displays `path` (tinted to the theme when enabled) and saves it. Call while locked."""
    new = themed_image(path)
    if not new or not os.path.isfile(new) or os.path.splitext(new)[1].lower() not in STILL_EXTS:
        return False
    if not shown and not _fade_to(new) and not show_wallpaper(new, pre_resolved=True):
        return False

    _link(path, SYMLINK_PATH)
    _link(new, SHOWN_LINK)

    state = _load_json(STATE_JSON)
    state["wallpaper"] = path
    state.pop("wallpaper_transition", None)
    try:
        atomic_write_json(STATE_JSON, state)
    except Exception as e:
        print(f"Warning writing state.json: {e}", file=sys.stderr)

    try:
        tried = [os.path.join(TRY_DIR, n) for n in os.listdir(TRY_DIR)]
        tried.sort(key=lambda p: (p == path, os.path.getmtime(p)), reverse=True)
        for old in tried[TRIED_KEPT:]:
            os.remove(old)
    except OSError:
        pass

    generate_blurred_backdrop(new, pre_resolved=True)
    return True


def start_daemon(wait: float = 3.0):
    """At login: the shell fades the saved wallpaper in, with its chassis."""
    ensure_dirs()
    _stop_awww()
    active = get_active_wallpaper()
    picture = themed_image(active)
    if picture:
        _link(picture, SHOWN_LINK)
    faded = False
    if picture and not _swaybg_pid():
        give_up = time.monotonic() + wait
        while not (faded := _fade_to(picture, "start")) and time.monotonic() < give_up:
            time.sleep(0.1)
    if not faded:
        show_wallpaper(picture, pre_resolved=True)
    if not os.path.isfile(BLUR_WALLPAPER):
        generate_blurred_backdrop(picture, pre_resolved=True)


def main():
    parser = argparse.ArgumentParser(description="Wallpaper manager for Iro Shell (shown with swaybg)")
    parser.add_argument("--list", action="store_true", help="Output JSON list of available wallpapers")
    parser.add_argument("--wait", action="store_true", help="With --list: wait for files still being copied")
    parser.add_argument("--set", type=str, help="Set active wallpaper to the specified file path")
    parser.add_argument("--start", action="store_true", help="Show the saved wallpaper (at login)")
    parser.add_argument("--show", type=str, help="Show this picture now, without saving it (used by the shell's fade)")
    parser.add_argument("--shown", action="store_true", help="With --set: the shell is already showing it")
    parser.add_argument("--prepare", action="store_true", help="Make thumbnails, screen copies, and themed copies that are missing")
    args = parser.parse_args()

    if args.list:
        settled = wait_until_settled() if args.wait else True
        data = {**list_wallpapers_data(), "settled": settled}
        print(json.dumps(data))
        return

    if args.set:
        success = set_wallpaper(args.set, shown=args.shown)
        sys.exit(0 if success else 1)

    if args.start:
        start_daemon()
        return

    if args.show:
        sys.exit(0 if show_wallpaper(args.show, pre_resolved=True) else 1)

    if args.prepare:
        files = list_available_files()
        for path in files:
            if os.path.splitext(path)[1].lower() in STILL_EXTS and not _is_fresh(still_thumb_name(path), path):
                make_still_thumb(path)
        screens = _screens()
        tid, use_lut, lut_strength = theme_palette()
        for path in files:
            themed_image(path, theme_id=tid, enabled=use_lut, screens=screens, strength=lut_strength)
        list_wallpapers_data()
        return

    parser.print_help()


if __name__ == "__main__":
    main()
