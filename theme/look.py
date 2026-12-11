"""The look a wallpaper suggests: how dark the desktop is, and how much of the accent's color it takes on.

Darkness follows the picture's edges, where the desktop's frame meets it:
  a dark edge gets OLED, a mid one Charcoal, a light one Gray. Gray has a faint cool cast,
  so with an accent far from that hue a light edge gets Charcoal instead.

The color step follows two measures of the picture:
  strength:      how much vivid color near the accent's hue, over the whole picture,
                 so a few colored lights on a black picture count for little;
  concentration: how much the picture's colors share one hue, so a picture of every color,
                 which a tinted frame would clash with, doesn't get one.
Both high gives rich, both moderate gives soft, else accent; a gray accent, which tints nothing, gives accent.

measure() keeps what doesn't depend on the accent, so a picture is measured once and the
look for any accent follows from it: components/ThemePalette.qml repeats choose() for the
previews in Settings, and tests keep the two alike.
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
BINS = 36                     # hue slices of 10 degrees
NEAR_ACCENT = 30              # degrees from the accent's hue to a slice's middle
RICH = (0.8, 6)               # (concentration, strength) at least
SOFT = (0.5, 2.5)


def hue_gap(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def measure(raw: bytes, width: int = WIDTH, height: int = HEIGHT):
    """What an RGB sample of width x height says about the look, or None if it is too short.

    edge: the median tone of its outer ring; concentration: how far the colored pixels' hues
    agree (1 for one hue); hues: chroma in each 10-degree slice, summed over all pixels.
    """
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
    colored = [(h, c) for h, c, t in hcts if c >= COLORED_CHROMA and 8 < t < 95]
    total = sum(c for _, c in colored)
    hues = [0.0] * BINS
    for h, c in colored:
        hues[int(h // (360 / BINS)) % BINS] += c
    if total:
        x = sum(c * math.cos(math.radians(h)) for h, c in colored) / total
        y = sum(c * math.sin(math.radians(h)) for h, c in colored) / total
        concentration = math.hypot(x, y)
    else:
        concentration = 0.0
    return {"edge": round(edge, 1), "concentration": round(concentration, 3),
            "hues": [round(v / len(hcts), 2) for v in hues]}


def choose(measured: dict, accent: str, gray_background: str):
    """(base, step) for a measured picture and an accent."""
    hue, chroma, _ = palette.hct(accent)
    gray = chroma < palette.MIN_CHROMA
    edge = measured["edge"]
    if edge < OLED_BELOW:
        base = "oled"
    elif edge < CHARCOAL_BELOW:
        base = "minimal"
    elif not gray and hue_gap(hue, palette.hct(gray_background)[0]) > FAR_FROM_GRAY:
        base = "minimal"
    else:
        base = "grayish"

    if gray:
        return base, "accent"
    width = 360 / len(measured["hues"])
    strength = sum(v for i, v in enumerate(measured["hues"]) if hue_gap((i + 0.5) * width, hue) <= NEAR_ACCENT)
    for step, (least_concentration, least_strength) in (("rich", RICH), ("soft", SOFT)):
        if measured["concentration"] >= least_concentration and strength >= least_strength:
            return base, step
    return base, "accent"


def suggest(raw: bytes, accent: str, gray_background: str, width: int = WIDTH, height: int = HEIGHT):
    """Returns (base, step) for an RGB sample of width x height, or None if it is too short."""
    measured = measure(raw, width, height)
    return choose(measured, accent, gray_background) if measured else None
