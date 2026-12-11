"""How much of the accent's color the desktop takes on.

Colors are measured in HCT, Material's color space: hue and chroma (colorfulness) from CAM16,
tone from L* (lightness as the eye sees it). A tone looks equally light whatever the hue,
which HSL can't promise, so a base can take on a hue and keep its lightness.

Steps of `color` (for no color at all, the accent itself is gray: #e0e0e0, which tints nothing):
  accent: the base's grays and the accent (the default, as Iro has always been).
  soft:   the base takes on a little of the accent's hue.
  rich:   more of it, and a faint accent is made as colorful as the rest.

support() gives the support color, beside the accent (see SUPPORTS).

`components/ThemePalette.qml` repeats this for the previews in Settings; tests keep the two alike.
"""

import math

STEPS = ("accent", "soft", "rich")
DEFAULT = "accent"
GRAY_ACCENT = "#e0e0e0"

# Chroma for each step: (surfaces, text, muted text and borders)
TINTS = {"soft": (3, 1.5, 4), "rich": (6, 3, 8)}
# Below this chroma an accent has no hue worth spreading (a gray accent tints nothing).
MIN_CHROMA = 4
# rich: the accent's chroma at least this, at this tone (Material's dark primary)
RICH_CHROMA = 36
RICH_TONE = 80

# The support color, beside the accent (the media player takes it). Modes of `support`:
#   off:       the accent again.
#   neighbor:  the accent's hue turned a little, as colorful and as light.
#   quiet:     the accent's own hue, much less colorful (as Material makes its secondary).
#   wallpaper: the wallpaper's strongest hue well away from the accent, lifted so it isn't
#              muddy; quiet when the picture has none.
SUPPORTS = ("off", "neighbor", "quiet", "wallpaper")
SUPPORT_DEFAULT = "off"
NEIGHBOR_TURN = 40
QUIET_CHROMA, QUIET_TONE = 0.45, 75          # times the accent's chroma, and a tone
WALLPAPER_GAP = 60                           # degrees from the accent's hue, at least
WALLPAPER_LEAST = 0.3                        # chroma of that hue over the whole picture, at least
WALLPAPER_CHROMA, WALLPAPER_TONE = 40, 75    # at least

_M16 = ((0.401288, 0.650173, -0.051461), (-0.250268, 1.204414, 0.045854), (-0.002079, 0.048952, 0.953127))
_M16_INV = ((1.8620678, -1.0112547, 0.14918678), (0.38752654, 0.62144744, -0.00897398),
            (-0.01584150, -0.03412294, 1.0499644))
_TO_XYZ = ((0.41233895, 0.35762064, 0.18051042), (0.2126, 0.7152, 0.0722), (0.01932141, 0.11916382, 0.95034478))
_TO_RGB = ((3.2413774792388685, -1.5376652402851851, -0.49885366846268053),
           (-0.9691452513005321, 1.8758853451067872, 0.04156585616912061),
           (0.05562093689691305, -0.20395524564742123, 1.0571799111220335))
_WHITE = (95.047, 100.0, 108.883)


def _mul(m, v):
    return [m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2] for i in range(3)]


def _y_from_tone(tone):
    ft = (tone + 16) / 116
    return 100 * (ft ** 3 if ft ** 3 > 216 / 24389 else (116 * ft - 16) / (24389 / 27))


def _tone_from_y(y):
    t = y / 100
    f = t ** (1 / 3) if t > 216 / 24389 else (24389 / 27 * t + 16) / 116
    return 116 * f - 16


def _linear(c):
    n = c / 255
    return 100 * (n / 12.92 if n <= 0.040449936 else ((n + 0.055) / 1.055) ** 2.4)


def _byte(linear):
    n = max(0.0, min(100.0, linear)) / 100
    v = n * 12.92 if n <= 0.0031308 else 1.055 * n ** (1 / 2.4) - 0.055
    return max(0, min(255, round(v * 255)))


# Material's default viewing conditions: average surround, a mid-gray background.
_LA = 200 / math.pi * _y_from_tone(50) / 100
_C = 0.69
_D = max(0.0, min(1.0, 1 - (1 / 3.6) * math.exp((-_LA - 42) / 92)))
_RGB_W = _mul(_M16, _WHITE)
_RGB_D = [_D * (100 / w) + 1 - _D for w in _RGB_W]
_K = 1 / (5 * _LA + 1)
_FL = _K ** 4 * _LA + 0.1 * (1 - _K ** 4) ** 2 * (5 * _LA) ** (1 / 3)
_N = _y_from_tone(50) / 100
_Z = 1.48 + math.sqrt(_N)
_NBB = 0.725 / _N ** 0.2
_AF = [(_FL * _RGB_D[i] * _RGB_W[i] / 100) ** 0.42 for i in range(3)]
_AW = (2 * 400 * _AF[0] / (_AF[0] + 27.13) + 400 * _AF[1] / (_AF[1] + 27.13)
       + 0.05 * 400 * _AF[2] / (_AF[2] + 27.13)) * _NBB


def hct(color: str) -> tuple[float, float, float]:
    """Hue (degrees), chroma and tone of a #rrggbb color."""
    xyz = _mul(_TO_XYZ, [_linear(int(color[i:i + 2], 16)) for i in (1, 3, 5)])
    rgb = _mul(_M16, xyz)
    a_ = []
    for i in range(3):
        d = _RGB_D[i] * rgb[i]
        f = (_FL * abs(d) / 100) ** 0.42
        a_.append(math.copysign(1, d) * 400 * f / (f + 27.13))
    a = (11 * a_[0] - 12 * a_[1] + a_[2]) / 11
    b = (a_[0] + a_[1] - 2 * a_[2]) / 9
    u = (20 * a_[0] + 20 * a_[1] + 21 * a_[2]) / 20
    p2 = (40 * a_[0] + 20 * a_[1] + a_[2]) / 20
    hue = math.degrees(math.atan2(b, a)) % 360
    j = 100 * (p2 * _NBB / _AW) ** (_C * _Z)
    e = 0.25 * (math.cos(math.radians(hue + 360 if hue < 20.14 else hue) + 2) + 3.8)
    t = (50000 / 13 * e * _NBB) * math.hypot(a, b) / (u + 0.305)
    chroma = t ** 0.9 * (1.64 - 0.29 ** _N) ** 0.73 * math.sqrt(j / 100)
    return hue, chroma, _tone_from_y(xyz[1])


def _xyz(j, chroma, hue):
    alpha = 0.0 if chroma == 0 or j == 0 else chroma / math.sqrt(j / 100)
    t = (alpha / (1.64 - 0.29 ** _N) ** 0.73) ** (1 / 0.9)
    h = math.radians(hue)
    e = 0.25 * (math.cos(h + 2) + 3.8)
    p1 = e * (50000 / 13) * _NBB
    p2 = _AW * (j / 100) ** (1 / _C / _Z) / _NBB
    sin, cos = math.sin(h), math.cos(h)
    g = 23 * (p2 + 0.305) * t / (23 * p1 + 11 * t * cos + 108 * t * sin)
    a, b = g * cos, g * sin
    a_ = ((460 * p2 + 451 * a + 288 * b) / 1403, (460 * p2 - 891 * a - 261 * b) / 1403,
          (460 * p2 - 220 * a - 6300 * b) / 1403)
    rgb = []
    for i in range(3):
        base = max(0.0, 27.13 * abs(a_[i]) / (400 - abs(a_[i])))
        rgb.append(math.copysign(1, a_[i]) * (100 / _FL) * base ** (1 / 0.42) / _RGB_D[i])
    return _mul(_M16_INV, rgb)


def _linear_rgb(hue, chroma, tone):
    """Linear sRGB of the color with this hue and chroma whose Y gives the tone."""
    y = _y_from_tone(tone)
    lo, hi = 0.0, 100.0
    for _ in range(40):
        mid = (lo + hi) / 2
        if _xyz(mid, chroma, hue)[1] < y:
            lo = mid
        else:
            hi = mid
    return _mul(_TO_RGB, _xyz((lo + hi) / 2, chroma, hue))


def _in_gamut(rgb):
    return all(-0.01 <= c <= 100.01 for c in rgb)


def from_hct(hue: float, chroma: float, tone: float) -> str:
    """#rrggbb with this hue and tone, and this chroma or as much of it as sRGB can show."""
    if chroma < 0.5 or tone <= 0.01 or tone >= 99.99:
        v = _byte(_y_from_tone(tone))
        return f"#{v:02x}{v:02x}{v:02x}"
    rgb = _linear_rgb(hue, chroma, tone)
    if not _in_gamut(rgb):
        lo, hi = 0.0, chroma
        for _ in range(25):
            mid = (lo + hi) / 2
            if _in_gamut(_linear_rgb(hue, mid, tone)):
                lo = mid
            else:
                hi = mid
        rgb = _linear_rgb(hue, lo, tone)
    return "#" + "".join(f"{_byte(c):02x}" for c in rgb)


def tint(color: str, hue: float, amount: float) -> str:
    """`color` moved `amount` of chroma toward `hue`, at its own tone.

    Added to the color's own chroma, not put in its place: grays already have a little
    (white is hue 209, chroma 2.9), so a small chroma set on its own could turn the color
    away from the hue rather than toward it.
    """
    h0, c0, tone = hct(color)
    a = c0 * math.cos(math.radians(h0)) + amount * math.cos(math.radians(hue))
    b = c0 * math.sin(math.radians(h0)) + amount * math.sin(math.radians(hue))
    return from_hct(math.degrees(math.atan2(b, a)) % 360, math.hypot(a, b), tone)


# Which chroma of a step each color of a base takes; the rest are surfaces.
_TEXT = ("foreground",)
_LINES = ("foreground_muted", "border")
_COLORS = ("background", "surface", "surface_variant", "border", "foreground", "foreground_muted", "selection_bg")


def apply(base: dict, accent: str, step: str) -> tuple[dict, str]:
    """The base and the accent as `step` shows them. The base keeps its keys and its tones."""
    hue, chroma, _ = hct(accent)
    if step not in TINTS or chroma < MIN_CHROMA:
        return dict(base), accent
    surfaces, text, lines = TINTS[step]
    out = dict(base)
    for key in _COLORS:
        if key in base:
            amount = text if key in _TEXT else lines if key in _LINES else surfaces
            out[key] = tint(base[key], hue, amount)
    if step == "rich":
        accent = from_hct(hue, max(chroma, RICH_CHROMA), RICH_TONE)
    return out, accent


def hue_gap(a: float, b: float) -> float:
    d = abs(a - b) % 360
    return min(d, 360 - d)


def gradient(a: str, b: str, steps: int) -> list[str]:
    """`steps` colors from `a` to `b` in HCT: the hue turns the short way round, so the middle
    stays as colorful as the ends instead of graying as a mix in RGB does."""
    (ha, ca, ta), (hb, cb, tb) = hct(a), hct(b)
    turn = (hb - ha + 180) % 360 - 180
    out = []
    for i in range(steps):
        t = i / (steps - 1) if steps > 1 else 0
        out.append(from_hct((ha + turn * t) % 360, ca + (cb - ca) * t, ta + (tb - ta) * t))
    return out


def support(accent: str, mode: str, hues=None) -> str:
    """The support color for `mode`. hues: the wallpaper's chroma in each slice of hue (look.measure())."""
    hue, chroma, tone = hct(accent)
    if mode not in SUPPORTS[1:] or chroma < MIN_CHROMA:
        return accent
    if mode == "neighbor":
        return from_hct((hue + NEIGHBOR_TURN) % 360, chroma, tone)
    if mode == "wallpaper" and hues:
        width = 360 / len(hues)
        far = [(v, (i + 0.5) * width) for i, v in enumerate(hues) if hue_gap((i + 0.5) * width, hue) >= WALLPAPER_GAP]
        amount, far_hue = max(far, default=(0, 0))
        if amount >= WALLPAPER_LEAST:
            return from_hct(far_hue, max(chroma, WALLPAPER_CHROMA), max(tone, WALLPAPER_TONE))
    return from_hct(hue, chroma * QUIET_CHROMA, QUIET_TONE)

