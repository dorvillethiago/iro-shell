"""The Material You theme: an Iro theme made from the wallpaper, with matugen.

Iro picks the seed itself (matugen's own pick follows small vivid details or asks): the
picture's leading hue, each area counted by its color strength squared, so vivid areas lead
and a few specks don't. Every seed gets the same scheme, whose accents are about equally
strong, so a quiet picture's aren't grey nor a green one's neon; a picture with next to no
color gets no theme at all, and the caller keeps Iro's look (Material would invent a blue).
Material has no terminal colors: those are the usual hues, each turned a little toward the
theme's primary. The result is kept per picture in ~/.cache/theme/material.json.
"""

import hashlib
import json
import math
import os
import shutil
import subprocess

import grade

VERSION = 3
CACHE = os.path.expanduser("~/.cache/theme/material.json")
GREY = 0.008       # mean color strength (OKLab chroma) below which a picture has no color to follow
SCHEME = "scheme-tonal-spot"
TINT = 0.004       # the most color strength in backgrounds and borders: windows sit next to unthemed, grey apps
TERMINAL_HUES = {"red": 25, "green": 145, "yellow": 95, "blue": 255, "magenta": 330, "cyan": 200}


def pixels(path: str, width: int = 64, height: int = 36) -> list:
    """The picture, scaled very small, in OKLab (the first frame of a video or animation)."""
    res = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-frames:v", "1", "-vf", f"scale={width}:{height}",
                          "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"], capture_output=True, timeout=20, check=False)
    raw = res.stdout if res.returncode == 0 else b""
    return [grade.oklab("#%02x%02x%02x" % tuple(raw[i:i + 3])) for i in range(0, len(raw) - 2, 3)]


def seed(px: list) -> str | None:
    """The seed (hex) for the picture's pixels, or None when they have next to no color."""
    if not px:
        return None
    bins, sums = [0.0] * 36, [[0.0, 0.0, 0.0, 0.0] for _ in range(36)]
    total = 0.0
    for L, a, b in px:
        c = math.hypot(a, b)
        total += c
        if c < 0.015:
            continue
        k = int((math.degrees(math.atan2(b, a)) % 360) // 10)
        w = c * c
        bins[k] += w
        sums[k][0] += L * w
        sums[k][1] += a * w
        sums[k][2] += b * w
        sums[k][3] += w
    if total / len(px) < GREY or max(bins) == 0:
        return None
    k = max(range(36), key=lambda i: bins[i] + 0.5 * (bins[i - 1] + bins[(i + 1) % 36]))
    L, a, b, w = sums[k]
    return grade.from_oklab(L / w, a / w, b / w)


def _lch(L: float, c: float, h: float) -> str:
    return grade.from_oklab(L, c * math.cos(math.radians(h)), c * math.sin(math.radians(h)))


def _quiet(hex_code: str) -> str:
    """The color with its strength held to TINT, its lightness and hue kept."""
    L, a, b = grade.oklab(hex_code)
    k = min(1.0, TINT / max(math.hypot(a, b), 1e-6))
    return grade.from_oklab(L, a * k, b * k)


def from_matugen(roles: dict, name: str = "Material You") -> dict:
    """An Iro theme entry from matugen's dark colors (role -> hex)."""
    _, a, b = grade.oklab(roles["primary"])
    primary_hue = math.degrees(math.atan2(b, a))

    def toward_primary(h: float) -> float:
        d = ((primary_hue - h + 180) % 360) - 180
        return h + max(-15.0, min(15.0, d * 0.5))

    normal = {k: _lch(0.72, 0.13, toward_primary(h)) for k, h in TERMINAL_HUES.items()}
    bright = {k: _lch(0.82, 0.11, toward_primary(h)) for k, h in TERMINAL_HUES.items()}
    normal.update(black=roles["surface_container_highest"], white=roles["on_surface_variant"])
    bright.update(black=roles["outline"], white=roles["on_surface"])
    order = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
    return {
        "name": name, "light": False,
        "background": _quiet(roles["surface"]), "surface": _quiet(roles["surface_container"]),
        "surface_variant": _quiet(roles["surface_container_high"]), "foreground": roles["on_surface"],
        "foreground_muted": roles["on_surface_variant"], "border": _quiet(roles["outline_variant"]),
        "selection_bg": roles["secondary_container"], "accent": roles["primary"], "support": roles["tertiary"],
        "neutral": True,     # made from the picture: no need to tint it toward itself
        "ansi": {"normal": {k: normal[k] for k in order}, "bright": {k: bright[k] for k in order}},
    }


def matugen(seed_hex: str) -> dict | None:
    """matugen's dark roles for a seed, or None without matugen or when it fails."""
    exe = shutil.which("matugen")
    if not exe:
        return None
    try:
        res = subprocess.run([exe, "color", "hex", seed_hex, "-t", SCHEME, "-m", "dark", "--json", "hex", "--dry-run"],
                             capture_output=True, text=True, timeout=20, check=False)
        colors = json.loads(res.stdout)["colors"] if res.returncode == 0 else None
        return {k: v["dark"]["color"] for k, v in colors.items()} if colors else None
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError):
        return None


def _key(picture: str) -> str:
    try:
        st = os.stat(picture)
    except OSError:
        return ""
    return hashlib.sha256(f"{os.path.realpath(picture)}|{st.st_mtime_ns}|{st.st_size}|v{VERSION}".encode()).hexdigest()[:16]


def theme_for(picture: str, name: str = "Material You") -> dict | None:
    """The theme made from `picture`, or None (no picture, no color in it, or no matugen)."""
    key = _key(picture)
    if not key:
        return None
    try:
        with open(CACHE, encoding="utf-8") as f:
            cached = json.load(f)
        if cached.get("key") == key:
            return cached.get("theme")
    except (OSError, ValueError):
        pass
    s = seed(pixels(picture))
    roles = matugen(s) if s else None
    theme = from_matugen(roles, name) if roles else None
    if not theme and s:
        return None      # matugen missing or failed: try again next time, don't remember it
    try:
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        tmp = f"{CACHE}.{os.getpid()}.tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"key": key, "theme": theme}, f)
        os.replace(tmp, CACHE)
    except OSError:
        pass
    return theme
