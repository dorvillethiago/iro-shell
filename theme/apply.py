#!/usr/bin/env python3
"""
Theme engine for Iro Shell.
Architecture: Dark Base Variant + Dynamic Accent Color, and how much of its color the base takes on.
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
import look
import niri_animations
import palette
import vesktop
import webapps
import zen

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text, load_json_object, locked  # noqa: E402

THEME_JSON = os.path.expanduser("~/dotfiles/theme/colors.json")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
# Shipped fallback wallpaper (see make-default-wallpaper.sh)
DEFAULT_WALLPAPER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "default-wallpaper.png")



# btop only lists themes from its own folders, so the generated theme is linked into one.
BTOP_THEME_LINK = os.path.expanduser("~/.config/btop/themes/iro.theme")


def get_contrast_text(hex_code: str) -> str:
    """Calculates whether text on the given background should be black or white."""
    clean = hex_code.lstrip("#")
    if len(clean) == 3:
        clean = "".join(c * 2 for c in clean)
    try:
        r = int(clean[0:2], 16)
        g = int(clean[2:4], 16)
        b = int(clean[4:6], 16)
        # Relative luminance formula
        luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        return "#111111" if luminance > 0.5 else "#ffffff"
    except Exception:
        return "#ffffff"


def mix(a: str, b: str, t: float) -> str:
    """The color a fraction `t` of the way from `a` to `b`."""
    ca, cb = (normalize_hex(c) for c in (a, b))
    return "#" + "".join(
        f"{round(int(ca[i:i + 2], 16) + (int(cb[i:i + 2], 16) - int(ca[i:i + 2], 16)) * t):02x}" for i in (1, 3, 5)
    )


# The focused window's border is lit from the top: a muted accent (half accent, half this gray)
# fading down to the base's border color, which the other windows keep all around.
FOCUS_LIGHT_GRAY = "#a8a8a8"


def focus_light(accent: str) -> str:
    """The top color of the focused window's border."""
    return mix(accent, FOCUS_LIGHT_GRAY, 0.5)


# How the focused window's border is drawn; the others keep the base's border color all around.
# lit: the muted accent at the top fading down to the base's border, as light catching the top edge.
# accent / soft / neutral: one color all around: the accent, the muted accent, or the base's muted text gray.
# spread: one gradient laid over the whole screen, so each window's border shows its own slice of it.
# plain: no focus mark; every window keeps the base's border gray, as the launcher and the frame do.
FOCUS_BORDERS = ("lit", "accent", "soft", "neutral", "spread", "plain")
FOCUS_BORDER_DEFAULT = "plain"
# The fastfetch banner's gradient lives in these of the terminal's 256 colors, so a terminal
# already open recolors it when the theme changes (as it does the 16 ANSI colors). Dark reds and
# purples of the color cube: an app that asks for exactly these gets the gradient instead.
BANNER_INDEXES = range(88, 96)
BORDER_WIDTHS = (0, 1, 2, 3)   # 0: no borders at all
BORDER_WIDTH_DEFAULT = 1


def border_block(style: str, width: int, accent: str, base: dict, urgent: str) -> str:
    """niri's layout border section for a focus style and a width."""
    if width == 0:
        return "border {\n        off\n    }"
    rest = base["border"]
    if style == "accent":
        color, gradient = accent, None
    elif style == "soft":
        color, gradient = focus_light(accent), None
    elif style == "neutral":
        color, gradient = base["foreground_muted"], None
    elif style == "plain":
        color, gradient = rest, None
    elif style == "spread":
        color = accent
        far = mix(rest, base["foreground_muted"], 0.5)
        gradient = f'from="{accent}" to="{far}" angle=135 relative-to="workspace-view"'
    else:
        color = focus_light(accent)
        gradient = f'from="{color}" to="{rest}" angle=180'
    lines = ["on", f"width {width}", f'active-color "{color}"', f'inactive-color "{rest}"']
    if gradient:
        lines.append(f"active-gradient {gradient}")
    lines.append(f'urgent-color "{urgent}"')
    return "border {\n" + "".join(f"        {line}\n" for line in lines) + "    }"


def btop_theme(base: dict, accent: str, support: str = "") -> str:
    """btop colors: every graph and meter ramps from a dim color through it to near-white. The CPU,
    temperatures and processes take the accent, memory and network the support color (the accent
    when there is none), so each takes half."""
    support = support or accent
    line = mix(base["border"], base["foreground_muted"], 0.35)
    colors = {
        "main_bg": "",  # the terminal's own, so btop stays see-through
        "main_fg": base["foreground"],
        "title": base["foreground"],
        "hi_fg": accent,
        "selected_bg": base["selection_bg"],
        "selected_fg": base["foreground"],
        "inactive_fg": base["foreground_muted"],
        "graph_text": base["foreground_muted"],
        "meter_bg": base["surface_variant"],
        "proc_misc": accent,
        **{box: line for box in ("cpu_box", "mem_box", "net_box", "proc_box", "div_line")},
    }
    # One ramp for all: yellow and red for heat clashed with cold accents, and temperatures
    # sit two thirds up btop's scale, so the CPU box looked warm even when idle. The accent's
    # starts brighter: the process list colors its idle processes, names and numbers, by it.
    def ramp(color, start):
        return (mix(base["background"], color, start), color, mix(color, base["foreground"], 0.6))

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


def normalize_hex(val: str) -> str:
    """Ensures hex has leading # and is 6 characters."""
    val = val.strip()
    if not val.startswith("#"):
        val = "#" + val
    if not re.match(r"^#[0-9a-fA-F]{6}$", val):
        if re.match(r"^#[0-9a-fA-F]{3}$", val):
            val = "#" + "".join(c * 2 for c in val[1:])
        else:
            raise ValueError(f"Invalid hex color: {val}")
    return val.lower()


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


def _opacity(val) -> float:
    num = float(val)
    if not 0.0 <= num <= 1.0:
        raise ValueError(val)
    return num


def _text(val) -> str:
    if not isinstance(val, str):
        raise ValueError(val)
    return val


# Shadow strengths, for the frame (drawn by the shell) and the windows (drawn by niri).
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


# The blur behind see-through windows (niri's) and the shell's frame and cards (its glass,
# wallpaper.generate_glass, made to look the same), one strength for all, 0 to 100.
# 50 is niri's own default: 3 dual kawase passes with offset 3, a reach of 3 * 2^3 = 24.
# The reach grows with the strength; niri advises raising the offset first and adding a pass
# only when the offset gets big enough to show artifacts (past 4 here).
BLUR_NIRI = 50
# Iro ships stronger than niri: 4 passes with offset 2.4, a reach of 38.4.
BLUR_DEFAULT = 80


def blur_params(strength: int) -> tuple[int, float] | None:
    """niri's passes and offset for a strength; None when blur is off."""
    if strength <= 0:
        return None
    reach = 24 * strength / BLUR_NIRI
    passes = 1
    while reach / 2 ** passes > 4.0:
        passes += 1
    return passes, round(reach / 2 ** passes, 1)


# The grain niri adds to the blur, 0 to 100, as its noise from 0 to 0.1. 50 is 0.05, niri's window
# rules example: a visible grain that, with the default blur, reads as frosted glass. Its other
# example, 0.02, is about enough to hide the blur's banding.
GRAIN_DEFAULT = 50


def blur_block(strength: int, grain: int = GRAIN_DEFAULT) -> str:
    """niri's blur section for a strength and a grain."""
    params = blur_params(strength)
    if params is None:
        return "blur {\n    off\n}"
    return f"blur {{\n    passes {params[0]}\n    offset {params[1]}\n    noise {grain / 1000:g}\n}}"


def _blur(val) -> int:
    if isinstance(val, bool) or not isinstance(val, int) or not 0 <= val <= 100:
        raise ValueError(val)
    return val


# The background of the terminal and the Files window, which draw their own see-through background.
WINDOW_OPACITY_DEFAULT = 0.95


def _window_opacity(val) -> float:
    if isinstance(val, bool):
        raise ValueError(val)
    num = float(val)
    if not 0.5 <= num <= 1.0:
        raise ValueError(val)
    return round(num, 2)


def valid_state(saved: dict, bases: dict) -> dict:
    """Returns the usable saved overrides. Each bad value is skipped on its own."""
    checks = {
        "base": lambda v: _one_of(v, bases),
        "accent": normalize_hex,
        "auto_accent": bool,
        "auto_look": bool,
        "color": lambda v: _one_of(v, palette.STEPS),
        "support": lambda v: _one_of(v, palette.SUPPORTS),
        "folder_icons": lambda v: _one_of(v, folder_icons.STYLES),
        "frame_shadow": lambda v: _one_of(v, SHADOWS),
        "window_shadow": lambda v: _one_of(v, SHADOWS),
        "focus_border": lambda v: _one_of(v, FOCUS_BORDERS),
        "border_width": lambda v: _one_of(v, BORDER_WIDTHS) if not isinstance(v, bool) else _one_of(v, ()),
        "blur": _blur,
        "grain": _blur,
        "window_opacity": _window_opacity,
        "border_radius": _pixels,
        "internal_padding": _pixels,
        "radius_mode": lambda v: _one_of(v, ("shared", "concentric")),
        "chassis_opacity": _opacity,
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
    parser = argparse.ArgumentParser(
        description="Iro Shell theme engine: base and accent"
    )
    parser.add_argument(
        "--base",
        choices=["oled", "minimal", "grayish"],
        help="Dark base variant: oled (pure black), minimal (charcoal), grayish (slate)",
    )
    parser.add_argument(
        "--accent",
        type=str,
        help="Custom accent hex color (e.g. '#4ade80', '#e0e0e0', '#38bdf8')",
    )
    parser.add_argument(
        "--color",
        choices=palette.STEPS,
        help="How much of the accent's color the desktop takes on: "
             "accent (grays and the accent), soft or rich (the base takes on the accent's hue)",
    )
    parser.add_argument(
        "--support",
        choices=palette.SUPPORTS,
        help="The support color, beside the accent, for the media player: off (the accent), neighbor (its hue turned a "
             "little), quiet (its hue, less colorful) or wallpaper (the wallpaper's next color)",
    )
    parser.add_argument(
        "--auto-accent",
        choices=["on", "off", "toggle"],
        help="Enable or disable automatic accent color extraction from active wallpaper",
    )
    parser.add_argument(
        "--auto-look",
        choices=["on", "off"],
        help="Let the wallpaper choose the base and the color step (an explicit --base or --color turns it off)",
    )
    parser.add_argument(
        "--keep-auto-accent",
        action="store_true",
        help="Internal flag: preserve auto_accent state when applying an extracted accent color",
    )
    parser.add_argument(
        "--extract-accent",
        nargs="?",
        const="",
        default=None,
        metavar="PATH",
        help="Extract and apply dominant accent from active wallpaper or given path",
    )
    parser.add_argument(
        "--radius",
        type=int,
        help="Base border radius in pixels (default: 16)",
    )
    parser.add_argument(
        "--internal-padding",
        type=int,
        help="Internal content padding in pixels for popups, dialogs, toasts, launcher (default: 12)",
    )
    parser.add_argument(
        "--radius-mode",
        choices=["shared", "concentric"],
        help="Radius relation between container and windows: 'shared' (1:1) or 'concentric' (outer = inner + gap)",
    )
    parser.add_argument(
        "--opacity",
        type=float,
        help="Chassis opacity between 0.0 and 1.0 (default: 0.92)",
    )
    parser.add_argument(
        "--anim-speed",
        type=float,
        help="Animation speed multiplier: 0.0 (off), 0.6 (fast), 1.0 (normal), 1.4 (smooth)",
    )
    parser.add_argument(
        "--anim-style",
        choices=niri_animations.STYLES,
        help="How windows open, close and move: grow, slide, ink (with the accent) or bounce",
    )
    parser.add_argument(
        "--folder-icons",
        choices=folder_icons.STYLES,
        help="Folder icons in GTK apps: neutral (gray with accent symbols), muted (tinted with the accent), accent, or original (off)",
    )
    parser.add_argument(
        "--frame-shadow",
        choices=SHADOWS,
        help="A soft shadow from the desktop's frame onto the wallpaper: off, faint, soft or deep",
    )
    parser.add_argument(
        "--window-shadow",
        choices=SHADOWS,
        help="A soft shadow under windows: off, faint, soft or deep",
    )
    parser.add_argument(
        "--blur",
        type=int,
        help="How strongly what is behind see-through windows and the shell's frame and cards is blurred, 0 (off) to 100 (default: 80)",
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
        help="Background opacity of the terminal and the Files window, 0.5 to 1.0 (default: 0.95); not in Settings, "
             "and lower over a dark wallpaper (glass.py)",
    )
    parser.add_argument(
        "--wallpaper",
        type=str,
        help="Path to wallpaper file to set as active (mp4, webp, png, jpg)",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        help="List available base variants and current active settings",
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Reset active runtime overrides back to colors.json template defaults",
    )

    args = parser.parse_args()

    if not os.path.exists(THEME_JSON):
        print(f"Error: {THEME_JSON} not found", file=sys.stderr)
        sys.exit(1)

    os.makedirs(CACHE_DIR, exist_ok=True)

    # One writer at a time, so state.json and the files generated from it stay consistent.
    gtk_css = os.path.join(CACHE_DIR, "gtk-4.css")
    with locked(STATE_JSON):
        before = _read(gtk_css)
        anim_speed = write_theme(args)
        if _read(gtk_css) != before:
            reload_gtk()   # with the lock held: two flips at once could leave the setting wrong
    if anim_speed is not None:
        reload_apps(anim_speed)


def _read(path) -> str | None:
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return None


def reload_gtk():
    """Makes running GTK 4 apps read their colors again.

    They do that only when dark mode or high contrast changes, so high contrast is flipped
    and put back: unlike light mode, hardly any app shows it.
    """
    if not os.environ.get("WAYLAND_DISPLAY"):
        return
    key = ["org.gnome.desktop.a11y.interface", "high-contrast"]
    try:
        now = subprocess.run(["gsettings", "get", *key], capture_output=True, text=True, timeout=5).stdout.strip()
        if now not in ("true", "false"):
            return
        other = "false" if now == "true" else "true"
        # In its own session: Settings can end this script, and the setting still has to be put back.
        subprocess.run(["sh", "-c", 'gsettings set "$1" "$2" "$3"; sleep 0.1; gsettings set "$1" "$2" "$4"', "sh", *key, other, now],
                       start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        pass


def write_theme(args):
    """Applies `args` to the saved state and writes the theme files.

    Returns the animation speed to announce, or None if nothing was written (--list).
    """
    with open(THEME_JSON, "r") as f:
        data = json.load(f)

    bases = data.get("bases", {})
    ansi = data.get("ansi", {})

    # 1. Defaults loaded from git-tracked colors.json template
    active = dict(data.get("default", data.get("active", {})))
    geometry = dict(data.get("geometry", {}))

    # 2. Layer user's runtime overrides from ~/.cache/theme/state.json (keeps the git repo clean)
    if args.reset:
        if os.path.exists(STATE_JSON):
            os.remove(STATE_JSON)
        print("Reset runtime theme overrides to colors.json defaults.")
    else:
        saved = load_json_object(STATE_JSON)
        if saved.get("color") == "none":   # the step that showed a gray accent: now the accent is gray
            saved.update(color="accent", accent=palette.GRAY_ACCENT, auto_accent=False)
        saved = valid_state(saved, bases)
        for key in ("base", "accent", "auto_accent", "auto_look", "color", "support", "anim_speed", "anim_style", "folder_icons",
                    "frame_shadow", "window_shadow", "focus_border", "border_width", "blur", "grain",
                    "window_opacity"):
            if key in saved:
                active[key] = saved[key]
        for key in ("border_radius", "internal_padding", "radius_mode", "chassis_opacity"):
            if key in saved:
                geometry[key] = saved[key]
        if "wallpaper" in saved and os.path.exists(saved["wallpaper"]):
            active["wallpaper"] = saved["wallpaper"]

    if args.list:
        print("=== Theme Engine Status ===")
        print(f"Active Base:    {active.get('base')}")
        print(f"Active Accent:  {active.get('accent')} (auto_accent: {active.get('auto_accent', False)})")
        print(f"Color:          {active.get('color', palette.DEFAULT)} (auto_look: {active.get('auto_look', False)})")
        print(f"Border Radius:  {geometry.get('border_radius', 16)}px (mode: {geometry.get('radius_mode', 'shared')})")
        print(f"Internal Padding: {geometry.get('internal_padding', 12)}px")
        print(f"Chassis Opacity: {geometry.get('chassis_opacity', 0.92)}")
        print(f"Animation Speed: {active.get('anim_speed', 1.0)}x")
        print(f"Animation Style: {active.get('anim_style', niri_animations.DEFAULT)}")
        print("\nAvailable Dark Base Variants:")
        for k, v in bases.items():
            print(f"  • {k:8} - {v.get('name')} (bg: {v.get('background')})")
        return

    # 3. Update active settings if flags provided
    if args.base:
        if args.base not in bases:
            print(f"Error: Base '{args.base}' not found in bases catalog.", file=sys.stderr)
            sys.exit(1)
        active["base"] = args.base

    if args.accent:
        try:
            norm_accent = normalize_hex(args.accent)
            active["accent"] = norm_accent
            if not getattr(args, "keep_auto_accent", False) and not args.auto_accent:
                active["auto_accent"] = False
        except ValueError as e:
            print(f"Error: {e}", file=sys.stderr)
            sys.exit(1)

    if args.auto_accent:
        if args.auto_accent == "on":
            active["auto_accent"] = True
            import wallpaper as wp_engine
            wp = active.get("wallpaper") or wp_engine.get_active_wallpaper()
            active["accent"] = wp_engine.extract_accent_color(wp)
        elif args.auto_accent == "off":
            active["auto_accent"] = False
        elif args.auto_accent == "toggle":
            active["auto_accent"] = not active.get("auto_accent", False)
            if active["auto_accent"]:
                import wallpaper as wp_engine
                wp = active.get("wallpaper") or wp_engine.get_active_wallpaper()
                active["accent"] = wp_engine.extract_accent_color(wp)

    # With --keep-auto-accent (an automatic run), a manually chosen accent is left alone.
    if args.extract_accent is not None and (active.get("auto_accent") or not args.keep_auto_accent):
        import wallpaper as wp_engine
        wp = args.extract_accent if args.extract_accent else (active.get("wallpaper") or wp_engine.get_active_wallpaper())
        active["accent"] = wp_engine.extract_accent_color(wp)

    if args.color:
        active["color"] = args.color

    if args.auto_look:
        active["auto_look"] = args.auto_look == "on"
    elif args.base or args.color:
        active["auto_look"] = False

    if args.support:
        active["support"] = args.support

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

    if args.internal_padding is not None:
        if args.internal_padding < 0:
            print("Error: Internal padding must be non-negative.", file=sys.stderr)
            sys.exit(1)
        geometry["internal_padding"] = args.internal_padding

    if args.radius_mode:
        geometry["radius_mode"] = args.radius_mode

    if args.opacity is not None:
        if not (0.0 <= args.opacity <= 1.0):
            print("Error: Opacity must be between 0.0 and 1.0", file=sys.stderr)
            sys.exit(1)
        geometry["chassis_opacity"] = args.opacity

    if args.anim_speed is not None:
        if not math.isfinite(args.anim_speed) or args.anim_speed < 0:
            print("Error: Animation speed multiplier must be a non-negative number.", file=sys.stderr)
            sys.exit(1)
        active["anim_speed"] = round(float(args.anim_speed), 2)

    if args.anim_style:
        active["anim_style"] = args.anim_style

    if args.wallpaper:
        import wallpaper as wp_engine
        wp_path = os.path.abspath(os.path.expanduser(args.wallpaper))
        if os.path.exists(wp_path):
            # Theme files are written below, so the accent is picked here rather than
            # by a nested apply.py run whose result this one would overwrite.
            if not wp_engine.set_wallpaper(wp_path, retheme=False):
                sys.exit(1)
            active["wallpaper"] = wp_path
            if active.get("auto_accent") and not args.accent and args.extract_accent is None:
                active["accent"] = wp_engine.extract_accent_color(wp_path)
        else:
            print(f"Error: Wallpaper file not found: {args.wallpaper}", file=sys.stderr)
            sys.exit(1)

    # The look follows the wallpaper: when it is turned on, and when the wallpaper or its accent changes.
    if active.get("auto_look") and (args.auto_look or args.wallpaper or args.extract_accent is not None):
        import wallpaper as wp_engine
        wp = active.get("wallpaper") or wp_engine.get_active_wallpaper()
        suggested = look.suggest(wp_engine.sample_for_look(wp), active.get("accent", palette.GRAY_ACCENT),
                                 bases["grayish"]["background"])
        if suggested:
            active["base"], active["color"] = suggested

    # 4. Save active runtime state into ~/.cache/theme/state.json (NEVER touches git-tracked colors.json)
    # Start from the file so keys owned by wallpaper.py (e.g. the transition) survive.
    state = load_json_object(STATE_JSON)
    state.update({
        "base": active.get("base", "minimal"),
        "accent": active.get("accent", "#e0e0e0"),
        "auto_accent": active.get("auto_accent", False),
        "auto_look": active.get("auto_look", False),
        "color": active.get("color", palette.DEFAULT),
        "support": active.get("support", palette.SUPPORT_DEFAULT),
        "border_radius": geometry.get("border_radius", 16),
        "internal_padding": geometry.get("internal_padding", 12),
        "radius_mode": geometry.get("radius_mode", "shared"),
        "chassis_opacity": geometry.get("chassis_opacity", 0.92),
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
    atomic_write_text(STATE_JSON, json.dumps(state, indent=2) + "\n")

    current_base_key = active.get("base", "minimal")
    chosen_accent = active.get("accent", "#e0e0e0")
    color = active.get("color", palette.DEFAULT)
    # The base and accent as the color step shows them; everything below reads only these two.
    base, accent = palette.apply(bases.get(current_base_key, bases.get("minimal")), chosen_accent, color)
    support_mode = active.get("support", palette.SUPPORT_DEFAULT)
    hues = None
    if support_mode == "wallpaper":
        import wallpaper as wp_engine
        measured = wp_engine.look_of(active.get("wallpaper") or wp_engine.get_active_wallpaper())
        hues = (measured or {}).get("hues")
    support_color = palette.support(accent, support_mode, hues)
    # The prompt's git branch: gray as it was, or the support color when there is one
    branch_color = base["foreground_muted"] if support_mode == "off" else support_color
    cursor_text = get_contrast_text(accent)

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
        # Concentric geometry: R_outer = R_inner + padding
        pad = geometry.get("concentric_padding", gaps)
        container_radius = window_radius + pad
    else:  # "shared": 1:1 relation (identical curves for seamless maximize fit)
        container_radius = window_radius

    ansi_norm = ansi.get("normal", {})
    ansi_bright = ansi.get("bright", {})

    os.makedirs(CACHE_DIR, exist_ok=True)

    # What the windows get: more see-through over a dark glass (glass.py)
    import glass
    window_opacity = glass.see_through(active.get("window_opacity", WINDOW_OPACITY_DEFAULT), base["background"], glass.behind_windows(CACHE_DIR))

    # 1. Alacritty (TOML)
    alacritty_toml = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Base: {base.get('name')} | Accent: {accent}

[window]
opacity = {window_opacity}

[colors.primary]
background = "{base['background']}"
foreground = "{base['foreground']}"

[colors.cursor]
text = "{cursor_text}"
cursor = "{accent}"

[colors.selection]
text = "#ffffff"
background = "{base['selection_bg']}"

[colors.normal]
black = "{ansi_norm['black']}"
red = "{ansi_norm['red']}"
green = "{ansi_norm['green']}"
yellow = "{ansi_norm['yellow']}"
blue = "{ansi_norm['blue']}"
magenta = "{ansi_norm['magenta']}"
cyan = "{accent}"
white = "{ansi_norm['white']}"

[colors.bright]
black = "{base.get('foreground_muted', ansi_bright['black'])}"
red = "{ansi_bright['red']}"
green = "{ansi_bright['green']}"
yellow = "{ansi_bright['yellow']}"
blue = "{ansi_bright['blue']}"
magenta = "{ansi_bright['magenta']}"
cyan = "{accent}"
white = "{ansi_bright['white']}"
""" + "".join(f'''
[[colors.indexed_colors]]
index = {index}
color = "{color}"
''' for index, color in zip(BANNER_INDEXES, palette.gradient(accent, support_color, len(BANNER_INDEXES)), strict=True))
    atomic_write_text(os.path.join(CACHE_DIR, "alacritty.toml"), alacritty_toml)

    # 2. Niri (KDL)
    anim_speed = active.get("anim_speed", 1.0)
    anim_kdl_block = niri_animations.block(active.get("anim_style", niri_animations.DEFAULT), anim_speed, accent)

    niri_kdl = f"""// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
// Base: {base.get('name')} | Accent: {accent} | Radius: {window_radius}px | Anim Speed: {anim_speed}x

layout {{
    focus-ring {{
        off
        width 1
        active-color "{accent}"
        inactive-color "{base['border']}"
    }}

    {border_block(active.get("focus_border", FOCUS_BORDER_DEFAULT), active.get("border_width", BORDER_WIDTH_DEFAULT),
                  accent, base, ansi_norm['red'])}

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

    # 3. GTK 4 and libadwaita. Every app gets the colors and the font; the see-through
    # background is for the Files window alone (the one window with the class "view").
    surfaces = {
        "window": base["background"], "view": base["background"], "headerbar": base["background"],
        "sidebar": base["surface"], "secondary-sidebar": base["surface"], "dialog": base["surface"],
        "popover": base["surface"], "card": base["surface_variant"],
    }
    gtk_vars = [f"--{name}-bg-color: {color};" for name, color in surfaces.items()]
    gtk_vars += [f"--{name}-fg-color: {base['foreground']};" for name in surfaces]
    gtk_vars += [f"--{name}-backdrop-color: {surfaces[name]};" for name in ("headerbar", "sidebar", "secondary-sidebar")]
    gtk_vars += [f"--accent-bg-color: {accent};", f"--accent-color: {accent};", f"--accent-fg-color: {cursor_text};",
                 f"--sidebar-border-color: {base['border']};"]
    gtk_vars += [f"--{name}-color: transparent;" for name in ("headerbar-shade", "headerbar-darker-shade", "sidebar-shade")]
    clear = [f"--{name}-color: transparent;" for name in (
        "view-bg", "headerbar-bg", "headerbar-backdrop", "sidebar-bg", "sidebar-backdrop", "sidebar-border")]
    solid = [f"--{name}-bg-color: {surfaces[name]};" for name in ("view", "headerbar", "sidebar")]

    def css_block(selector, lines):
        return selector + " {\n" + "".join(f"  {line}\n" for line in lines) + "}\n"

    gtk_css = (
        f"/* Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY\n   Base: {base.get('name')} | Accent: {accent} */\n\n"
        + css_block(":root", gtk_vars)
        + css_block("window, popover", ['font-family: "Geist";'])
        + css_block("window.view", clear + [f"background-color: alpha({base['background']}, {window_opacity});"])
        + css_block("window.view dialog, window.view popover, window.view .floating-bar", solid)
    )
    atomic_write_text(os.path.join(CACHE_DIR, "gtk-4.css"), gtk_css)

    try:
        folder_icons.apply(active.get("folder_icons", "muted"), base, accent)
    except OSError as e:
        print(f"Warning: the folder icons could not be changed: {e}", file=sys.stderr)

    # Discord, through Vesktop: its colors and the same glass as Files (theme/vesktop.py)
    try:
        vesktop.apply(base, accent, cursor_text, window_opacity)
    except (OSError, ValueError) as e:
        print(f"Warning: Vesktop's theme could not be written: {e}", file=sys.stderr)

    # Web apps that run in Firefox: the window's glass and the sites' backgrounds (theme/webapps.py)
    try:
        webapps.apply(base, accent, window_opacity)
    except OSError as e:
        print(f"Warning: the web apps' theme could not be written: {e}", file=sys.stderr)

    # Zen Browser, when it has profiles: its colors and the same glass (theme/zen.py)
    try:
        zen.apply(base, accent, window_opacity)
    except OSError as e:
        print(f"Warning: Zen's theme could not be written: {e}", file=sys.stderr)

    # 4. Starship Prompt (TOML)
    starship_toml = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Base: {base.get('name')} | Accent: {accent}

add_newline = false

format = \"\"\"
$directory$git_branch$git_status$character\"\"\"

[character]
success_symbol = "[→](bold {accent}) "
error_symbol = "[→](bold {ansi_norm['red']}) "

[directory]
truncation_length = 3
truncate_to_repo = true
style = "bold {base['foreground']}"
read_only = " 󰌾"

[git_branch]
symbol = " "
style = "bold {branch_color}"
format = "[$symbol$branch]($style) "

[git_status]
style = "bold {ansi_norm['yellow']}"
format = "[$all_status$ahead_behind]($style)"
"""
    atomic_write_text(os.path.join(CACHE_DIR, "starship.toml"), starship_toml)

    # 5. QuickShell / Universal Theme (JSON)
    theme_json_data = {
        "base": current_base_key,
        "base_name": base.get("name"),
        "background": base["background"],
        "surface": base["surface"],
        "surface_variant": base["surface_variant"],
        "foreground": base["foreground"],
        "foreground_muted": base["foreground_muted"],
        "border": base["border"],
        "accent": accent,
        # The accent as chosen, before the color step changed it (rich makes a faint one more colorful)
        "chosen_accent": chosen_accent,
        "color": color,
        "support": support_mode,
        "support_color": support_color,
        "auto_accent": active.get("auto_accent", False),
        "auto_look": active.get("auto_look", False),
        "folder_icons": active.get("folder_icons", "muted"),
        "frame_shadow": active.get("frame_shadow", "off"),
        "window_shadow": active.get("window_shadow", "off"),
        "focus_border": active.get("focus_border", FOCUS_BORDER_DEFAULT),
        "border_width": active.get("border_width", BORDER_WIDTH_DEFAULT),
        "blur": active.get("blur", BLUR_DEFAULT),
        "grain": active.get("grain", GRAIN_DEFAULT),
        "window_opacity": active.get("window_opacity", WINDOW_OPACITY_DEFAULT),
        "window_opacity_shown": window_opacity,
        "urgent": ansi_norm.get("red", "#e06c75"),
        "border_radius": base_radius,
        "radius_mode": radius_mode,
        "window_radius": window_radius,
        "container_radius": container_radius,
        "outer_padding": outer_pad,
        "internal_padding": geometry.get("internal_padding", 12),
        "sidebar_width": side_width,
        "chassis_opacity": geometry.get("chassis_opacity", 0.92),
        "anim_speed": active.get("anim_speed", 1.0),
        "anim_style": active.get("anim_style", niri_animations.DEFAULT),
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
        "gaps": gaps,
    }
    theme_json_str = json.dumps(theme_json_data, indent=2) + "\n"
    atomic_write_text(os.path.join(CACHE_DIR, "theme.json"), theme_json_str)

    # The shell's glass is the wallpaper blurred as this setting asks (see wallpaper.generate_glass).
    if args.blur is not None or args.grain is not None:
        import wallpaper as wp_engine
        wp_engine.generate_glass(active.get("wallpaper") or wp_engine.get_active_wallpaper(),
                                 active.get("blur", BLUR_DEFAULT), active.get("grain", GRAIN_DEFAULT))

    # 6. Fastfetch (JSONC). With a support color the banner runs from the accent to it through
    # the terminal's BANNER_INDEXES (written with Alacritty's colors); without one it is the accent.
    banner = "{#keys}{result}"
    banner_colors = ""
    if support_mode != "off" and support_color != accent:
        banner = "{result}"
        banner_colors = f" --indexes {BANNER_INDEXES.start}-{BANNER_INDEXES.stop - 1}"
    fastfetch_data = {
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
        "logo": {
            "type": "none"
        },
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
            {
                "type": "command",
                "shell": "/bin/sh",
                "text": "ff-banner --line 1" + banner_colors,
                "key": " ",
                "format": banner
            },
            {
                "type": "command",
                "shell": "/bin/sh",
                "text": "ff-banner --line 2" + banner_colors,
                "key": " ",
                "format": banner
            },
            {
                "type": "break"
            },
            {
                "type": "custom",
                "format": "╭── {#keys}色{#separator} ──────────────────────────────────────╮"
            },
            {
                "type": "os",
                "key": "│  {#keys}  os    ",
                "format": "{name<31}│"
            },
            {
                "type": "wm",
                "key": "│  {#keys}  wm    ",
                "format": "{pretty-name<31}│"
            },
            {
                "type": "kernel",
                "key": "│  {#keys}  kernel",
                "format": "{release<31}│"
            },
            {
                "type": "command",
                "shell": "/bin/sh",
                "text": "uptime -p | sed -e 's/up //' -e 's/ hours\\?,/h/' -e 's/ minutes\\?/m/' -e 's/ days\\?,/d/'",
                "key": "│  {#keys}󰅐  uptime",
                "format": "{result<31}│"
            },
            {
                "type": "shell",
                "key": "│  {#keys}  shell ",
                "format": "{1<31}│"
            },
            {
                "type": "command",
                "shell": "/bin/sh",
                "text": "free -m | awk '/Mem:/ {printf \"%.2f GiB / %.2f GiB (%d%%)\", $3/1024, $2/1024, ($3/$2)*100}'",
                "key": "│  {#keys}  ram   ",
                "format": "{result<31}│"
            },
            {
                "type": "custom",
                "format": "├────────────────────────────────────────────┤"
            },
            {
                "type": "custom",
                "format": "│  {#keys}󰮯  palette  {#keys}● {#31}● {#32}● {#33}● {#34}● {#35}● {#36}● {#37}●               │"
            },
            {
                "type": "custom",
                "format": "╰────────────────────────────────────────────╯"
            }
        ]
    }
    fastfetch_cache_file = os.path.join(CACHE_DIR, "fastfetch.jsonc")
    fastfetch_header = f"// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY\n// Base: {base.get('name')} | Accent: {accent}\n\n"
    atomic_write_text(fastfetch_cache_file, fastfetch_header + json.dumps(fastfetch_data, indent=2) + "\n")

    # btop (chosen in btop.conf as color_theme = "iro")
    btop_file = os.path.join(CACHE_DIR, "btop.theme")
    atomic_write_text(btop_file, btop_theme(base, accent, support_color))
    link_btop_theme(btop_file)

    print(f"Applied theme: Base='{current_base_key}' ({base.get('name')}), Accent='{accent}', Radius={window_radius}px (container={container_radius}px) -> {CACHE_DIR}")
    return anim_speed


def reload_apps(anim_speed):
    # btop reads its config and theme again on SIGUSR2
    try:
        subprocess.run(
            ["pkill", "-USR2", "-x", "-u", str(os.getuid()), "btop"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

    # 7. Graceful IPC reload for QuickShell and Niri
    try:
        subprocess.run(
            ["qs", "ipc", "call", "theme", "reload"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

    try:
        subprocess.run(
            ["qs", "ipc", "call", "motion", "setSpeed", str(anim_speed)],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

    try:
        niri_conf = os.path.expanduser("~/.config/niri/config.kdl")
        if os.path.exists(niri_conf):
            os.utime(niri_conf, None)
    except Exception:
        pass

    try:
        niri_bin = shutil.which("niri") or "/usr/sbin/niri"
        subprocess.run(
            [niri_bin, "msg", "action", "load-config-file"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

    # 8. Live reload Alacritty terminal windows (inotify touch & IPC reset)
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
        subprocess.run(
            [alacritty_bin, "msg", "config", "-r"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass

if __name__ == "__main__":
    main()
