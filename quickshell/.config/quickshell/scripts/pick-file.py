#!/usr/bin/env python3
"""Lets the user pick a file, or a folder, in the desktop's own file picker (the portal; Nautilus on Iro).

  pick-file.py TITLE BUTTON FOLDER KIND PATTERN...
  pick-file.py --folder TITLE BUTTON FOLDER

Prints its path, or nothing if the picker was closed.
"""

import os
import sys

from gi.repository import Gio, GLib

PORTAL = ("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop")


def options(button, folder, kind, patterns, token):
    asked = {
        "handle_token": GLib.Variant("s", token),
        "accept_label": GLib.Variant("s", button),
        "current_folder": GLib.Variant("ay", os.fsencode(folder) + b"\0"),
    }
    if patterns:
        asked["filters"] = GLib.Variant("a(sa(us))", [(kind, [(0, p) for p in patterns])])
    else:
        asked["directory"] = GLib.Variant("b", True)
    return asked


def path_of(response, results):
    """The path in the portal's answer: "" if it was closed (1). Anything else is an error."""
    if response == 1:
        return ""
    if response != 0 or not results.get("uris"):
        raise RuntimeError("the file picker failed")
    path = Gio.File.new_for_uri(results["uris"][0]).get_path()
    if path is None:
        raise RuntimeError("that file isn't on this computer")
    return path


def pick(title, button, folder, kind, patterns):
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    loop, answer = GLib.MainLoop(), []
    token = f"iro{os.getpid()}"
    # The answer comes to a path made of our name and token: listened to before asking, so it can't be missed
    request = f"/org/freedesktop/portal/desktop/request/{bus.get_unique_name()[1:].replace('.', '_')}/{token}"

    def answered(_bus, _sender, _path, _interface, _signal, parameters):
        answer.extend(parameters.unpack())
        loop.quit()

    bus.signal_subscribe(PORTAL[0], "org.freedesktop.portal.Request", "Response", request, None,
                         Gio.DBusSignalFlags.NONE, answered)
    bus.call_sync(*PORTAL, "org.freedesktop.portal.FileChooser", "OpenFile",
                  GLib.Variant("(ssa{sv})", ("", title, options(button, folder, kind, patterns, token))),
                  GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, -1)
    loop.run()
    return path_of(*answer)


def main(args):
    if args[:1] == ["--folder"] and len(args) == 4:
        args = [*args[1:], ""]      # no kind and no patterns
    elif len(args) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    title, button, folder, kind, *patterns = args
    try:
        path = pick(title, button, folder, kind, patterns)
    except (GLib.Error, RuntimeError) as e:
        print(f"couldn't pick a file: {getattr(e, 'message', e)}", file=sys.stderr)
        return 1
    if path:
        print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
