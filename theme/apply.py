#!/usr/bin/env python3
"""
Theme engine for Iro Shell.
Architecture: Curated Theme Palettes (UI, terminal, GTK, Neovim, btop, Starship, Fastfetch,
and optional wallpaper tinting to the theme, grade.py).
Generates runtime configurations into ~/.cache/theme/ without touching the git repo.
"""

import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys

import folder_icons
import grade
import niri_animations

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text, load_json_object, locked  # noqa: E402

THEME_JSON = os.path.join(os.path.dirname(os.path.realpath(__file__)), "colors.json")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
DEFAULT_WALLPAPER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "default-wallpaper.png")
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


FOCUS_BORDERS = ("lit", "accent", "soft", "neutral", "spread", "plain")
FOCUS_BORDER_DEFAULT = "plain"
BANNER_INDEXES = range(88, 96)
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


def _speed(val) -> float:
    num = float(val)
    if not math.isfinite(num) or num < 0:
        raise ValueError(val)
    return num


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
        "radius_mode": lambda v: _one_of(v, ("shared", "concentric")),
        "anim_speed": _speed,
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
        help="Curated theme palette to apply (default: tokyo-dark)",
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
        "--radius-mode",
        choices=["shared", "concentric"],
        help="Radius relation between container and windows: 'shared' (1:1) or 'concentric' (outer = inner + gap)",
    )
    parser.add_argument(
        "--anim-speed",
        type=float,
        help="Global animation speed multiplier: 0.0 (off), 0.6 (fast), 1.0 (normal), 1.4 (smooth)",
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
    parser.add_argument(
        "--no-reload",
        action="store_true",
        help="Do not send reload signals to running apps",
    )
    args = parser.parse_args()

    os.makedirs(CACHE_DIR, exist_ok=True)
    gtk_css = os.path.join(CACHE_DIR, "gtk-4.css")
    # The lock serializes read-modify-write of state.json and generated files; reloads run outside it.
    with locked(STATE_JSON):
        before = _read(gtk_css)
        result = apply_locked(args, data, themes)
        if result is not None and _read(gtk_css) != before:
            reload_gtk(result[1])
    if result is not None and not args.no_reload:
        anim_speed, _, fade_picture = result
        reload_apps(anim_speed, fade_picture)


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
    for gkey, val in (("color-scheme", scheme), ("gtk-theme", gtk_theme)):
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
        for key in ("theme", "theme_wallpaper", "theme_wallpaper_strength", "anim_speed", "anim_style",
                    "folder_icons", "frame_shadow", "window_shadow", "focus_border", "border_width",
                    "blur", "grain", "window_opacity"):
            if key in saved:
                active[key] = saved[key]
        for key in ("border_radius", "radius_mode"):
            if key in saved:
                geometry[key] = saved[key]
        if "wallpaper" in saved and os.path.exists(saved["wallpaper"]):
            active["wallpaper"] = saved["wallpaper"]

    if args.list:
        cur = active.get("theme", default_theme)
        t = themes.get(cur, {})
        print("=== Theme Engine Status ===")
        print(f"Active Theme:    {cur} ({t.get('name', cur)})")
        print(f"Theme Wallpaper: {active.get('theme_wallpaper', False)}")
        print(f"Border Radius:   {geometry.get('border_radius', 16)}px (mode: {geometry.get('radius_mode', 'shared')})")
        print(f"Animation Speed: {active.get('anim_speed', 1.0)}x")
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

    if args.radius_mode:
        geometry["radius_mode"] = args.radius_mode

    if args.anim_speed is not None:
        if not math.isfinite(args.anim_speed) or args.anim_speed < 0:
            print("Error: Animation speed multiplier must be a non-negative number.", file=sys.stderr)
            sys.exit(1)
        active["anim_speed"] = round(float(args.anim_speed), 2)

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
        import wallpaper as wp_engine
        wp_path = os.path.abspath(os.path.expanduser(args.wallpaper))
        if os.path.exists(wp_path):
            active["wallpaper"] = wp_path
            wallpaper_changed = True
        else:
            print(f"Error: Wallpaper file not found: {args.wallpaper}", file=sys.stderr)
            sys.exit(1)

    # 3. Save active runtime state into ~/.cache/theme/state.json (NEVER touches git-tracked colors.json)
    state = load_json_object(STATE_JSON)
    for obsolete in ("base", "accent", "auto_accent", "auto_look", "color", "support", "chassis_opacity"):
        state.pop(obsolete, None)
    state.update({
        "theme": current_theme_key,
        "theme_wallpaper": theme_wp,
        "theme_wallpaper_strength": theme_wp_strength,
        "border_radius": geometry.get("border_radius", 16),
        "radius_mode": geometry.get("radius_mode", "shared"),
        "anim_speed": active.get("anim_speed", 1.0),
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
                strength=theme_wp_strength, fade=False,
            )

    # 5. Extract curated theme palette. A dynamic theme (Material You) is made from the wallpaper,
    # and keeps its catalog colors (Iro's) when it can't be: a picture without color, no matugen.
    theme = themes[current_theme_key]
    if theme.get("dynamic"):
        import material
        theme = material.theme_for(active.get("wallpaper") or DEFAULT_WALLPAPER, theme.get("name", "")) or theme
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
    radius_mode = geometry.get("radius_mode", "shared")
    outer_pad = geometry.get("outer_padding", 14)
    side_width = geometry.get("sidebar_width", 50)
    gaps = geometry.get("gaps", 16)

    window_radius = geometry.get("window_radius", base_radius)
    if "container_radius" in geometry:
        container_radius = geometry["container_radius"]
    elif radius_mode == "concentric":
        pad = geometry.get("concentric_padding", gaps)
        container_radius = window_radius + pad
    else:
        container_radius = window_radius

    window_opacity = active.get("window_opacity", WINDOW_OPACITY_DEFAULT)

    # 1. Alacritty (TOML)
    alacritty_toml = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Theme: {theme.get('name')} ({current_theme_key})

[window]
opacity = {window_opacity}

[colors.primary]
background = "{theme['background']}"
foreground = "{theme['foreground']}"

[colors.cursor]
text = "{cursor_text}"
cursor = "{accent}"

[colors.selection]
text = "{selection_text}"
background = "{theme['selection_bg']}"

[colors.normal]
black = "{ansi_norm['black']}"
red = "{ansi_norm['red']}"
green = "{ansi_norm['green']}"
yellow = "{ansi_norm['yellow']}"
blue = "{ansi_norm['blue']}"
magenta = "{ansi_norm['magenta']}"
cyan = "{ansi_norm['cyan']}"
white = "{ansi_norm['white']}"

[colors.bright]
black = "{ansi_bright['black']}"
red = "{ansi_bright['red']}"
green = "{ansi_bright['green']}"
yellow = "{ansi_bright['yellow']}"
blue = "{ansi_bright['blue']}"
magenta = "{ansi_bright['magenta']}"
cyan = "{ansi_bright['cyan']}"
white = "{ansi_bright['white']}"
""" + "".join(f'''
[[colors.indexed_colors]]
index = {index}
color = "{color}"
''' for index, color in zip(BANNER_INDEXES, gradient(accent, support_color, len(BANNER_INDEXES)), strict=True))
    atomic_write_text(os.path.join(CACHE_DIR, "alacritty.toml"), alacritty_toml)

    # 2. Niri (KDL)
    anim_speed = active.get("anim_speed", 1.0)
    anim_kdl_block = niri_animations.block(active.get("anim_style", niri_animations.DEFAULT), anim_speed, accent)

    niri_kdl = f"""// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
// Theme: {theme.get('name')} | Radius: {window_radius}px | Anim Speed: {anim_speed}x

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
    geometry-corner-radius {window_radius}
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
        "theme_name": theme.get("name"),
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
        "radius_mode": radius_mode,
        "window_radius": window_radius,
        "container_radius": container_radius,
        "outer_padding": outer_pad,
        "sidebar_width": side_width,
        "anim_speed": active.get("anim_speed", 1.0),
        "anim_style": active.get("anim_style", niri_animations.DEFAULT),
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
        "gaps": gaps,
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

    # 7. btop (chosen in btop.conf as color_theme = "iro")
    btop_file = os.path.join(CACHE_DIR, "btop.theme")
    atomic_write_text(btop_file, btop_theme(theme, accent, support_color))
    link_btop_theme(btop_file)

    print(f"Applied theme: '{current_theme_key}' ({theme.get('name')}), Accent='{accent}', Radius={window_radius}px (container={container_radius}px) -> {CACHE_DIR}")
    return anim_speed, is_light, fade_picture


def reload_apps(anim_speed, fade_picture: str = ""):
    # btop reads its config and theme again on SIGUSR2
    try:
        subprocess.run(["pkill", "-USR2", "-x", "-u", str(os.getuid()), "btop"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass

    # QuickShell reload & wallpaper fade
    try:
        subprocess.run(["qs", "ipc", "call", "theme", "reload"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
    except Exception:
        pass

    try:
        subprocess.run(["qs", "ipc", "call", "motion", "setSpeed", str(anim_speed)],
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

    # Alacritty live reload
    try:
        for conf_path in [
            os.path.expanduser("~/.config/alacritty/alacritty.toml"),
            os.path.expanduser("~/dotfiles/alacritty/.config/alacritty/alacritty.toml"),
        ]:
            if os.path.exists(conf_path):
                os.utime(conf_path, None)
    except Exception:
        pass

    try:
        alacritty_bin = shutil.which("alacritty") or "/usr/bin/alacritty"
        subprocess.run([alacritty_bin, "msg", "config", "-r"],
                       check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
    except Exception:
        pass


if __name__ == "__main__":
    main()
