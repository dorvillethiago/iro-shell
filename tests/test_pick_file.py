"""pick-file.py against a stand-in portal, on a message bus of its own. Needs PyGObject and dbus-run-session."""

import importlib.util
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "quickshell/.config/quickshell/scripts/pick-file.py"
# Answers one OpenFile with argv[1] (the response) and argv[2:] (uris), once it has said what it was asked
PORTAL = r'''
import json, subprocess, sys
from gi.repository import Gio, GLib
ASK = ["Choose", "Add", "/some where", "AppImages", "*.AppImage", "*.appimage"]
XML = """<node><interface name="org.freedesktop.portal.FileChooser"><method name="OpenFile">
<arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/>
</method></interface></node>"""
response, *uris = sys.argv[3:]
loop = GLib.MainLoop()
def called(bus, sender, path, interface, method, args, call):
    parent, title, options = args.unpack()
    options["current_folder"] = bytes(options["current_folder"]).decode()
    open(sys.argv[2], "w").write(json.dumps([title, options]))
    request = f"/org/freedesktop/portal/desktop/request/{sender[1:].replace('.', '_')}/{options['handle_token']}"
    # before the reply: the fastest answer there can be
    bus.emit_signal(sender, request, "org.freedesktop.portal.Request", "Response",
                    GLib.Variant("(ua{sv})", (int(response), {"uris": GLib.Variant("as", uris)} if uris else {})))
    call.return_value(GLib.Variant("(o)", (request,)))
def named(bus, name):
    bus.register_object("/org/freedesktop/portal/desktop", Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], called)
    done = subprocess.Popen([sys.executable, sys.argv[1], *ASK])
    GLib.child_watch_add(GLib.PRIORITY_DEFAULT, done.pid, lambda pid, status: (setattr(loop, "code", status), loop.quit()))
Gio.bus_own_name(Gio.BusType.SESSION, "org.freedesktop.portal.Desktop", 0, named, None, None)
loop.run()
sys.exit(1 if loop.code else 0)
'''


@unittest.skipUnless(importlib.util.find_spec("gi") and shutil.which("dbus-run-session"), "no PyGObject or dbus-run-session")
class PickFile(unittest.TestCase):
    def ask(self, *answer, portal_code=PORTAL):
        with tempfile.TemporaryDirectory() as tmp:
            portal, asked = pathlib.Path(tmp, "portal.py"), pathlib.Path(tmp, "asked")
            portal.write_text(portal_code)
            run = subprocess.run(["dbus-run-session", "--", sys.executable, str(portal), str(SCRIPT), str(asked), *answer],
                                 capture_output=True, text=True, timeout=20, check=False)
            return run.returncode, run.stdout, run.stderr, asked.read_text() if asked.exists() else ""

    def test_prints_the_path(self):
        code, out, err, asked = self.ask("0", "file:///home/x/My%20Apps/A%C3%A7%C3%A3o.AppImage")
        self.assertEqual((code, out), (0, "/home/x/My Apps/Ação.AppImage\n"), err)
        for part in ('"Choose"', '"accept_label": "Add"', '"current_folder": "/some where\\u0000"', '"AppImages", [[0, "*.AppImage"], [0, "*.appimage"]]'):
            self.assertIn(part, asked)

    def test_a_folder(self):
        code = PORTAL.replace('ASK = ["Choose"', 'ASK = ["--folder", "Where", "Here", "/some where"]\nOLD = ["Choose"')
        status, out, err, asked = self.ask("0", "file:///home/x/My%20Drive", portal_code=code)
        self.assertEqual((status, out), (0, "/home/x/My Drive\n"), err)
        self.assertIn('"directory": true', asked)
        self.assertNotIn("filters", asked)

    def test_closed_is_nothing_and_no_error(self):
        self.assertEqual(self.ask("1")[:2], (0, ""))

    def test_a_failure_is_said(self):
        code, out, err, _ = self.ask("2")
        self.assertEqual((code, out), (1, ""))
        self.assertIn("couldn't pick a file: the file picker failed", err)


if __name__ == "__main__":
    unittest.main()
