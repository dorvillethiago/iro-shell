#!/usr/bin/env python3
"""
Theme engine for Iro Shell.
Architecture: Curated Theme Palettes (UI, terminal, GTK, Neovim, btop, Starship, Fastfetch,
and optional wallpaper tinting to the theme, grade.py).
Generates runtime configurations into ~/.cache/theme/ without touching the git repo.
"""

import argparse
import contextlib
import errno
import json
import os
import re
import shutil
import stat
import subprocess
import sys

import color_names
import folder_icons
import grade
import niri_animations

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text, load_json_object, locked  # noqa: E402

THEME_JSON = os.path.join(os.path.dirname(os.path.realpath(__file__)), "colors.json")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
DEFAULT_WALLPAPER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "wallpapers", "night-clouds.jpg")
BTOP_THEME_LINK = os.path.expanduser("~/.config/btop/themes/iro.theme")


def contrast(a: str, b: str) -> float:
    """WCAG contrast ratio between two colors."""
    def lum(c: str) -> float:
        h = normalize_hex(c)
        r, g, b_ = ((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4)
                    for x in (int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)))
        return 0.2126 * r + 0.7152 * g + 0.0722 * b_
    la, lb = lum(a), lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def status_color(ansi: dict, name: str, background: str, fallback: str) -> str:
    """The theme's own terminal color for a status (green, yellow, blue), the normal one if it
    stands out from the shell's background (3:1), else the bright one."""
    for part in ("normal", "bright"):
        c = (ansi.get(part) or {}).get(name)
        if isinstance(c, str) and contrast(c, background) >= 3.0:
            return normalize_hex(c)
    return normalize_hex((ansi.get("bright") or {}).get(name) or fallback)


def get_contrast_text(hex_code: str) -> str:
    """Calculates whether text on the given background should be dark or light."""
    clean = hex_code.lstrip("#")
    if len(clean) == 3:
        clean = "".join(c * 2 for c in clean)
    try:
        r = int(clean[0:2], 16)
        g = int(clean[2:4], 16)
        b = int(clean[4:6], 16)
        luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        return "#111111" if luminance > 0.5 else "#ffffff"
    except Exception:
        return "#ffffff"


def normalize_hex(val: str) -> str:
    """Ensures hex has leading # and is 6 lowercase characters."""
    val = val.strip()
    if not val.startswith("#"):
        val = "#" + val
    if not re.match(r"^#[0-9a-fA-F]{6}$", val):
        if re.match(r"^#[0-9a-fA-F]{3}$", val):
            val = "#" + "".join(c * 2 for c in val[1:])
        else:
            raise ValueError(f"Invalid hex color: {val}")
    return val.lower()


def mix(a: str, b: str, t: float) -> str:
    """The color a fraction `t` of the way from `a` to `b`."""
    ca, cb = (normalize_hex(c) for c in (a, b))
    return "#" + "".join(
        f"{round(int(ca[i:i + 2], 16) + (int(cb[i:i + 2], 16) - int(ca[i:i + 2], 16)) * t):02x}" for i in (1, 3, 5)
    )


# How light the shell's own surfaces may be on a dark theme (OKLab). The shell draws its cards on a
# black frame: a theme's own, lighter depth there reads as a glare. The theme keeps its tint. The
# border is the card's limit plus the usual step to its rim; niri's window borders take it too,
# as windows sit on the wallpaper, not on the theme's background.
SHELL_SURFACE_MAX = {"background": 0.15, "surface": 0.19, "surface_variant": 0.23, "border": 0.32}


def _oklab(hex_code: str) -> tuple[float, float, float]:
    return grade.oklab(normalize_hex(hex_code))


_from_oklab = grade.from_oklab


def shell_surface(hex_code: str, key: str) -> str:
    """The color no lighter than SHELL_SURFACE_MAX[key], its tint (hue, strength) scaled with it."""
    L, a, b = _oklab(hex_code)
    most = SHELL_SURFACE_MAX[key]
    if L <= most:
        return normalize_hex(hex_code)
    f = most / L
    return _from_oklab(most, a * f, b * f)


def gradient(a: str, b: str, steps: int) -> list[str]:
    """`steps` colors blended smoothly from `a` to `b`."""
    return [mix(a, b, i / (steps - 1) if steps > 1 else 0.0) for i in range(steps)]


FOCUS_LIGHT_GRAY = "#a8a8a8"


def focus_light(accent: str) -> str:
    """The top color of the focused window's border."""
    return mix(accent, FOCUS_LIGHT_GRAY, 0.5)


CURSOR_DARK = "Windows-11-Cursors-Concept-Dark"
CURSOR_LIGHT = "Windows-11-Cursors-Concept-Light"
CURSOR_SIZE = 24
FOCUS_BORDERS = ("lit", "accent", "soft", "neutral", "spread", "plain")
FOCUS_BORDER_DEFAULT = "plain"
BANNER_INDEXES = range(88, 96)
# The theme's surfaces, for terminal apps that want them (Yazi): the 16 colors have none, and on a
# light theme their black is dark
SURFACE_INDEXES = {96: "background", 97: "surface_variant", 98: "border"}
BORDER_WIDTHS = (0, 1, 2, 3)   # 0: no borders at all
BORDER_WIDTH_DEFAULT = 1


def border_block(style: str, width: int, accent: str, theme: dict, urgent: str) -> str:
    """niri's layout border section for a focus style and a width."""
    if width == 0:
        return "border {\n        off\n    }"
    rest = theme["border"] if theme.get("light") else shell_surface(theme["border"], "border")
    if style == "accent":
        color, grad = accent, None
    elif style == "soft":
        color, grad = focus_light(accent), None
    elif style == "neutral":
        color, grad = theme["foreground_muted"], None
    elif style == "plain":
        color, grad = rest, None
    elif style == "spread":
        color = accent
        far = mix(rest, theme["foreground_muted"], 0.5)
        grad = f'from="{accent}" to="{far}" angle=135 relative-to="workspace-view"'
    else:
        color = focus_light(accent)
        grad = f'from="{color}" to="{rest}" angle=180'
    lines = ["on", f"width {width}", f'active-color "{color}"', f'inactive-color "{rest}"']
    if grad:
        lines.append(f"active-gradient {grad}")
    lines.append(f'urgent-color "{urgent}"')
    return "border {\n" + "".join(f"        {line}\n" for line in lines) + "    }"


def btop_theme(theme: dict, accent: str, support: str = "") -> str:
    """btop colors: CPU/temp/proc take accent, memory/network take support."""
    support = support or accent
    line = mix(theme["border"], theme["foreground_muted"], 0.35)
    colors = {
        "main_bg": "",  # the terminal's own, so btop stays see-through
        "main_fg": theme["foreground"],
        "title": theme["foreground"],
        "hi_fg": accent,
        "selected_bg": theme["selection_bg"],
        "selected_fg": theme["foreground"],
        "inactive_fg": theme["foreground_muted"],
        "graph_text": theme["foreground_muted"],
        "meter_bg": theme["surface_variant"],
        "proc_misc": accent,
        **{box: line for box in ("cpu_box", "mem_box", "net_box", "proc_box", "div_line")},
    }

    def ramp(color, start):
        return (mix(theme["background"], color, start), color, mix(color, theme["foreground"], 0.6))

    for graphs, color, start in ((("cpu", "temp", "process"), accent, 0.75),
                                 (("free", "cached", "available", "used", "download", "upload"), support, 0.45)):
        for graph in graphs:
            for part, shade in zip(("start", "mid", "end"), ramp(color, start), strict=True):
                colors[f"{graph}_{part}"] = shade
    lines = "".join(f'theme[{k}]="{v}"\n' for k, v in colors.items())
    return f"# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY\n{lines}"


def link_btop_theme(target: str):
    """Lets btop find the theme as "iro". A file or link of the user's own there is left alone."""
    if os.path.lexists(BTOP_THEME_LINK):
        return
    try:
        os.makedirs(os.path.dirname(BTOP_THEME_LINK), exist_ok=True)
        os.symlink(target, BTOP_THEME_LINK)
    except OSError as e:
        print(f"Warning: btop can't see the theme: {e}", file=sys.stderr)


def _one_of(val, allowed):
    if val not in allowed:
        raise ValueError(val)
    return val


def _pixels(val) -> int:
    if isinstance(val, bool) or not isinstance(val, (int, float)) or val < 0 or val != int(val):
        raise ValueError(val)
    return int(val)


def _text(val) -> str:
    if not isinstance(val, str):
        raise ValueError(val)
    return val


# Shadow strengths, for the island/dialogs (drawn by the shell) and the windows (drawn by niri).
SHADOWS = ("off", "faint", "soft", "deep")

# niri's shadow for each strength: softness, spread, offset down, darkness (alpha byte).
WINDOW_SHADOWS = {"faint": (20, 0, 4, 0x59), "soft": (32, 2, 6, 0x80), "deep": (48, 4, 10, 0xB3)}


def window_shadow_block(strength: str) -> str:
    """niri's layout shadow section for a strength; off when unknown."""
    if strength not in WINDOW_SHADOWS:
        return "shadow {\n        off\n    }"
    softness, spread, down, alpha = WINDOW_SHADOWS[strength]
    return (f"shadow {{\n        on\n        softness {softness}\n        spread {spread}\n"
            f"        offset x=0 y={down}\n        color \"#000000{alpha:02x}\"\n    }}")


BLUR_NIRI = 50
BLUR_DEFAULT = 50


def blur_params(strength: int) -> tuple[int, float] | None:
    """niri's passes and offset for a strength; None when blur is off."""
    if strength <= 0:
        return None
    reach = 24 * strength / BLUR_NIRI
    passes = 1
    while reach / 2 ** passes > 4.0:
        passes += 1
    return passes, round(reach / 2 ** passes, 1)


GRAIN_DEFAULT = 50
WINDOW_OPACITY_DEFAULT = 0.95
WALLPAPER_STRENGTH_DEFAULT = 50


def blur_block(strength: int, grain: int = GRAIN_DEFAULT) -> str:
    """niri's blur section for a strength and a grain."""
    params = blur_params(strength)
    if params is None:
        return "blur {\n    off\n}"
    return f"blur {{\n    passes {params[0]}\n    offset {params[1]}\n    noise {grain / 1000:g}\n}}"


def _blur(val) -> int:
    if isinstance(val, bool) or not isinstance(val, (int, float)) or not 0 <= val <= 100 or val != int(val):
        raise ValueError(val)
    return int(val)


def _wallpaper_strength(val) -> int:
    if isinstance(val, bool) or not isinstance(val, (int, float)) or not 10 <= val <= 100 or val != int(val):
        raise ValueError(val)
    return int(val)


def _window_opacity(val) -> float:
    if isinstance(val, bool) or not isinstance(val, (int, float)) or not 0.5 <= val <= 1.0:
        raise ValueError(val)
    return round(float(val), 2)


# Themes taken out of the catalog as near-copies of another, and the one that took their place:
# a saved choice of one moves there instead of to the default.
RETIRED_THEMES = {
    "material": "tokyo-dark",
    "material-you": "chameleon",
    "tokyo-moon": "tokyo-dark",
    "tokyo-storm": "tokyo-dark",
    "arcdark": "oceanic-next",
    "atomdark": "onedark",
    "sunset-saffron": "sunset-aurant",
    "sunset-tangerine": "sunset-aurant",
}


def valid_state(saved: dict, themes: dict) -> dict:
    """Drops any bad or obsolete value in state.json so a damaged or older file can't break the theme."""
    checks = {
        "theme": lambda v: _one_of(RETIRED_THEMES.get(v, v) if isinstance(v, str) else v, themes),
        "theme_wallpaper": lambda v: _one_of(v, (True, False)) if isinstance(v, bool) else _one_of(v, ()),
        "theme_wallpaper_strength": _wallpaper_strength,
        "folder_icons": lambda v: _one_of(v, folder_icons.STYLES),
        "frame_shadow": lambda v: _one_of(v, SHADOWS),
        "window_shadow": lambda v: _one_of(v, SHADOWS),
        "focus_border": lambda v: _one_of(v, FOCUS_BORDERS),
        "border_width": lambda v: _one_of(v, BORDER_WIDTHS) if not isinstance(v, bool) else _one_of(v, ()),
        "blur": _blur,
        "grain": _blur,
        "window_opacity": _window_opacity,
        "border_radius": _pixels,
        "anim_style": lambda v: _one_of(v, niri_animations.STYLES),
        "wallpaper": _text,
    }
    good = {}
    for key, check in checks.items():
        if key not in saved:
            continue
        try:
            good[key] = check(saved[key])
        except (AttributeError, TypeError, ValueError, OverflowError):
            print(f"Warning: ignoring invalid {key} in state.json: {saved[key]!r}", file=sys.stderr)
    return good


def main():
    if not os.path.exists(THEME_JSON):
        print(f"Error: Theme catalog not found at {THEME_JSON}", file=sys.stderr)
        sys.exit(1)

    with open(THEME_JSON, "r", encoding="utf-8") as f:
        data = json.load(f)

    themes = data.get("themes", {})

    parser = argparse.ArgumentParser(description="Iro Shell theme engine: curated themes")
    parser.add_argument(
        "--theme",
        choices=sorted(themes.keys()),
        help="Curated theme palette to apply (default: iro)",
    )
    parser.add_argument(
        "--theme-wallpaper",
        choices=["on", "off"],
        help="Tint the active wallpaper to match the active theme (default: off)",
    )
    parser.add_argument(
        "--theme-wallpaper-strength",
        type=int,
        help="How strongly the wallpaper is tinted, 10 to 100 percent (default: 50)",
    )
    parser.add_argument(
        "--radius",
        type=int,
        help="Base border radius in pixels (default: 16)",
    )
    parser.add_argument(
        "--anim-style",
        choices=niri_animations.STYLES,
        help="How windows move and open in niri: grow (default), slide, ink or bounce",
    )
    parser.add_argument(
        "--folder-icons",
        choices=folder_icons.STYLES,
        help="Folder icon color: neutral, muted (default), accent or original (Papirus blue)",
    )
    parser.add_argument(
        "--frame-shadow",
        choices=SHADOWS,
        help="Shadow under the island and dialogs: off (default), faint, soft or deep",
    )
    parser.add_argument(
        "--window-shadow",
        choices=SHADOWS,
        help="Shadow under windows in niri: off (default), faint, soft or deep",
    )
    parser.add_argument(
        "--blur",
        type=int,
        help="How strongly what is behind see-through windows is blurred, 0 (off) to 100 (default: 50)",
    )
    parser.add_argument(
        "--focus-border",
        choices=FOCUS_BORDERS,
        help="How the focused window's border is drawn (default: plain)",
    )
    parser.add_argument(
        "--border-width",
        type=int,
        choices=BORDER_WIDTHS,
        help="How wide the window borders are, in pixels; 0 turns them off (default: 1)",
    )
    parser.add_argument(
        "--grain",
        type=int,
        help="How much grain is added to the blur, 0 (none) to 100 (default: 50)",
    )
    parser.add_argument(
        "--window-opacity",
        type=float,
        help="See-through windows' opacity, 0.5 to 1.0 (default: 0.95)",
    )
    parser.add_argument(
        "--wallpaper",
        type=str,
        help="Set active wallpaper path (tinted to the theme when theme_wallpaper is on)",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        help="List available curated themes and current active settings",
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Reset all runtime overrides back to colors.json template defaults",
    )
    args = parser.parse_args()

    os.makedirs(CACHE_DIR, exist_ok=True)
    gtk_css = os.path.join(CACHE_DIR, "gtk-4.css")
    # The lock serializes read-modify-write of state.json and generated files; reloads run outside it.
    with locked(STATE_JSON):
        before = _read(gtk_css)
        result = apply_locked(args, data, themes)
        if result is not None and _read(gtk_css) != before:
            reload_gtk(result[0])   # is_light
    if result is not None:
        _, fade_picture = result
        reload_apps(fade_picture)


def _read(path) -> str | None:
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return None


def reload_gtk(is_light: bool = False):
    """Makes running GTK 4 apps read their colors again and matches dark/light color-scheme."""
    if not os.environ.get("WAYLAND_DISPLAY"):
        return
    scheme = "prefer-light" if is_light else "prefer-dark"
    gtk_theme = "adw-gtk3" if is_light else "adw-gtk3-dark"
    cursor_theme = CURSOR_LIGHT if is_light else CURSOR_DARK
    for gkey, val in (("color-scheme", scheme), ("gtk-theme", gtk_theme), ("cursor-theme", cursor_theme)):
        try:
            subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", gkey, val],
                           check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
        except (OSError, subprocess.TimeoutExpired):
            pass
    key = ["org.gnome.desktop.a11y.interface", "high-contrast"]
    try:
        now = subprocess.run(["gsettings", "get", *key], capture_output=True, text=True, timeout=5).stdout.strip()
        if now not in ("true", "false"):
            return
        other = "false" if now == "true" else "true"
        subprocess.run(["sh", "-c", 'gsettings set "$1" "$2" "$3"; sleep 0.1; gsettings set "$1" "$2" "$4"', "sh", *key, other, now],
                       start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        pass


def apply_locked(args, data, themes):
    default_theme = data.get("default", {}).get("theme", "iro")
    active = data.get("default", {}).copy()
    geometry = data.get("geometry", {}).copy()

    # 1. Load runtime state overrides if they exist (unless --reset)
    if args.reset:
        if os.path.exists(STATE_JSON):
            os.remove(STATE_JSON)
        print("Reset runtime theme overrides to colors.json defaults.")
    elif os.path.exists(STATE_JSON):
        saved = valid_state(load_json_object(STATE_JSON), themes)
        for key in ("theme", "theme_wallpaper", "theme_wallpaper_strength", "anim_style",
                    "folder_icons", "frame_shadow", "window_shadow", "focus_border", "border_width",
                    "blur", "grain", "window_opacity"):
            if key in saved:
                active[key] = saved[key]
        if "border_radius" in saved:
            geometry["border_radius"] = saved["border_radius"]
        if "wallpaper" in saved and os.path.exists(saved["wallpaper"]):
            active["wallpaper"] = saved["wallpaper"]

    if args.list:
        cur = active.get("theme", default_theme)
        t = themes.get(cur, {})
        print("=== Theme Engine Status ===")
        print(f"Active Theme:    {cur} ({t.get('name', cur)})")
        print(f"Theme Wallpaper: {active.get('theme_wallpaper', False)}")
        print(f"Border Radius:   {geometry.get('border_radius', 16)}px")
        print(f"Animation Style: {active.get('anim_style', niri_animations.DEFAULT)}")
        print("\nAvailable Curated Themes:")
        for k, v in themes.items():
            kind = "light" if v.get("light") else "dark"
            print(f"  • {k:18} - {v.get('name'):18} ({kind}, bg: {v.get('background')}, accent: {v.get('accent')})")
        return None

    # 2. Update active settings if flags provided
    prev_theme = active.get("theme", default_theme)
    prev_theme_wp = bool(active.get("theme_wallpaper", False))
    prev_theme_wp_strength = int(active.get("theme_wallpaper_strength", WALLPAPER_STRENGTH_DEFAULT))

    if args.theme:
        active["theme"] = args.theme

    if args.theme_wallpaper:
        active["theme_wallpaper"] = args.theme_wallpaper == "on"

    if args.theme_wallpaper_strength is not None:
        if not 10 <= args.theme_wallpaper_strength <= 100:
            print("Error: Wallpaper tint strength must be between 10 and 100.", file=sys.stderr)
            sys.exit(1)
        active["theme_wallpaper_strength"] = args.theme_wallpaper_strength

    if args.folder_icons:
        active["folder_icons"] = args.folder_icons

    if args.frame_shadow:
        active["frame_shadow"] = args.frame_shadow

    if args.window_shadow:
        active["window_shadow"] = args.window_shadow

    if args.focus_border:
        active["focus_border"] = args.focus_border

    if args.border_width is not None:
        active["border_width"] = args.border_width

    if args.blur is not None:
        if not 0 <= args.blur <= 100:
            print("Error: Blur must be between 0 and 100.", file=sys.stderr)
            sys.exit(1)
        active["blur"] = args.blur

    if args.grain is not None:
        if not 0 <= args.grain <= 100:
            print("Error: Grain must be between 0 and 100.", file=sys.stderr)
            sys.exit(1)
        active["grain"] = args.grain

    if args.window_opacity is not None:
        if not 0.5 <= args.window_opacity <= 1.0:
            print("Error: Window opacity must be between 0.5 and 1.0.", file=sys.stderr)
            sys.exit(1)
        active["window_opacity"] = round(args.window_opacity, 2)

    if args.radius is not None:
        if args.radius < 0:
            print("Error: Radius must be non-negative.", file=sys.stderr)
            sys.exit(1)
        geometry["border_radius"] = args.radius

    if args.anim_style:
        active["anim_style"] = args.anim_style

    current_theme_key = active.get("theme", default_theme)
    if current_theme_key not in themes:
        current_theme_key = default_theme if default_theme in themes else next(iter(themes))
    active["theme"] = current_theme_key
    theme_wp = bool(active.get("theme_wallpaper", False))
    theme_wp_strength = int(active.get("theme_wallpaper_strength", WALLPAPER_STRENGTH_DEFAULT))

    wallpaper_changed = False
    if args.wallpaper:
        wp_path = os.path.abspath(os.path.expanduser(args.wallpaper))
        if os.path.exists(wp_path):
            active["wallpaper"] = wp_path
            wallpaper_changed = True
        else:
            print(f"Error: Wallpaper file not found: {args.wallpaper}", file=sys.stderr)
            sys.exit(1)

    # 3. Save active runtime state into ~/.cache/theme/state.json (NEVER touches git-tracked colors.json)
    state = load_json_object(STATE_JSON)
    for obsolete in ("base", "accent", "auto_accent", "auto_look", "color", "support",
                     "chassis_opacity", "anim_speed", "radius_mode"):
        state.pop(obsolete, None)
    state.update({
        "theme": current_theme_key,
        "theme_wallpaper": theme_wp,
        "theme_wallpaper_strength": theme_wp_strength,
        "border_radius": geometry.get("border_radius", 16),
        "anim_style": active.get("anim_style", niri_animations.DEFAULT),
        "folder_icons": active.get("folder_icons", "muted"),
        "frame_shadow": active.get("frame_shadow", "off"),
        "window_shadow": active.get("window_shadow", "off"),
        "focus_border": active.get("focus_border", FOCUS_BORDER_DEFAULT),
        "border_width": active.get("border_width", BORDER_WIDTH_DEFAULT),
        "blur": active.get("blur", BLUR_DEFAULT),
        "grain": active.get("grain", GRAIN_DEFAULT),
        "window_opacity": active.get("window_opacity", WINDOW_OPACITY_DEFAULT),
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
    })
    os.makedirs(CACHE_DIR, exist_ok=True)
    atomic_write_text(STATE_JSON, json.dumps(state, indent=2) + "\n")

    # 4. If wallpaper, theme, or theme_wallpaper changed, update themed wallpaper & overview backdrop
    fade_picture = ""
    theme_or_wp_changed = (
        args.reset
        or wallpaper_changed
        or args.theme is not None
        or args.theme_wallpaper is not None
        or args.theme_wallpaper_strength is not None
        or current_theme_key != prev_theme
        or theme_wp != prev_theme_wp
        or theme_wp_strength != prev_theme_wp_strength
    )
    if wallpaper_changed:
        import wallpaper as wp_engine
        if not wp_engine.set_wallpaper(active["wallpaper"], follow_theme=False):
            sys.exit(1)
    elif theme_or_wp_changed:
        import wallpaper as wp_engine
        wp_path = active.get("wallpaper") or wp_engine.get_active_wallpaper()
        if wp_path and os.path.isfile(wp_path):
            fade_picture = wp_engine.reapply_for_theme(
                wp_path, theme_id=current_theme_key, enabled=theme_wp,
                strength=theme_wp_strength,
            )

    # 5. Extract curated theme palette. A dynamic theme (Chameleon) is made from the wallpaper,
    # and keeps its catalog colors (Iro's) when it can't be: a picture that can't be read, no matugen.
    theme = themes[current_theme_key]
    if theme.get("dynamic"):
        import chameleon
        theme = chameleon.theme_for(active.get("wallpaper") or DEFAULT_WALLPAPER, theme.get("name", "")) or theme
    is_light = bool(theme.get("light", False))
    accent = normalize_hex(theme["accent"])
    support_color = normalize_hex(theme.get("support", accent))
    cursor_text = get_contrast_text(accent)
    selection_text = get_contrast_text(theme["selection_bg"])
    ansi = theme.get("ansi", {})
    ansi_norm = ansi.get("normal", {})
    ansi_bright = ansi.get("bright", {})

    # Geometry calculations
    base_radius = geometry.get("border_radius", 16)
    outer_pad = geometry.get("outer_padding", 14)
    window_opacity = active.get("window_opacity", WINDOW_OPACITY_DEFAULT)

    # 1. kitty
    ansi_names = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
    terminal_colors = [*(ansi_norm[n] for n in ansi_names), *(ansi_bright[n] for n in ansi_names)]
    kitty_colors = [*enumerate(terminal_colors),
                    *zip(BANNER_INDEXES, gradient(accent, support_color, len(BANNER_INDEXES)), strict=True),
                    *((index, theme[name]) for index, name in SURFACE_INDEXES.items())]
    kitty_conf = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Theme: {theme.get('name')} ({current_theme_key})

background_opacity {window_opacity}

background {theme['background']}
foreground {theme['foreground']}
cursor {accent}
cursor_text_color {cursor_text}
selection_background {theme['selection_bg']}
selection_foreground {selection_text}
url_color {accent}

# Tabs and splits
active_border_color {accent}
inactive_border_color {theme['border']}
tab_bar_background {theme['background']}
active_tab_background {theme['selection_bg']}
active_tab_foreground {selection_text}
inactive_tab_background {theme['background']}
inactive_tab_foreground {ansi_bright['black']}

""" + "".join(f"color{index} {color}\n" for index, color in kitty_colors)
    atomic_write_text(os.path.join(CACHE_DIR, "kitty.conf"), kitty_conf)

    # 2. Niri (KDL)
    anim_kdl_block = niri_animations.block(active.get("anim_style", niri_animations.DEFAULT), accent)
    cursor_theme = CURSOR_LIGHT if is_light else CURSOR_DARK

    niri_kdl = f"""// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
// Theme: {theme.get('name')} | Radius: {base_radius}px

cursor {{
    xcursor-theme "{cursor_theme}"
    xcursor-size {CURSOR_SIZE}
}}

layout {{
    focus-ring {{
        off
        width 1
        active-color "{accent}"
        inactive-color "{theme['border']}"
    }}

    {border_block(active.get("focus_border", FOCUS_BORDER_DEFAULT), active.get("border_width", BORDER_WIDTH_DEFAULT),
                  accent, theme, ansi_norm['red'])}

    {window_shadow_block(active.get("window_shadow", "off"))}
}}

window-rule {{
    geometry-corner-radius {base_radius}
    clip-to-geometry true
}}

{blur_block(active.get("blur", BLUR_DEFAULT), active.get("grain", GRAIN_DEFAULT))}

{anim_kdl_block}
"""
    atomic_write_text(os.path.join(CACHE_DIR, "niri.kdl"), niri_kdl)

    # 3. GTK 4 and libadwaita
    surfaces = {
        "window": theme["background"], "view": theme["background"], "headerbar": theme["background"],
        "sidebar": theme["surface"], "secondary-sidebar": theme["surface"], "dialog": theme["surface"],
        "popover": theme["surface"], "card": theme["surface_variant"],
    }
    gtk_vars = [f"--{name}-bg-color: {color};" for name, color in surfaces.items()]
    gtk_vars += [f"--{name}-fg-color: {theme['foreground']};" for name in surfaces]
    gtk_vars += [f"--{name}-backdrop-color: {surfaces[name]};" for name in ("headerbar", "sidebar", "secondary-sidebar")]
    gtk_vars += [f"--accent-bg-color: {accent};", f"--accent-color: {accent};", f"--accent-fg-color: {cursor_text};",
                 f"--sidebar-border-color: {theme['border']};"]
    gtk_vars += [f"--{name}-color: transparent;" for name in ("headerbar-shade", "headerbar-darker-shade", "sidebar-shade")]
    clear = [f"--{name}-color: transparent;" for name in (
        "view-bg", "headerbar-bg", "headerbar-backdrop", "sidebar-bg", "sidebar-backdrop", "sidebar-border")]
    solid = [f"--{name}-bg-color: {surfaces[name]};" for name in ("view", "headerbar", "sidebar")]

    def css_block(selector, lines):
        return selector + " {\n" + "".join(f"  {line}\n" for line in lines) + "}\n"

    gtk_css = (
        f"/* Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY\n   Theme: {theme.get('name')} ({current_theme_key}) */\n\n"
        + css_block(":root", gtk_vars)
        + css_block("window, popover", ['font-family: "Geist";'])
        + css_block("window.view", clear + [f"background-color: alpha({theme['background']}, {window_opacity});"])
        + css_block("window.view dialog, window.view popover, window.view .floating-bar", solid)
    )
    atomic_write_text(os.path.join(CACHE_DIR, "gtk-4.css"), gtk_css)

    try:
        folder_icons.apply(active.get("folder_icons", "muted"), theme, accent)
    except OSError as e:
        print(f"Warning: the folder icons could not be changed: {e}", file=sys.stderr)

    # 4. Starship Prompt (TOML)
    starship_toml = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Theme: {theme.get('name')} ({current_theme_key})

add_newline = false

format = \"\"\"
$directory$git_branch$git_status$character\"\"\"

[character]
success_symbol = "[→](bold {accent}) "
error_symbol = "[→](bold {ansi_norm['red']}) "

[directory]
truncation_length = 3
truncate_to_repo = true
style = "bold {theme['foreground']}"
read_only = " 󰌾"

[git_branch]
symbol = " "
style = "bold {support_color}"
format = "[$symbol$branch]($style) "

[git_status]
style = "bold {ansi_norm['yellow']}"
format = "[$all_status$ahead_behind]($style)"
"""
    atomic_write_text(os.path.join(CACHE_DIR, "starship.toml"), starship_toml)

    # 5. QuickShell & Neovim Universal Theme (JSON)
    shell_bg = theme["background"] if is_light else shell_surface(theme["background"], "background")
    theme_json_data = {
        "theme": current_theme_key,
        "light": is_light,
        "theme_wallpaper": theme_wp,
        "theme_wallpaper_strength": theme_wp_strength,
        # The shell's cards stay at one depth on its black frame; apps keep the theme's own
        "background": theme["background"] if is_light else shell_surface(theme["background"], "background"),
        "surface": theme["surface"] if is_light else shell_surface(theme["surface"], "surface"),
        "surface_variant": theme["surface_variant"] if is_light else shell_surface(theme["surface_variant"], "surface_variant"),
        "foreground": theme["foreground"],
        "foreground_muted": theme["foreground_muted"],
        "border": theme["border"] if is_light else shell_surface(theme["border"], "border"),
        "selection_bg": theme["selection_bg"],
        "accent": accent,
        "accent_text": cursor_text,
        "support_color": support_color,
        "urgent": ansi_norm.get("red", "#e06c75"),
        # Status, in the theme's own terminal colors: done, needs a look, worth knowing
        "success": status_color(ansi, "green", shell_bg, "#70c080"),
        "warning": status_color(ansi, "yellow", shell_bg, "#e5c07b"),
        "info": status_color(ansi, "blue", shell_bg, "#61afef"),
        "ansi": ansi,
        "folder_icons": active.get("folder_icons", "muted"),
        "frame_shadow": active.get("frame_shadow", "off"),
        "window_shadow": active.get("window_shadow", "off"),
        "focus_border": active.get("focus_border", FOCUS_BORDER_DEFAULT),
        "border_width": active.get("border_width", BORDER_WIDTH_DEFAULT),
        "blur": active.get("blur", BLUR_DEFAULT),
        "grain": active.get("grain", GRAIN_DEFAULT),
        "window_opacity": window_opacity,
        "border_radius": base_radius,
        "container_radius": base_radius,
        "outer_padding": outer_pad,
        "anim_style": active.get("anim_style", niri_animations.DEFAULT),
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
    }
    atomic_write_text(os.path.join(CACHE_DIR, "theme.json"), json.dumps(theme_json_data, indent=2) + "\n")

    # 6. Fastfetch (JSONC)
    banner = "{result}"
    banner_colors = f" --indexes {BANNER_INDEXES.start}-{BANNER_INDEXES.stop - 1}"
    fastfetch_data = {
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": {"type": "none"},
        "display": {
            "separator": "  ",
            "color": {
                "keys": "cyan",
                "title": "default",
                "output": "default",
                "separator": "light_black",
            }
        },
        "modules": [
            {"type": "command", "shell": "/bin/sh", "text": "ff-banner --line 1" + banner_colors, "key": " ", "format": banner},
            {"type": "command", "shell": "/bin/sh", "text": "ff-banner --line 2" + banner_colors, "key": " ", "format": banner},
            {"type": "break"},
            {"type": "custom", "format": "╭── {#keys}色{#separator} ──────────────────────────────────────╮"},
            {"type": "os", "key": "│  {#keys}  os    ", "format": "{name<31}│"},
            {"type": "wm", "key": "│  {#keys}  wm    ", "format": "{pretty-name<31}│"},
            {"type": "kernel", "key": "│  {#keys}  kernel", "format": "{release<31}│"},
            {"type": "command", "shell": "/bin/sh", "text": "uptime -p | sed -e 's/up //' -e 's/ hours\\?,/h/' -e 's/ minutes\\?/m/' -e 's/ days\\?,/d/'", "key": "│  {#keys}󰅐  uptime", "format": "{result<31}│"},
            {"type": "shell", "key": "│  {#keys}  shell ", "format": "{1<31}│"},
            {"type": "command", "shell": "/bin/sh", "text": "free -m | awk '/Mem:/ {printf \"%.2f GiB / %.2f GiB (%d%%)\", $3/1024, $2/1024, ($3/$2)*100}'", "key": "│  {#keys}  ram   ", "format": "{result<31}│"},
            {"type": "custom", "format": "├────────────────────────────────────────────┤"},
            {"type": "custom", "format": "│  {#keys}󰮯  palette  {#keys}● {#31}● {#32}● {#33}● {#34}● {#35}● {#36}● {#37}●               │"},
            {"type": "custom", "format": "╰────────────────────────────────────────────╯"},
        ]
    }
    fastfetch_cache_file = os.path.join(CACHE_DIR, "fastfetch.jsonc")
    fastfetch_header = f"// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY\n// Theme: {theme.get('name')} ({current_theme_key})\n\n"
    atomic_write_text(fastfetch_cache_file, fastfetch_header + json.dumps(fastfetch_data, indent=2) + "\n")

    # 7. The color's name, for a new terminal: what it is called, then what it is the color of
    atomic_write_text(os.path.join(CACHE_DIR, "color-name"), "\n".join(color_names.nearest(accent)) + "\n")

    # 8. btop (chosen in btop.conf as color_theme = "iro")
    btop_file = os.path.join(CACHE_DIR, "btop.theme")
    atomic_write_text(btop_file, btop_theme(theme, accent, support_color))
    link_btop_theme(btop_file)

    # 9. tmux, for a tmux.conf that loads this: the slot kitty has the accent in, so it needs no reload
    atomic_write_text(os.path.join(CACHE_DIR, "tmux.conf"), f"set -g @accent {BANNER_INDEXES.start}\n")

    print(f"Applied theme: '{current_theme_key}' ({theme.get('name')}), Accent='{accent}', Radius={base_radius}px -> {CACHE_DIR}")
    return is_light, fade_picture


def tell_greetings():
    """A new terminal names the theme's color until its first command: the ones still showing it look again."""
    folder = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or os.devnull, "iro-greeting")
    try:
        pipes = [entry.path for entry in os.scandir(folder) if stat.S_ISFIFO(entry.stat(follow_symlinks=False).st_mode)]
    except OSError:
        return
    for pipe in pipes:
        try:
            fd = os.open(pipe, os.O_WRONLY | os.O_NONBLOCK)
        except OSError as e:
            if e.errno == errno.ENXIO:  # its terminal was killed
                with contextlib.suppress(OSError):
                    os.unlink(pipe)
            continue
        with contextlib.suppress(OSError):
            os.write(fd, b"x")
        os.close(fd)


def reload_apps(fade_picture: str = ""):
    # btop reads its config and theme again on SIGUSR2
    try:
        subprocess.run(["pkill", "-USR2", "-x", "-u", str(os.getuid()), "btop"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

    # kitty reads its config again on SIGUSR1; by itself it only watches kitty.conf, not what that includes
    try:
        subprocess.run(["pkill", "-USR1", "-x", "-u", str(os.getuid()), "kitty"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

    tell_greetings()

    # QuickShell reload & wallpaper fade
    try:
        subprocess.run(["qs", "ipc", "call", "theme", "reload"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
    except Exception:
        pass

    if fade_picture and os.path.isfile(fade_picture):
        try:
            import wallpaper as wp_engine
            if not wp_engine._fade_to(fade_picture) and wp_engine._swaybg_pid():
                wp_engine.show_wallpaper(fade_picture, pre_resolved=True)
        except Exception:
            pass

    # Niri live reload
    try:
        niri_conf = os.path.expanduser("~/.config/niri/config.kdl")
        if os.path.exists(niri_conf):
            os.utime(niri_conf, None)
    except Exception:
        pass

    try:
        niri_bin = shutil.which("niri") or "/usr/sbin/niri"
        subprocess.run([niri_bin, "msg", "action", "load-config-file"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
    except Exception:
        pass


if __name__ == "__main__":
    main()
