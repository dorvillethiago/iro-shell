"""The Chameleon theme: an Iro theme made from the wallpaper, with matugen.

Iro picks the hue: the picture's leading one. What counts is how colorful it is, not how much of
it there is, so one orange light in a dark picture is its color; red means an error, so a red one
gives way to the picture's own orange. matugen makes the palette from that hue. Its colors keep
the same relation on every wallpaper (support is the accent's own hue, paler and as light), which is
what makes them look like one set. Material's third color, a fixed step around the wheel, put purple
beside every blue picture; taking support from the picture too gave pairs that fought each other. A
black and white picture gets a black and white theme, made here: Material would invent a blue. The result
is kept per picture in ~/.cache/theme/chameleon.json.
"""

import hashlib
import json
import math
import os
import shutil
import subprocess

import grade

VERSION = 4        # in the cache's key: a change to the rules below makes the theme again
CACHE = os.path.expanduser("~/.cache/theme/chameleon.json")
GREY = 0.02        # a leading color weaker than this (OKLab chroma) looks grey: black and white
AREA = 0.005       # the least part of the picture a hue covers: fewer pixels are specks
ORANGE = 55        # the hue of a clear orange once it is as light as an accent
SCHEME = "scheme-tonal-spot"
TINT = 0.004       # the most color strength in backgrounds and borders: windows sit next to unthemed, grey apps
BINS = 36          # the hue circle in steps of 10 degrees
NEAR_RED = 30      # a leading hue this many degrees from red gives way to orange
SHARE = 0.04       # the least part of the picture's color that has to be orange for that
TERMINAL_HUES = {"red": 25, "green": 145, "yellow": 95, "blue": 255, "magenta": 330, "cyan": 200}


def pixels(path: str, width: int = 64, height: int = 36) -> list:
    """The picture, scaled very small, in OKLab (the first frame of a video or animation)."""
    try:
        res = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-frames:v", "1", "-vf", f"scale={width}:{height}",
                              "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"], capture_output=True, timeout=20, check=False)
    except (OSError, subprocess.SubprocessError):
        return []
    raw = res.stdout if res.returncode == 0 else b""
    return [grade.oklab("#%02x%02x%02x" % tuple(raw[i:i + 3])) for i in range(0, len(raw) - 2, 3)]


def turn(start: float, end: float) -> float:
    """Degrees from one hue to another, the short way: -180 to 180."""
    return ((end - start + 180) % 360) - 180


def hues(px: list) -> list:
    """The picture's hues as (share, hue, color strength), the leading one first.

    Each area counts by its color strength squared, so vivid areas lead and a few specks don't,
    and less the darker it is: the color of a nearly black area isn't seen. Specks are left out.
    """
    bins = [[0.0, 0.0, 0.0, 0] for _ in range(BINS)]
    for L, a, b in px:
        c = math.hypot(a, b)
        if c < 0.015:
            continue
        w = c * c * min(1.0, max(0.0, (L - 0.12) / 0.35))
        k = int((math.degrees(math.atan2(b, a)) % 360) / 360 * BINS) % BINS
        for i, v in enumerate((w, a * w, b * w, 1)):
            bins[k][i] += v
    total = sum(b[0] for b in bins)
    if not total:
        return []
    near = [bins[i][0] + 0.5 * (bins[i - 1][0] + bins[(i + 1) % BINS][0]) for i in range(BINS)]
    found = []
    for i in range(BINS):
        if near[i] >= near[i - 1] and near[i] > near[(i + 1) % BINS]:
            w, a, b, n = (sum(bins[k][j] for k in (i - 1, i, (i + 1) % BINS)) for j in range(4))
            if w and n >= AREA * len(px):
                found.append((w / total, math.degrees(math.atan2(b, a)) % 360, math.hypot(a, b) / w))
    return sorted(found, reverse=True)


def color(L: float, c: float, h: float) -> str:
    """The color, made weaker until a screen can show it: clipping would shift its hue."""
    while True:
        a, b = c * math.cos(math.radians(h)), c * math.sin(math.radians(h))
        made = grade.from_oklab(L, a, b)
        if c <= 0 or math.dist(grade.oklab(made), (L, a, b)) < 0.006:
            return made
        c = max(0.0, c - 0.004)


def has_orange(px: list) -> bool:
    """Whether some of the picture is orange, by the same weights as its hues."""
    total = orange = 0.0
    for L, a, b in px:
        w = (a * a + b * b) * min(1.0, max(0.0, (L - 0.12) / 0.35))
        total += w
        if abs(turn(ORANGE, math.degrees(math.atan2(b, a)))) <= 10:
            orange += w
    return orange > SHARE * total


def lead(px: list) -> float | None:
    """The hue the theme is made from, or None for a black and white picture."""
    found = hues(px)
    if not found or found[0][2] < GREY:
        return None
    hue = found[0][1]
    return float(ORANGE) if abs(turn(TERMINAL_HUES["red"], hue)) < NEAR_RED and has_orange(px) else hue


def _theme(name: str, colors: dict, terminal: dict, vivid: float, ends: tuple) -> dict:
    """The theme entry; `ends` are the terminal's black, white, bright black and bright white."""
    normal = {k: color(0.72, 0.13 * vivid, h) for k, h in terminal.items()}
    bright = {k: color(0.82, 0.11 * vivid, h) for k, h in terminal.items()}
    normal.update(black=ends[0], white=ends[1])
    bright.update(black=ends[2], white=ends[3])
    order = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
    return {"name": name, "light": False, **colors,
            "neutral": True,     # made from the picture: no need to tint it toward itself
            "ansi": {"normal": {k: normal[k] for k in order}, "bright": {k: bright[k] for k in order}}}


def black_and_white(px: list, name: str = "Chameleon") -> dict:
    """The theme for a picture without color: accent near white, support grey, with its faint tint."""
    found = hues(px)
    hue, c = (found[0][1], min(found[0][2], GREY)) if found else (0.0, 0.0)
    tint = min(TINT, c)
    text, muted = color(0.91, tint * 1.5, hue), color(0.80, tint * 3, hue)
    return _theme(name, {
        "background": color(0.185, tint, hue), "surface": color(0.24, tint, hue),
        "surface_variant": color(0.285, tint, hue), "foreground": text, "foreground_muted": muted,
        "border": color(0.40, tint, hue), "selection_bg": color(0.36, c * 0.5, hue),
        "accent": color(0.91, c * 0.7, hue), "support": color(0.72, c, hue),
    }, TERMINAL_HUES, 0.55, (color(0.33, tint, hue), muted, color(0.64, tint * 3, hue), text))


def _quiet(hex_code: str) -> str:
    """The color with its strength held to TINT, its lightness and hue kept."""
    L, a, b = grade.oklab(hex_code)
    k = min(1.0, TINT / max(math.hypot(a, b), 1e-6))
    return grade.from_oklab(L, a * k, b * k)


def from_matugen(roles: dict, name: str = "Chameleon") -> dict:
    """The theme from matugen's dark colors (role -> hex). Material has no terminal colors: those are
    the usual hues, each turned a little toward the accent, but red away from a warm one."""
    _, a, b = grade.oklab(roles["primary"])
    hue = math.degrees(math.atan2(b, a))
    terminal = {k: h + max(-15.0, min(15.0, turn(h, hue) * 0.5)) for k, h in TERMINAL_HUES.items()}
    beside = turn(TERMINAL_HUES["red"], hue)
    if abs(beside) < 45:
        terminal["red"] = TERMINAL_HUES["red"] - math.copysign(5.0, beside)
    return _theme(name, {
        "background": _quiet(roles["surface"]), "surface": _quiet(roles["surface_container"]),
        "surface_variant": _quiet(roles["surface_container_high"]), "foreground": roles["on_surface"],
        "foreground_muted": roles["on_surface_variant"], "border": _quiet(roles["outline_variant"]),
        "selection_bg": roles["secondary_container"], "accent": roles["primary"], "support": roles["secondary"],
    }, terminal, 1.0, (roles["surface_container_highest"], roles["on_surface_variant"], roles["outline"], roles["on_surface"]))


def matugen(seed: str) -> dict | None:
    """matugen's dark roles for a seed color, or None without matugen or when it fails."""
    exe = shutil.which("matugen")
    if not exe:
        return None
    try:
        res = subprocess.run([exe, "color", "hex", seed, "-t", SCHEME, "-m", "dark", "--json", "hex", "--dry-run"],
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


def theme_for(picture: str, name: str = "Chameleon") -> dict | None:
    """The theme made from `picture`, or None (no picture, one that can't be read, or no matugen)."""
    key = _key(picture)
    if not key:
        return None
    try:
        with open(CACHE, encoding="utf-8") as f:
            cached = json.load(f)
        if cached.get("key") == key:
            return cached.get("theme")
    except (OSError, ValueError, AttributeError):
        pass
    px = pixels(picture)
    if not px:
        return None      # it couldn't be read: try again next time, don't remember it
    hue = lead(px)
    if hue is None:
        theme = black_and_white(px, name)
    else:
        roles = matugen(color(0.6, 0.1, hue))      # only its hue matters: the scheme sets the rest
        if not roles:
            return None  # matugen is missing or failed: the same
        theme = from_matugen(roles, name)
    try:
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        tmp = f"{CACHE}.{os.getpid()}.tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"key": key, "theme": theme}, f)
        os.replace(tmp, CACHE)
    except OSError:
        pass
    return theme
