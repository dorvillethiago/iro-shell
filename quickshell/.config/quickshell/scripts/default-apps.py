#!/usr/bin/env python3
"""The default apps: which app opens what, for Settings and the shortcuts.

  default-apps.py list            every kind with its app and the choices, as JSON
  default-apps.py set KIND ID     make an app the default, then print the same list
  default-apps.py open KIND       open it (Super+B, Super+E, Super+Return)
  default-apps.py check KIND      print its desktop id; exit 1 when there is none

The choices are kept where every desktop keeps them: ~/.config/mimeapps.list, and
~/.config/xdg-terminals.list for the terminal.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# kind: title, the type that decides, more types that go with it, only apps of this
# category, and which of the app's own types to take along.
KINDS = {
    "browser": ("Web browser", "x-scheme-handler/https", ["x-scheme-handler/http", "text/html", "application/xhtml+xml"], "WebBrowser", ""),
    "mail": ("Email", "x-scheme-handler/mailto", [], "Email", ""),
    "files": ("Files", "inode/directory", [], "FileManager", ""),
    "terminal": ("Terminal", "", [], "TerminalEmulator", ""),
    "text": ("Text", "text/plain", [], "", "text/"),
    "pdf": ("PDF", "application/pdf", [], "", ""),
    "images": ("Images", "image/png", [], "", "image/"),
    "video": ("Video", "video/mp4", [], "", "video/"),
    "music": ("Music", "audio/mpeg", [], "", "audio/"),
}
NOT_PLAIN_TEXT = {"text/html", "text/calendar", "text/vcard", "text/x-vcard", "text/csv"}
# What GLib starts terminal programs in; Alacritty isn't among them.
GLIB_TERMINALS = ("xdg-terminal-exec", "ptyxis", "kgx", "gnome-terminal", "mate-terminal", "xfce4-terminal",
                  "tilix", "konsole", "nxterm", "color-xterm", "rxvt", "dtterm", "xterm")
DEFAULT_TERMINAL = "Alacritty.desktop"


def gio():
    from gi.repository import Gio
    return Gio


def terminals_list():
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config", "xdg-terminals.list")


def read_terminals():
    try:
        return terminals_list().read_text().splitlines()
    except FileNotFoundError:
        return []


def entry_id(line):
    """The desktop id in a line of xdg-terminals.list. Comments and directives match no app."""
    return line.strip().split(":")[0]


def in_category(app, category):
    return not category or category in (app.get_categories() or "").split(";")


def can_start(app):
    return not app.get_boolean("Terminal") or any(shutil.which(t) for t in GLIB_TERMINALS)


def current(kind):
    mime = KINDS[kind][1]
    if mime:
        return gio().AppInfo.get_default_for_type(mime, False)
    apps = {a.get_id(): a for a in gio().AppInfo.get_all()}
    for name in [entry_id(line) for line in read_terminals()] + [DEFAULT_TERMINAL]:
        if name in apps:
            return apps[name]
    return None


def choices(kind):
    _, mime, _, category, _ = KINDS[kind]
    found = gio().AppInfo.get_all()
    if mime:   # GLib only recommends apps in mimeinfo.cache, which a folder may lack or have out of date
        found = gio().AppInfo.get_recommended_for_type(mime) + [a for a in found if mime in (a.get_supported_types() or [])]
    apps = {a.get_id(): a for a in found if a.should_show() and in_category(a, category) and can_start(a)}
    app = current(kind)
    if app:
        apps.setdefault(app.get_id(), app)
    return sorted(apps.values(), key=lambda a: (a.get_name().casefold(), a.get_id()))


def describe(app):
    icon = app.get_icon()
    return {"id": app.get_id(), "name": app.get_name(), "icon": icon.to_string() if icon else ""}


def listing():
    out = []
    for kind, (title, *_) in KINDS.items():
        app = current(kind)
        out.append({"kind": kind, "title": title, "current": app.get_id() if app else "",
                    "apps": [describe(a) for a in choices(kind)]})
    return out


def types_to_set(kind, app):
    _, mime, more, _, prefix = KINDS[kind]
    own = [t for t in app.get_supported_types() or [] if prefix and t.startswith(prefix) and t not in NOT_PLAIN_TEXT]
    return list(dict.fromkeys([mime, *more, *own]))


def write_terminals(name):
    path = Path(os.path.realpath(terminals_list()))   # through a link, so it stays one
    lines = [name] + [line for line in read_terminals() if entry_id(line) != name]
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".xdg-terminals")
    try:
        with os.fdopen(fd, "w") as f:
            f.write("\n".join(lines) + "\n")
        os.chmod(tmp, path.stat().st_mode & 0o777 if path.exists() else 0o644)
        os.replace(tmp, path)
    except OSError:
        os.unlink(tmp)
        raise


def choose(kind, name):
    app = next((a for a in choices(kind) if a.get_id() == name), None)
    if not app:
        raise ValueError(f"{name} isn't installed or can't be used for this")
    if kind == "terminal":
        write_terminals(name)
    else:
        for mime in types_to_set(kind, app):
            app.set_as_default_for_type(mime)
    now = current(kind)
    if not now or now.get_id() != name:
        raise ValueError("another file, such as ~/.config/niri-mimeapps.list, decides this one")


def launch(app):
    from gi.repository import Gio, GLib
    app.launch([], None)
    try:  # apps started over D-Bus need the message sent before this process ends
        Gio.bus_get_sync(Gio.BusType.SESSION, None).flush_sync(None)
    except GLib.Error:
        pass


def complain(kind, title, body):
    print(f"{title}. {body}", file=sys.stderr)
    if kind != "terminal":   # its shortcut opens Alacritty instead
        try:
            subprocess.run(["notify-send", title, body], check=False)
        except OSError:
            pass
    return 1


def open_kind(kind):
    what = {"files": "file manager", "mail": "email app"}.get(kind, KINDS[kind][0].lower())
    try:
        app = current(kind)
    except ImportError:
        return complain(kind, f"The {what} didn't open", "Install python3-gobject-base.")
    if not app:
        return complain(kind, f"No {what} found", "Install one, or pick one in Settings, Default Apps.")
    try:
        launch(app)
    except Exception as e:
        return complain(kind, f"The {what} didn't open", str(e))
    return 0


def main(args):
    match args:
        case ["open", kind] if kind in KINDS:
            return open_kind(kind)
        case ["list"] | ["set", _, _] | ["check", _]:
            try:
                if args[0] == "set":
                    choose(args[1], args[2])
                if args[0] == "check":
                    app = current(args[1])
                    if app:
                        print(app.get_id())
                    return 0 if app else 1
                print(json.dumps(listing()))
                return 0
            except ImportError:
                print("Error: python3-gobject-base is missing", file=sys.stderr)
            except KeyError as e:
                print(f"Error: unknown kind {e}", file=sys.stderr)
            except Exception as e:
                print(f"Error: {e}", file=sys.stderr)
            return 1
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
