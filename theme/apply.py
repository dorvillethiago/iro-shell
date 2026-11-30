#!/usr/bin/env python3
"""
Theme engine for Iro Shell.
Architecture: Dark Base Variant + Dynamic Accent Color.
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

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text, load_json_object, locked  # noqa: E402

THEME_JSON = os.path.expanduser("~/dotfiles/theme/colors.json")
CACHE_DIR = os.path.expanduser("~/.cache/theme")
STATE_JSON = os.path.join(CACHE_DIR, "state.json")
# Shipped fallback wallpaper (see make-default-wallpaper.sh)
DEFAULT_WALLPAPER = os.path.join(os.path.dirname(os.path.realpath(__file__)), "default-wallpaper.png")


GLASS_OPACITY = 0.8  # of the Files window; the same as Alacritty's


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


def valid_state(saved: dict, bases: dict) -> dict:
    """Returns the usable saved overrides. Each bad value is skipped on its own."""
    checks = {
        "base": lambda v: _one_of(v, bases),
        "accent": normalize_hex,
        "auto_accent": bool,
        "folder_icons": lambda v: _one_of(v, folder_icons.STYLES),
        "border_radius": _pixels,
        "internal_padding": _pixels,
        "radius_mode": lambda v: _one_of(v, ("shared", "concentric")),
        "chassis_opacity": _opacity,
        "anim_speed": _speed,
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
        "--auto-accent",
        choices=["on", "off", "toggle"],
        help="Enable or disable automatic accent color extraction from active wallpaper",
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
        "--folder-icons",
        choices=folder_icons.STYLES,
        help="Folder icons in GTK apps: neutral (gray with accent symbols), muted (tinted with the accent), accent, or original (off)",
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
        saved = valid_state(load_json_object(STATE_JSON), bases)
        for key in ("base", "accent", "auto_accent", "anim_speed", "folder_icons"):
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
        print(f"Border Radius:  {geometry.get('border_radius', 16)}px (mode: {geometry.get('radius_mode', 'shared')})")
        print(f"Internal Padding: {geometry.get('internal_padding', 12)}px")
        print(f"Chassis Opacity: {geometry.get('chassis_opacity', 0.92)}")
        print(f"Animation Speed: {active.get('anim_speed', 1.0)}x")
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

    if args.folder_icons:
        active["folder_icons"] = args.folder_icons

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

    # 4. Save active runtime state into ~/.cache/theme/state.json (NEVER touches git-tracked colors.json)
    # Start from the file so keys owned by wallpaper.py (e.g. the transition) survive.
    state = load_json_object(STATE_JSON)
    state.update({
        "base": active.get("base", "minimal"),
        "accent": active.get("accent", "#e0e0e0"),
        "auto_accent": active.get("auto_accent", False),
        "border_radius": geometry.get("border_radius", 16),
        "internal_padding": geometry.get("internal_padding", 12),
        "radius_mode": geometry.get("radius_mode", "shared"),
        "chassis_opacity": geometry.get("chassis_opacity", 0.92),
        "anim_speed": active.get("anim_speed", 1.0),
        "folder_icons": active.get("folder_icons", "muted"),
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
    })
    atomic_write_text(STATE_JSON, json.dumps(state, indent=2) + "\n")

    current_base_key = active.get("base", "minimal")
    base = bases.get(current_base_key, bases.get("minimal"))
    accent = active.get("accent", "#e0e0e0")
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

    # 1. Alacritty (TOML)
    alacritty_toml = f"""# Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
# Base: {base.get('name')} | Accent: {accent}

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
"""
    atomic_write_text(os.path.join(CACHE_DIR, "alacritty.toml"), alacritty_toml)

    # 2. Niri (KDL)
    anim_speed = active.get("anim_speed", 1.0)
    if anim_speed == 0.0:
        anim_kdl_block = """animations {
    off
}"""
    else:
        slowdown_str = f"    slowdown {anim_speed:.1f}\n" if anim_speed != 1.0 else ""
        anim_kdl_block = f"""animations {{
{slowdown_str}    window-open {{
        duration-ms 200
        curve "ease-out-cubic"
        custom-shader r#"
            vec4 open_color(vec3 coords_geo, vec3 size_geo) {{
                float progress = niri_clamped_progress;
                float offset_px = (1.0 - progress) * min(size_geo.x * 0.25, 200.0);
                coords_geo.x += offset_px / size_geo.x;
                if (coords_geo.x < 0.0 || coords_geo.x > 1.0 || coords_geo.y < 0.0 || coords_geo.y > 1.0) {{
                    return vec4(0.0);
                }}
                vec3 coords_tex = niri_geo_to_tex * coords_geo;
                vec4 color = texture2D(niri_tex, coords_tex.st);
                return color * progress;
            }}
        "#
    }}
}}"""

    niri_kdl = f"""// Generated by the Iro Shell theme engine - DO NOT EDIT MANUALLY
// Base: {base.get('name')} | Accent: {accent} | Radius: {window_radius}px | Anim Speed: {anim_speed}x

layout {{
    focus-ring {{
        off
        width 1
        active-color "{accent}"
        inactive-color "{base['border']}"
    }}

    border {{
        on
        width 1
        active-color "{accent}"
        inactive-color "{base['border']}"
        urgent-color "{ansi_norm['red']}"
    }}

    shadow {{
        off
    }}
}}

window-rule {{
    geometry-corner-radius {window_radius}
    clip-to-geometry true
}}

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
        + css_block("window.view", clear + [f"background-color: alpha({base['background']}, {GLASS_OPACITY});"])
        + css_block("window.view dialog, window.view popover, window.view .floating-bar", solid)
    )
    atomic_write_text(os.path.join(CACHE_DIR, "gtk-4.css"), gtk_css)

    try:
        folder_icons.apply(active.get("folder_icons", "muted"), base, accent)
    except OSError as e:
        print(f"Warning: the folder icons could not be changed: {e}", file=sys.stderr)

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
style = "bold {base['foreground_muted']}"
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
        "auto_accent": active.get("auto_accent", False),
        "folder_icons": active.get("folder_icons", "muted"),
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
        "wallpaper": active.get("wallpaper", DEFAULT_WALLPAPER),
        "gaps": gaps,
    }
    theme_json_str = json.dumps(theme_json_data, indent=2) + "\n"
    atomic_write_text(os.path.join(CACHE_DIR, "theme.json"), theme_json_str)

    # 6. Fastfetch (JSONC)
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
                "text": "ff-banner --line 1",
                "key": " ",
                "format": "{#keys}{result}"
            },
            {
                "type": "command",
                "shell": "/bin/sh",
                "text": "ff-banner --line 2",
                "key": " ",
                "format": "{#keys}{result}"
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

    print(f"Applied theme: Base='{current_base_key}' ({base.get('name')}), Accent='{accent}', Radius={window_radius}px (container={container_radius}px) -> {CACHE_DIR}")
    return anim_speed


def reload_apps(anim_speed):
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
