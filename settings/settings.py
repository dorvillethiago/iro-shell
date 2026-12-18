#!/usr/bin/env python3
"""
Saves the user's settings and turns them into niri configuration.

  settings.py get                     every value, the defaults and what this machine has (JSON)
  settings.py set KEY=VALUE ...       change some settings
  settings.py reset [GROUP]           back to the defaults, or only those of one group
  settings.py layouts                 the keyboard layouts that can be chosen (JSON)

The desktop's layouts (presets) are the folders of quickshell/.config/quickshell/presets, or of
$IRO_PRESETS_DIR. Each describes itself and its options in preset.json, and each option is
kept as preset_NAME_KEY.

Choices are kept in ~/.config/dotfiles/settings.json. ~/.config/dotfiles/niri.kdl is generated
from it and included by niri's config.kdl, whose own values are the defaults here.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text, load_json_object, locked  # noqa: E402

STATE_DIR = os.path.expanduser("~/.config/dotfiles")
SETTINGS = os.path.join(STATE_DIR, "settings.json")
NIRI_KDL = os.path.join(STATE_DIR, "niri.kdl")
XKB_RULES = "/usr/share/X11/xkb/rules/evdev.lst"
UDEV_DATA = "/run/udev/data"
PRESETS_DIR = os.environ.get("IRO_PRESETS_DIR") or os.path.join(
    os.path.dirname(os.path.realpath(__file__)), "..", "quickshell", ".config", "quickshell", "presets")
PRESET_NAME = re.compile(r"[a-z0-9]+\Z")
OPTION_KEY = re.compile(r"[a-z0-9_]+\Z")

COLUMN_WIDTHS = {"third": "0.33333", "half": "0.5", "two-thirds": "0.66667", "full": "1.0"}
SCREENSHOT_DIR = "~/Pictures/Screenshots"
MINUTES = (0, 5, 10, 15, 30)
CAPS_OPTIONS = {"default": "", "escape": "caps:escape", "ctrl": "ctrl:nocaps"}


class Problem(Exception):
    """Something to tell the user. Nothing was saved."""


def number(low, high, digits=0):
    def check(value):
        if isinstance(value, bool):
            raise ValueError
        value = round(float(value), digits)
        if not low <= value <= high:   # also false for NaN
            raise ValueError
        return value if digits else int(value)
    return check


def switch(value):
    if value in (True, "true", "on"):
        return True
    if value in (False, "false", "off"):
        return False
    raise ValueError


def one_of(*choices):
    def check(value):
        if value not in choices:
            raise ValueError
        return value
    return check


def minutes(value):
    value = number(0, max(MINUTES))(value)
    if value not in MINUTES:
        raise ValueError
    return value


def layout(value):
    """"" (the system's layout), "br" or "br:nodeadkeys"."""
    if value != "" and value not in {entry["id"] for entry in layouts()}:
        raise ValueError
    return value


def folder(value):
    """"" (the default) or a folder that exists or can be made. Kept short with ~ for the home."""
    if not re.fullmatch(r'[^"\\%\x00-\x1f\x7f]*', value):
        raise ValueError    # niri would read these as something else: % is for dates
    value = value.strip()
    if value == "":
        return ""
    full = os.path.normpath(os.path.expanduser(value))
    if not os.path.isabs(full) or full.startswith("~"):
        raise ValueError
    existing = full
    while not os.path.lexists(existing):
        existing = os.path.dirname(existing)
    if not os.path.isdir(existing) or not os.access(existing, os.W_OK | os.X_OK):
        raise ValueError
    home = os.path.expanduser("~")
    short = "~" + full[len(home):] if full == home or full.startswith(home + "/") else full
    return "" if short == SCREENSHOT_DIR else short


# key: (default, check). The defaults are what config.kdl and niri do on their own.
KEYS = {
    "mouse_speed": (0.2, number(-1, 1, 2)),
    "mouse_accel": (True, switch),
    "mouse_natural": (False, switch),
    "touchpad_speed": (0.0, number(-1, 1, 2)),
    "touchpad_tap": (True, switch),
    "touchpad_natural": (True, switch),
    "touchpad_dwt": (False, switch),
    "layout": ("", layout),
    "caps": ("default", one_of(*CAPS_OPTIONS)),
    "repeat_delay": (600, number(150, 1000)),
    "repeat_rate": (25, number(5, 80)),
    "numlock": (True, switch),
    "gaps": (16, number(0, 48)),
    "column_width": ("half", one_of(*COLUMN_WIDTHS)),
    "center": ("never", one_of("never", "on-overflow", "always")),
    "center_single": (True, switch),
    "focus_follows": (False, switch),
    "pointer_follows": (False, switch),
    "lock_minutes": (0, minutes),
    "screen_off_minutes": (0, minutes),
    "night_mode": ("off", one_of("off", "scheduled", "always")),
    "night_start": (20 * 60, number(17 * 60, 23 * 60 + 30)),    # minutes after midnight
    "night_end": (7 * 60, number(4 * 60, 10 * 60)),
    "night_temp": (4000, number(2500, 6000)),
    "clock_24h": (True, switch),
    "week_start": ("monday", one_of("monday", "sunday")),
    "toast_seconds": (5, number(2, 20)),
    "screenshot_dir": ("", folder),
    "volume_boost": (False, switch),
}
GROUPS = {
    "input": ("mouse_speed", "mouse_accel", "mouse_natural", "touchpad_speed", "touchpad_tap", "touchpad_natural",
              "touchpad_dwt", "layout", "caps", "repeat_delay", "repeat_rate", "numlock"),
    "windows": ("gaps", "column_width", "center", "center_single", "focus_follows", "pointer_follows"),
    "general": ("lock_minutes", "screen_off_minutes", "night_mode", "night_start", "night_end", "night_temp",
                "clock_24h", "week_start", "toast_seconds", "screenshot_dir"),
    "audio": ("volume_boost",),
}


def presets():
    """The desktop's layouts, frame first: [{"id", "name", "about", "options": [...]}]. An option
    is a choice ({"key", "label", "choices": [[id, label], ...], "default"}) or a switch
    ({"key", "label", "switch": true, "default"}). A switch may name a "group": switches
    with the same group are shown together under it. A folder or option that doesn't
    describe itself properly is left out."""
    found = []
    try:
        names = sorted(os.listdir(PRESETS_DIR))
    except OSError:
        names = []
    for name in names:
        if not PRESET_NAME.match(name):
            continue
        try:
            info = json.loads(pathlib.Path(PRESETS_DIR, name, "preset.json").read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if not isinstance(info, dict):
            continue
        options = []
        for o in info.get("options", []) if isinstance(info.get("options"), list) else []:
            if not isinstance(o, dict) or not isinstance(o.get("key"), str) or not OPTION_KEY.match(o["key"]):
                continue
            entry = {"key": o["key"], "label": str(o.get("label", o["key"]))}
            if o.get("switch") is True and isinstance(o.get("default"), bool):
                entry.update(switch=True, default=o["default"])
            elif isinstance(o.get("choices"), list):
                choices = [[c[0], str(c[1])] for c in o["choices"]
                           if isinstance(c, list) and len(c) == 2 and isinstance(c[0], str)]
                if not choices or o.get("default") not in [c[0] for c in choices]:
                    continue
                entry.update(choices=choices, default=o["default"])
            else:
                continue
            if entry.get("switch") and isinstance(o.get("group"), str) and o["group"].strip():
                entry["group"] = o["group"].strip()
            options.append(entry)
        found.append({"id": name, "name": str(info.get("name", name)), "about": str(info.get("about", "")), "options": options})
    found.sort(key=lambda p: p["id"] != "frame")
    return found


PRESETS = presets()
KEYS["preset"] = ("frame", one_of(*[p["id"] for p in PRESETS]))
GROUPS["desktop"] = ("preset",)
for _preset in PRESETS:
    _keys = []
    for _option in _preset["options"]:
        _key = f"preset_{_preset['id']}_{_option['key']}"
        _check = switch if _option.get("switch") else one_of(*[c[0] for c in _option["choices"]])
        KEYS[_key] = (_option["default"], _check)
        _keys.append(_key)
    GROUPS[f"preset_{_preset['id']}"] = tuple(_keys)
DEFAULTS = {key: default for key, (default, _) in KEYS.items()}


def layouts():
    """Every layout and variant xkb knows: [{"id": "br:nodeadkeys", "name": "Portuguese (...)"}]."""
    found, section = [], ""
    try:
        lines = pathlib.Path(XKB_RULES).read_text(encoding="utf-8").splitlines()
    except OSError:
        return []
    for line in lines:
        if line.startswith("!"):
            section = line[1:].strip()
        elif section == "layout" and (m := re.match(r"\s+([\w-]+)\s+(.+)", line)):
            if m[1] != "custom":
                found.append({"id": m[1], "name": m[2]})
        elif section == "variant" and (m := re.match(r"\s+([\w-]+)\s+([\w-]+): (.+)", line)):
            found.append({"id": f"{m[2]}:{m[1]}", "name": m[3]})
    return found


def system_keyboard():
    """The keyboard systemd-localed is set to, which niri uses while its xkb section is empty."""
    names = ("X11Layout", "X11Model", "X11Variant", "X11Options")
    try:
        out = subprocess.run(
            ["busctl", "--json=short", "get-property", "org.freedesktop.locale1",
             "/org/freedesktop/locale1", "org.freedesktop.locale1", *names],
            capture_output=True, text=True, timeout=5, check=True).stdout
        values = [json.loads(line)["data"] for line in out.splitlines() if line.strip()]
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError):
        return None
    if len(values) != len(names) or not all(isinstance(v, str) and re.fullmatch(r"[\w:,+.()-]*", v) for v in values):
        return None
    return dict(zip(("layout", "model", "variant", "options"), values, strict=True))


def has_touchpad():
    for entry in pathlib.Path(UDEV_DATA).glob("c13:*"):
        try:
            if "ID_INPUT_TOUCHPAD=1" in entry.read_text(encoding="utf-8", errors="replace"):
                return True
        except OSError:
            continue
    return False


def read():
    """The saved settings. A value that is no longer valid counts as not set."""
    values = dict(DEFAULTS)
    for key, value in load_json_object(SETTINGS).items():
        if key in KEYS:
            try:
                values[key] = KEYS[key][1](value)
            except (ValueError, TypeError, OverflowError):
                pass
    return values


def changed(values, prefix):
    return any(values[k] != DEFAULTS[k] for k in KEYS if k.startswith(prefix))


def xkb_section(values):
    """niri takes the system's layout only while this section is empty, so as soon as anything
    is in it, the layout has to be there too: otherwise the keyboard turns into a US one."""
    if not changed(values, "layout") and not changed(values, "caps"):
        return []
    system = system_keyboard()
    if system is None or not (values["layout"] or system["layout"]):
        if not values["layout"]:
            raise Problem("Couldn't read the system's keyboard layout. Choose a layout first")
        system = {"layout": "", "model": "", "variant": "", "options": ""}
    name, variant = system["layout"], system["variant"]
    if values["layout"]:
        name, _, variant = values["layout"].partition(":")
    options = [o for o in system["options"].split(",") if o]
    if values["caps"] != "default":
        options = [o for o in options if not o.startswith("caps:") and o != "ctrl:nocaps"]
        options.append(CAPS_OPTIONS[values["caps"]])
    parts = {"layout": name, "model": system["model"], "variant": variant, "options": ",".join(options)}
    return ["xkb {", *(f'    {k} "{v}"' for k, v in parts.items() if v), "}"]


def keyboard_section(values):
    lines = xkb_section(values)
    if values["repeat_delay"] != DEFAULTS["repeat_delay"]:
        lines.append(f"repeat-delay {values['repeat_delay']}")
    if values["repeat_rate"] != DEFAULTS["repeat_rate"]:
        lines.append(f"repeat-rate {values['repeat_rate']}")
    if not values["numlock"]:
        lines.append("numlock false")
    return lines


# niri replaces a whole pointing-device section instead of merging it, so these are all or nothing.
def mouse_section(values):
    if not changed(values, "mouse_"):
        return []
    lines = [f'accel-profile "{"adaptive" if values["mouse_accel"] else "flat"}"',
             f"accel-speed {values['mouse_speed']:.2f}"]
    return lines + (["natural-scroll"] if values["mouse_natural"] else [])


def touchpad_section(values):
    if not changed(values, "touchpad_"):
        return []
    flags = (("tap", "touchpad_tap"), ("natural-scroll", "touchpad_natural"), ("dwt", "touchpad_dwt"))
    return [flag for flag, key in flags if values[key]] + [f"accel-speed {values['touchpad_speed']:.2f}"]


def layout_section(values):
    lines = []
    if values["gaps"] != DEFAULTS["gaps"]:
        lines.append(f"gaps {values['gaps']}")
    if values["center"] != DEFAULTS["center"]:
        lines.append(f'center-focused-column "{values["center"]}"')
    if not values["center_single"]:
        lines.append("always-center-single-column false")   # config.kdl turns it on
    if values["column_width"] != DEFAULTS["column_width"]:
        lines.append(f"default-column-width {{ proportion {COLUMN_WIDTHS[values['column_width']]}; }}")
    return lines


def niri_config(values):
    blocks = []
    for name, section in (("keyboard", keyboard_section), ("touchpad", touchpad_section), ("mouse", mouse_section)):
        if lines := section(values):
            blocks += [f"    {name} {{", *(f"        {line}" for line in lines), "    }"]
    if values["focus_follows"]:
        blocks.append('    focus-follows-mouse max-scroll-amount="0%"')   # never moves the view
    if values["pointer_follows"]:
        blocks.append("    warp-mouse-to-focus")
    sections = [["input {", *blocks, "}"]] if blocks else []
    if lines := layout_section(values):
        sections.append(["layout {", *(f"    {line}" for line in lines), "}"])
    if values["screenshot_dir"]:
        name = "Screenshot from %Y-%m-%d %H-%M-%S.png"
        sections.append([f'screenshot-path "{os.path.join(values["screenshot_dir"], name)}"'])
    text = "// Generated by Settings. Edit local.kdl instead: it is read after this file.\n"
    return text + "".join("\n".join(section) + "\n" for section in sections)


def check_with_niri(text):
    """niri refuses its whole configuration if one part is wrong, so ask it first."""
    fd, candidate = tempfile.mkstemp(dir=STATE_DIR, prefix=".candidate.", suffix=".kdl")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        res = subprocess.run(["niri", "validate", "-c", candidate], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError) as e:
        raise Problem(f"Couldn't check the new configuration: {e}") from e
    finally:
        os.remove(candidate)
    if res.returncode != 0:
        sys.stderr.write(res.stderr)
        raise Problem("niri rejects the new configuration, so nothing was changed")


def save(values):
    text = niri_config(values)
    check_with_niri(text)
    old = pathlib.Path(NIRI_KDL).read_text(encoding="utf-8") if os.path.exists(NIRI_KDL) else None
    atomic_write_text(NIRI_KDL, text)
    try:
        chosen = {k: v for k, v in values.items() if v != DEFAULTS[k]}
        atomic_write_text(SETTINGS, json.dumps(chosen, indent=2) + "\n")
    except OSError:
        # Keep the two files telling the same story.
        atomic_write_text(NIRI_KDL, old if old is not None else niri_config(DEFAULTS))
        raise


def update(assignments):
    with locked(SETTINGS):
        values = read()
        for assignment in assignments:
            key, _, value = assignment.partition("=")
            if key not in KEYS:
                raise Problem(f"There is no setting called {key}")
            try:
                values[key] = KEYS[key][1](value)
            except (ValueError, OverflowError):
                if key == "screenshot_dir":
                    raise Problem("That folder can't be used") from None
                raise Problem(f"{value or 'Nothing'} isn't a valid value for {key}") from None
        save(values)
        return values


def reset(group=None):
    with locked(SETTINGS):
        values = {**read(), **{key: DEFAULTS[key] for key in (GROUPS[group] if group else KEYS)}}
        save(values)
        return values


def main(args):
    try:
        os.makedirs(STATE_DIR, exist_ok=True)
        if args == ["get"]:
            system = system_keyboard()
            result = {"values": read(), "defaults": DEFAULTS, "groups": GROUPS, "screenshot_dir": SCREENSHOT_DIR, "touchpad": has_touchpad(),
                      "system_layout": system["layout"] if system else "", "presets": PRESETS}
        elif args == ["layouts"]:
            result = layouts()
        elif args == ["reset"] or (len(args) == 2 and args[0] == "reset" and args[1] in GROUPS):
            result = {"values": reset(*args[1:])}
        elif len(args) > 1 and args[0] == "set":
            result = {"values": update(args[1:])}
        else:
            print(__doc__.strip(), file=sys.stderr)
            return 2
    except (Problem, OSError) as e:
        print(f"Error: {e}", file=sys.stderr)
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
