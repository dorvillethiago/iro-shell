#!/usr/bin/env python3
"""
Wallpaper Engine for dorville's dotfiles.
Handles live wallpaper transitions (swww daemon with smooth transition animations),
dynamic discovery from ~/Wallpapers, thumbnail generation, and state persistence.
Strictly respects the Zero Git Pollution rule: state lives in ~/.cache/theme/
"""

import argparse
import colorsys
import json
import math
import os
import shutil
import subprocess
import sys
import time
from collections import defaultdict

WALLPAPER_DIR = os.path.expanduser("~/Wallpapers")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
WALLPAPER_CACHE = os.path.join(CACHE_DIR, "wallpapers")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
THEME_JSON = os.path.join(CACHE_DIR, "theme.json")
WALLPAPERS_JSON = os.path.join(CACHE_DIR, "wallpapers.json")
SYMLINK_PATH = os.path.join(CACHE_DIR, "active-wallpaper")
BLUR_WALLPAPER = os.path.join(CACHE_DIR, "wallpaper_blur.jpg")

VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov"}
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
VALID_TRANSITIONS = {
    "simple",
    "fade",
    "left",
    "right",
    "top",
    "bottom",
    "wipe",
    "wave",
    "grow",
    "center",
    "outer",
    "any",
    "random",
    "none",
}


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


def extract_accent_color(path: str) -> str:
    """Extracts a harmonious, vibrant UI accent color from a wallpaper or its thumbnail.

    Uses ffmpeg to sample a 48x48 RGB matrix, clusters pixels by hue, and scores clusters
    by saturation, population, and luminance suitability for dark-mode readability.
    Returns a normalized hex string (e.g. '#64a0d9' or '#d38c69').
    """
    if not path or not os.path.exists(path):
        return "#90d5ff"

    path = os.path.abspath(os.path.expanduser(path))
    filename = os.path.basename(path)
    base_name, ext = os.path.splitext(filename)
    ext = ext.lower()

    sample_file = path
    is_video = ext in VIDEO_EXTS

    # If a pre-generated JPEG thumbnail already exists in cache, use it directly (instant, static)
    thumb_candidate = os.path.join(WALLPAPER_CACHE, f"{filename}.jpg")
    if os.path.isfile(thumb_candidate) and os.path.getsize(thumb_candidate) > 0:
        sample_file = thumb_candidate
        is_video = False
    elif is_video:
        # Generate thumbnail or sample from video directly
        t = get_thumbnail(path)
        if os.path.isfile(t) and t.endswith((".jpg", ".png", ".jpeg")):
            sample_file = t
            is_video = False

    cmd = ["ffmpeg", "-y"]
    # Only seek into video streams; seeking on still images or single-frame thumbs causes ffmpeg to exit with 0 frames
    if is_video:
        cmd.extend(["-ss", "00:00:01"])
    cmd.extend([
        "-i",
        sample_file,
        "-vframes",
        "1",
        "-vf",
        "scale=48:48",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "pipe:1",
    ])

    raw = b""
    try:
        res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=4)
        raw = res.stdout
    except Exception:
        raw = b""

    # Fallback 1: if seeking on video yielded nothing, retry from frame 0
    if len(raw) < 48 * 48 * 3 and is_video:
        try:
            cmd_no_ss = ["ffmpeg", "-y", "-i", sample_file, "-vframes", "1", "-vf", "scale=48:48", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"]
            res = subprocess.run(cmd_no_ss, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=4)
            raw = res.stdout
        except Exception:
            raw = b""

    # Fallback 2: if format was unsupported (e.g. webp_anim), check for a sibling file with same prefix
    if len(raw) < 48 * 48 * 3:
        clean_prefix = base_name.split("-")[0].lower()
        if os.path.isdir(WALLPAPER_DIR):
            for sib in os.listdir(WALLPAPER_DIR):
                if sib != filename and sib.lower().startswith(clean_prefix) and not sib.endswith(".webp"):
                    sib_path = os.path.join(WALLPAPER_DIR, sib)
                    if os.path.isfile(sib_path):
                        return extract_accent_color(sib_path)
        return "#90d5ff"

    import colorsys
    from collections import defaultdict
    import math

    clusters = defaultdict(list)
    for i in range(0, len(raw), 3):
        r, g, b = raw[i], raw[i + 1], raw[i + 2]
        rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
        h, l, s = colorsys.rgb_to_hls(rf, gf, bf)
        _, _, v = colorsys.rgb_to_hsv(rf, gf, bf)

        # Exclude extreme shadow noise (<0.12) and blown-out highlights (>0.95 with low saturation)
        if v < 0.12 or (l > 0.95 and s < 0.12):
            continue

        h_bin = round(h * 36) % 36
        clusters[h_bin].append((r, g, b, h, l, s))

    if not clusters:
        return "#90d5ff"

    scored = []
    for h_bin, items in clusters.items():
        count = len(items)
        avg_r = sum(x[0] for x in items) / count
        avg_g = sum(x[1] for x in items) / count
        avg_b = sum(x[2] for x in items) / count

        avg_h, avg_l, avg_s = colorsys.rgb_to_hls(avg_r / 255.0, avg_g / 255.0, avg_b / 255.0)

        # Suitability for dark UI theme: peak around 0.55 - 0.75
        lum_suit = max(0.1, 1.0 - abs(avg_l - 0.65) * 1.4)
        score = (avg_s ** 1.3) * math.log(count + 1) * lum_suit

        # Target lightness for a luminous, readable accent against dark backgrounds (#000000-#1a1b1e)
        target_l = max(0.62, min(0.78, avg_l if avg_l >= 0.50 else (avg_l + 0.38)))
        target_s = max(0.55, min(0.95, avg_s if avg_s >= 0.30 else (avg_s + 0.35)))

        boosted_r, boosted_g, boosted_b = colorsys.hls_to_rgb(avg_h, target_l, target_s)
        hex_code = f"#{round(boosted_r*255):02x}{round(boosted_g*255):02x}{round(boosted_b*255):02x}"
        scored.append((score, hex_code))

    scored.sort(key=lambda x: x[0], reverse=True)
    return scored[0][1] if scored else "#90d5ff"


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


def resolve_displayable_image(path: str) -> str:
    """Resolves an image file that swww can display directly without long decoding pauses."""
    if not path or not os.path.exists(path):
        return path
    path = os.path.abspath(os.path.expanduser(path))
    filename = os.path.basename(path)
    base_name, ext = os.path.splitext(filename)
    ext = ext.lower()

    # For videos (.mp4), swww cannot display video containers directly.
    # Check for static sibling or cached thumbnail.
    if ext in VIDEO_EXTS:
        for s_ext in [".png", ".jpg", ".jpeg"]:
            sib = os.path.join(WALLPAPER_DIR, f"{base_name}{s_ext}")
            if os.path.isfile(sib):
                return sib
        # Check for -Still.png
        for s_ext in ["-Still.png", "-still.png"]:
            sib = os.path.join(WALLPAPER_DIR, f"{base_name}{s_ext}")
            if os.path.isfile(sib):
                return sib
        thumb = os.path.join(WALLPAPER_CACHE, f"{filename}.jpg")
        if os.path.isfile(thumb) and os.path.getsize(thumb) > 0:
            return thumb
        return get_thumbnail(path)

    # For heavy animated WebP (>5MB), check for sibling static image to avoid >10s frame decode stalls
    if ext == ".webp" and os.path.getsize(path) > 5 * 1024 * 1024:
        for s_ext in ["-Still.png", "-still.png", ".png", ".jpg"]:
            sib = os.path.join(WALLPAPER_DIR, f"{base_name}{s_ext}")
            if os.path.isfile(sib):
                return sib

    return path


def generate_blurred_backdrop(path: str) -> str:
    """Generates an ultra-fast blurred background for Niri's overview backdrop (~150-250ms)."""
    ensure_dirs()
    if not path or not os.path.exists(path):
        return BLUR_WALLPAPER

    displayable = resolve_displayable_image(path)
    tmp_blur = f"{BLUR_WALLPAPER}.tmp.{os.getpid()}.jpg"
    try:
        cmd = [
            "ffmpeg",
            "-y",
            "-i",
            displayable,
            "-vframes",
            "1",
            "-update",
            "1",
            "-vf",
            "scale=1920:-1:flags=fast_bilinear,boxblur=25:5",
            "-q:v",
            "3",
            tmp_blur,
        ]
        res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
        if res.returncode == 0 and os.path.isfile(tmp_blur) and os.path.getsize(tmp_blur) > 0:
            os.replace(tmp_blur, BLUR_WALLPAPER)
            # Notify QuickShell backdrop window if active
            try:
                subprocess.run(
                    ["qs", "ipc", "call", "backdrop", "reload"],
                    check=False,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=1.0,
                )
            except Exception:
                pass
            return BLUR_WALLPAPER
    except Exception as e:
        if os.path.exists(tmp_blur):
            try:
                os.remove(tmp_blur)
            except Exception:
                pass
    return BLUR_WALLPAPER


def ensure_daemon_running() -> bool:
    """Ensures swww-daemon is running, launching it if necessary."""
    try:
        res = subprocess.run(["swww", "query"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.0)
        if res.returncode == 0:
            return True
    except Exception:
        pass

    # Clean up any legacy mpvpaper processes
    subprocess.run(["pkill", "-x", "mpvpaper"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Spawn swww-daemon attached to the compositor session (--no-cache prevents harsh snap of stale frame)
    spawned = False
    try:
        niri_res = subprocess.run(["niri", "msg", "action", "spawn", "--", "swww-daemon", "--no-cache"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if niri_res.returncode == 0:
            spawned = True
    except Exception:
        spawned = False

    if not spawned:
        try:
            subprocess.Popen(["swww-daemon", "--no-cache"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except Exception as e:
            print(f"Error launching swww-daemon: {e}", file=sys.stderr)
            return False

    # Poll for socket readiness (up to 2.5s)
    for _ in range(25):
        time.sleep(0.1)
        try:
            res = subprocess.run(["swww", "query"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=0.5)
            if res.returncode == 0:
                time.sleep(0.05)
                return True
        except Exception:
            pass

    return False


def switch_wallpaper(path: str, transition_type: str = None) -> bool:
    """Switches swww to the new wallpaper using smooth transition animations."""
    if not os.path.isfile(path):
        return False

    ensure_daemon_running()
    displayable = resolve_displayable_image(path)

    # Read transition preference from state.json if not specified
    trans_type = transition_type
    if not trans_type and os.path.exists(STATE_JSON):
        try:
            with open(STATE_JSON, "r") as f:
                st = json.load(f)
            trans_type = st.get("wallpaper_transition")
        except Exception:
            pass

    if not trans_type or trans_type not in VALID_TRANSITIONS:
        trans_type = "wipe"

    cmd = [
        "swww",
        "img",
        displayable,
        "--transition-type",
        trans_type,
        "--transition-duration",
        "1.0",
        "--transition-fps",
        "60",
        "--transition-bezier",
        ".54,0,.34,.99",
    ]
    if trans_type in ("grow", "center", "outer"):
        cmd.extend(["--transition-pos", "center"])

    try:
        res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4)
        return res.returncode == 0
    except Exception as e:
        print(f"Error switching wallpaper with swww: {e}", file=sys.stderr)
        return False


def set_wallpaper(path: str, transition_type: str = None) -> bool:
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
    if transition_type and transition_type in VALID_TRANSITIONS:
        state["wallpaper_transition"] = transition_type
    try:
        atomic_write_json(STATE_JSON, state)
    except Exception as e:
        print(f"Warning writing state.json: {e}", file=sys.stderr)

    # 3. Live switch via swww with transition animations
    success = switch_wallpaper(path, transition_type)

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

    # 5. Generate blurred overview backdrop for Niri Mod+O and workspace transitions
    generate_blurred_backdrop(path)

    # 6. If auto_accent is active in state.json, extract accent and re-theme automatically
    if state.get("auto_accent", False):
        try:
            accent_hex = extract_accent_color(path)
            apply_py = os.path.join(os.path.dirname(__file__), "apply.py")
            if os.path.isfile(apply_py):
                subprocess.run(
                    ["python3", apply_py, "--accent", accent_hex, "--keep-auto-accent"],
                    check=False,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
        except Exception as e:
            print(f"Warning during auto-accent re-theming: {e}", file=sys.stderr)

    print(f"Wallpaper set to: {path} (swww switch: {success})")
    return success


def start_daemon(transition_type: str = None):
    """Starts swww-daemon and initializes the active wallpaper with transition animation."""
    ensure_daemon_running()
    active = get_active_wallpaper()
    switch_wallpaper(active, transition_type=transition_type)
    if not os.path.isfile(BLUR_WALLPAPER):
        generate_blurred_backdrop(active)


def main():
    parser = argparse.ArgumentParser(description="Wallpaper Manager for Dorville Dotfiles (powered by swww)")
    parser.add_argument("--list", action="store_true", help="Output JSON list of available wallpapers")
    parser.add_argument("--set", type=str, help="Set active wallpaper to the specified file path")
    parser.add_argument("--transition", type=str, choices=sorted(VALID_TRANSITIONS), help="Transition animation style (e.g. wipe, fade, wave, grow)")
    parser.add_argument("--active", action="store_true", help="Print the active wallpaper path")
    parser.add_argument("--blur", action="store_true", help="Generate blurred overview backdrop for active wallpaper")
    parser.add_argument("--extract-accent", type=str, nargs="?", const="", help="Extract dominant accent color from specified wallpaper (or active if omitted)")
    parser.add_argument("--start", action="store_true", help="Start swww-daemon and initialize wallpaper")
    args = parser.parse_args()

    if args.list:
        data = list_wallpapers_data()
        print(json.dumps(data))
        return

    if args.active:
        print(get_active_wallpaper())
        return

    if args.blur:
        active = get_active_wallpaper()
        res = generate_blurred_backdrop(active)
        print(f"Generated blurred backdrop: {res}")
        return

    if args.extract_accent is not None:
        target = args.extract_accent if args.extract_accent else get_active_wallpaper()
        print(extract_accent_color(target))
        return

    if args.set:
        success = set_wallpaper(args.set, transition_type=args.transition)
        sys.exit(0 if success else 1)

    if args.start:
        start_daemon(transition_type=args.transition)
        return

    parser.print_help()


if __name__ == "__main__":
    main()
