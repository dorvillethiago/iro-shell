"""Wallpaper tinting as a color grade: a 3D lookup table (.cube) made from a theme, applied by ffmpeg.

Each color keeps its lightness, so the picture keeps its shape, and turns toward the theme's own
hues (its background's tint, its accent, its support color), pulled by each the closer it is, with
a small pull to stay; strength turns hues, it never cross-fades two pictures, so colors don't go
muddy halfway. Shadows lean to the background's tint, highlights to the accent. A theme whose own
colors are muted takes color out with it (Noir to grey); a `neutral` theme (Iro) leaves the
picture's hues alone, and when nothing would change, there is no grade at all.
"""

import hashlib
import json
import math

VERSION = 1        # in each cube's name: a change to the grade remakes the cached pictures
SIZE = 33          # points per side of the lookup table


def oklab(hex_code: str) -> tuple[float, float, float]:
    h = hex_code.lstrip("#")
    r, g, b = ((c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
               for c in (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))
    return _lab(r, g, b)


def _lab(r: float, g: float, b: float) -> tuple[float, float, float]:
    lc, mc, sc = (x ** (1 / 3) for x in (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
                                         0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
                                         0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b))
    return (0.2104542553 * lc + 0.7936177850 * mc - 0.0040720468 * sc,
            1.9779984951 * lc - 2.4285922050 * mc + 0.4505937099 * sc,
            0.0259040371 * lc + 0.7827717662 * mc - 0.8086757660 * sc)


def _rgb(L: float, a: float, b: float) -> tuple[float, float, float]:
    """OKLab to gamma-encoded sRGB, each 0..1 (clipped)."""
    lc, mc, sc = ((L + 0.3963377774 * a + 0.2158037573 * b) ** 3, (L - 0.1055613458 * a - 0.0638541728 * b) ** 3,
                  (L - 0.0894841775 * a - 1.2914855480 * b) ** 3)
    rgb = (4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
           -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
           -0.0041960771 * lc - 0.7034186147 * mc + 1.7076152996 * sc)
    return tuple(12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055 for c in (max(0.0, min(1.0, c)) for c in rgb))


def from_oklab(L: float, a: float, b: float) -> str:
    return "#" + "".join(f"{round(c * 255):02x}" for c in _rgb(L, a, b))


def _lch(hex_code: str) -> tuple[float, float, float]:
    L, a, b = oklab(hex_code)
    return L, math.hypot(a, b), math.atan2(b, a)


def plan(theme: dict) -> dict:
    """What the grade does for a theme: the hues it turns toward, how much color it keeps."""
    _, bg_c, bg_h = _lch(theme["background"])
    _, ac_c, ac_h = _lch(theme["accent"])
    _, su_c, su_h = _lch(theme["support"])
    neutral = bool(theme.get("neutral"))
    hues = [] if neutral else ([(bg_h, 1.0)] if bg_c > 0.006 else []) + \
        [(h, w) for h, c, w in ((ac_h, ac_c, 0.8), (su_h, su_c, 0.5)) if c > 0.03]
    normal = (theme.get("ansi") or {}).get("normal") or {}
    chroma = sorted(_lch(c)[1] for c in [theme["accent"], theme["support"], *normal.values()])
    keep = min(1.0, max(0.3, chroma[len(chroma) // 2] / 0.10))
    return {"hues": hues, "keep": keep, "bg": (bg_c, bg_h), "accent": (ac_c, ac_h), "neutral": neutral}


def changes(theme: dict) -> bool:
    """False when the grade would leave every picture as it is (a neutral, colorful theme)."""
    p = plan(theme)
    return bool(p["hues"]) or p["keep"] < 0.999 or (not p["neutral"] and p["bg"][0] > 0.006)


def signature(theme: dict) -> str:
    """Short and stable for a theme's colors and this grade's version, for cache names."""
    keys = ("background", "foreground", "accent", "support", "neutral", "ansi")
    blob = json.dumps({k: theme.get(k) for k in keys}, sort_keys=True) + f"/v{VERSION}"
    return hashlib.sha256(blob.encode()).hexdigest()[:8]


def _shift(p: dict, s: float, L: float, a: float, b: float) -> tuple[float, float, float]:
    """One color through the grade `p` at strength `s`, in OKLab; lightness is kept."""
    C, h = math.hypot(a, b), math.atan2(b, a)
    if C > 1e-4 and p["hues"]:
        num, den = 0.0, 0.15          # a small pull to stay put
        for hue, weight in p["hues"]:
            d = math.remainder(hue - h, math.tau)
            w = weight * math.exp(-(d / math.radians(70)) ** 2)
            num += w * d
            den += w
        h += num / den * s
    C *= 1 + (p["keep"] - 1) * s
    a2, b2 = C * math.cos(h), C * math.sin(h)
    if not p["neutral"]:
        bg_c, bg_h = p["bg"]
        ac_c, ac_h = p["accent"]
        ws = s * (1 - L) ** 2 * 0.06 * min(1.0, bg_c / 0.02)     # shadows lean to the background's tint
        wh = s * L ** 2 * 0.03 * (1.0 if ac_c > 0.03 else 0.0)   # highlights to the accent's
        a2 += ws * math.cos(bg_h) + wh * math.cos(ac_h)
        b2 += ws * math.sin(bg_h) + wh * math.sin(ac_h)
    return L, a2, b2


def graded(theme: dict, strength: float, hex_code: str) -> str:
    """One color as the grade would turn it (for tests and previews)."""
    return from_oklab(*_shift(plan(theme), max(0.0, min(1.0, strength)), *oklab(hex_code)))


def cube(theme: dict, strength: float) -> str:
    """The .cube text for a theme at `strength` (0..1)."""
    p = plan(theme)
    s = max(0.0, min(1.0, strength))
    rows = []
    for bi in range(SIZE):
        for gi in range(SIZE):
            for ri in range(SIZE):
                rgb = ((i / (SIZE - 1)) for i in (ri, gi, bi))
                L, a, b = _lab(*((c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4) for c in rgb))
                rows.append(" ".join(f"{c:.5f}" for c in _rgb(*_shift(p, s, L, a, b))))
    return f"LUT_3D_SIZE {SIZE}\n" + "\n".join(rows) + "\n"
