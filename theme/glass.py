"""How see-through windows are over the wallpaper: the terminal and Files.

A see-through window shows niri's blur of the wallpaper through it, which is what makes a dark
wallpaper's windows look like glass and not black, but whatever bright parts the blur has show
behind the text too. So a window is as see-through as its text allows: the brightest tenth of the
glass behind it may come through at most `CEILING` brighter than the window's own color. It is
never more solid than the theme's window opacity, nor more than `MAX_DROP` under it.

Brightness here is halfway between the usual luma and the strongest channel: a vivid blue or red
looks brighter than its luma says, and would show more than the luma allows for.
The launcher does the same (components/Glass.qml); the frame and the cards at its edges go by
the glass's middle value.
"""

import os

from fileio import load_json_object

# Tuned by eye on renders: a sunlit middle at 0.75 drowned dim text, 22/255 kept it readable
CEILING = 22 / 255
MAX_DROP = 0.2


def behind_windows(cache_dir: str):
    """How bright the glass is behind the windows, 0 to 1, or None if it isn't known: the
    brightness only its brightest tenth exceeds, inside the frame, so a sunlit middle counts.

    wallpaper.py saves it in the theme's cache each time it makes the glass (GLASS_LEVEL_JSON).
    """
    try:
        val = load_json_object(os.path.join(cache_dir, "wallpaper_glass.json")).get("behind")
    except OSError:
        return None
    if isinstance(val, (int, float)) and not isinstance(val, bool) and 0 <= val <= 1:
        return float(val)
    return None


def brightness(r: float, g: float, b: float) -> float:
    """Halfway between luma and the strongest channel, all 0 to 1 (see the module's docstring)."""
    return (0.2126 * r + 0.7152 * g + 0.0722 * b + max(r, g, b)) / 2


def _brightness(hex_color: str) -> float:
    h = hex_color.lstrip("#")
    return brightness(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))


def see_through(chosen: float, background: str, behind) -> float:
    """The opacity for a window of `background` whose theme opacity is `chosen`, over a glass
    whose brightest tenth behind the windows is `behind` (None: not known, so `chosen`).

    On dark themes, a brighter glass behind hurts text contrast; on light themes, a darker glass
    behind hurts text contrast.
    """
    if behind is None:
        return chosen
    bg = _brightness(background)
    diff = (bg - behind) if bg >= 0.5 else (behind - bg)
    allowed = 1 - CEILING / diff if diff > 0 else 0.0
    return round(min(chosen, max(chosen - MAX_DROP, allowed)), 2)
