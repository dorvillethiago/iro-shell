"""The look a wallpaper suggests: how dark the desktop is, and how much of the accent's color it takes on.

Darkness follows the picture's edges, where the desktop's frame meets it:
  a dark edge gets OLED, a mid one Charcoal, a light one Gray. Gray has a faint cool cast,
  so with an accent far from that hue a light edge gets Charcoal instead.

The color step follows two measures of the picture:
  strength:      how much vivid color near the accent's hue, over the whole picture,
                 so a few colored lights on a black picture count for little;
  concentration: how much the picture's colors share one hue, so a picture of every color,
                 which a tinted frame would clash with, doesn't get one.
Both high gives rich, both moderate gives soft, else accent; a gray accent gives none.

Tuned by eye on 78 wallpapers sampled at 96x40.
"""

import math
import statistics

import palette

WIDTH, HEIGHT = 96, 40
EDGE = 3                      # pixels of the outer ring that count as the edge
OLED_BELOW, CHARCOAL_BELOW = 12, 30   # edge tone
FAR_FROM_GRAY = 90            # degrees of hue
COLORED_CHROMA = 8            # a pixel with less chroma counts as gray
NEAR_ACCENT = 30              # degrees of hue
RICH = (0.8, 6)               # (concentration, strength) at least
SOFT = (0.5, 2.5)


def hue_gap(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def suggest(raw: bytes, accent: str, gray_background: str, width: int = WIDTH, height: int = HEIGHT):
    """Returns (base, step) for an RGB sample of width x height, or None if it is too short."""
    if not raw or len(raw) < width * height * 3:
        return None
    seen = {}
    hcts = []
    for i in range(0, width * height * 3, 3):
        key = raw[i:i + 3]
        if key not in seen:
            seen[key] = palette.hct("#%02x%02x%02x" % tuple(key))
        hcts.append(seen[key])

    edge = statistics.median(hcts[y * width + x][2] for y in range(height) for x in range(width)
                             if x < EDGE or x >= width - EDGE or y < EDGE or y >= height - EDGE)
    hue, chroma, _ = palette.hct(accent)
    gray = chroma < palette.MIN_CHROMA

    if edge < OLED_BELOW:
        base = "oled"
    elif edge < CHARCOAL_BELOW:
        base = "minimal"
    elif not gray and hue_gap(hue, palette.hct(gray_background)[0]) > FAR_FROM_GRAY:
        base = "minimal"
    else:
        base = "grayish"

    if gray:
        return base, "none"
    colored = [(h, c) for h, c, t in hcts if c >= COLORED_CHROMA and 8 < t < 95]
    total = sum(c for _, c in colored)
    if not total:
        return base, "accent"
    x = sum(c * math.cos(math.radians(h)) for h, c in colored) / total
    y = sum(c * math.sin(math.radians(h)) for h, c in colored) / total
    concentration = math.hypot(x, y)
    strength = sum(c for h, c in colored if hue_gap(h, hue) <= NEAR_ACCENT) / len(hcts)
    for step, (least_concentration, least_strength) in (("rich", RICH), ("soft", SOFT)):
        if concentration >= least_concentration and strength >= least_strength:
            return base, step
    return base, "accent"
