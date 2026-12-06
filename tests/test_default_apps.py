"""default-apps.py, with a stand-in for Gio and notify-send."""
import configparser
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "quickshell/.config/quickshell/scripts/default-apps.py"
# Apps come from apps.json: id -> {cat, types, hidden}. Defaults live in defaults.json.
GI = '''
import json, os
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def load(name):
    with open(os.path.join(HERE, name)) as f:
        return json.load(f)
def log(text):
    with open(os.path.join(HERE, "log"), "a") as f:
        f.write(text + "\\n")
class GLib:
    class Error(Exception): pass
class App:
    def __init__(self, id, d): self.id, self.d = id, d
    def get_id(self): return self.id
    def get_name(self): return self.d.get("name", self.id.split(".")[0])
    def get_icon(self): return None
    def get_categories(self): return self.d.get("cat")
    def get_supported_types(self): return self.d.get("types")
    def get_boolean(self, key): return self.d.get(key, False)
    def should_show(self): return not self.d.get("hidden")
    def launch(self, files, context):
        if self.d.get("broken"): raise GLib.Error("no such program")
        log("launched " + self.id)
    def set_as_default_for_type(self, mime):
        log("set " + mime)
        if os.path.exists(os.path.join(HERE, "overridden")): return
        defaults = load("defaults.json")
        defaults[mime] = self.id
        with open(os.path.join(HERE, "defaults.json"), "w") as f:
            json.dump(defaults, f)
class Bus:
    def flush_sync(self, cancel): log("flushed")
class Gio:
    class BusType: SESSION = 1
    bus_get_sync = staticmethod(lambda kind, cancel: Bus())
    class AppInfo:
        @staticmethod
        def get_all(): return [App(i, d) for i, d in load("apps.json").items()]
        @staticmethod
        def get_recommended_for_type(mime): return [a for a in Gio.AppInfo.get_all() if mime in (a.get_supported_types() or []) and not a.d.get("uncached")]
        @staticmethod
        def get_default_for_type(mime, uris):
            name = load("defaults.json").get(mime)
            return next((a for a in Gio.AppInfo.get_all() if a.id == name), None)
'''
HTTPS = "x-scheme-handler/https"
APPS = {
    "zen.desktop": {"name": "Zen", "cat": "Network;WebBrowser;", "types": [HTTPS, "application/pdf"]},
    "fox.desktop": {"name": "fox", "cat": "Network;WebBrowser;", "types": [HTTPS]},
    "meet.desktop": {"cat": "Network;", "types": [HTTPS]},
    "gone.desktop": {"cat": "WebBrowser;", "types": [HTTPS], "hidden": True},
    "Alacritty.desktop": {"cat": "System;TerminalEmulator;"},
    "foot.desktop": {"cat": "System;TerminalEmulator;"},
    "edit.desktop": {"cat": "Utility;", "types": ["text/plain", "text/x-python", "text/html", "image/png"]},
}


class DefaultAppsTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        (self.root / "gi").mkdir()
        (self.root / "gi/__init__.py").touch()
        (self.root / "gi/repository.py").write_text(GI)
        (self.root / "apps.json").write_text(json.dumps(APPS))
        (self.root / "defaults.json").write_text(json.dumps({HTTPS: "fox.desktop"}))
        (self.root / "log").touch()
        notify = self.root / "notify-send"
        notify.write_text(f'#!/bin/sh\necho "notified $1" >>"{self.root}/log"\n')
        notify.chmod(0o755)
        self.config = self.root / "user config"
        self.terminals = self.config / "xdg-terminals.list"

    def run_script(self, *args):
        env = {**os.environ, "PYTHONPATH": str(self.root), "PYTHONDONTWRITEBYTECODE": "1",
               "XDG_CONFIG_HOME": str(self.config), "PATH": str(self.root)}
        return subprocess.run([sys.executable, str(SCRIPT), *args], env=env, capture_output=True, text=True)

    def log(self):
        return (self.root / "log").read_text().splitlines()

    def kind(self, name, *args):
        r = self.run_script(*(args or ["list"]))
        self.assertEqual(r.returncode, 0, r.stderr)
        k = next(k for k in json.loads(r.stdout) if k["kind"] == name)
        return k["current"], [a["id"] for a in k["apps"]]

    def defaults(self, **apps):
        (self.root / "defaults.json").write_text(json.dumps(apps))

    def change(self, name, **values):
        (self.root / "apps.json").write_text(json.dumps({**APPS, name: {**APPS[name], **values}}))

    def test_lists_visible_apps_of_the_category_by_name(self):
        self.assertEqual(self.kind("browser"), ("fox.desktop", ["fox.desktop", "zen.desktop"]))
        self.assertEqual(self.kind("mail"), ("", []))

    def test_the_current_app_is_listed_even_when_it_is_unusual(self):
        self.defaults(**{HTTPS: "meet.desktop"})
        self.assertEqual(self.kind("browser"), ("meet.desktop", ["fox.desktop", "meet.desktop", "zen.desktop"]))

    def test_setting_the_browser_sets_everything_it_opens_and_nothing_else(self):
        self.assertEqual(self.kind("browser", "set", "browser", "zen.desktop")[0], "zen.desktop")
        self.assertEqual(self.log(), ["set x-scheme-handler/https", "set x-scheme-handler/http", "set text/html", "set application/xhtml+xml"])

    def test_setting_the_text_editor_leaves_web_pages_and_images_alone(self):
        self.kind("text", "set", "text", "edit.desktop")
        self.assertEqual(self.log(), ["set text/plain", "set text/x-python"])

    def test_an_app_that_is_not_a_choice_is_refused(self):
        for kind, name in (("browser", "meet.desktop"), ("browser", "nope.desktop"), ("terminal", "fox.desktop")):
            r = self.run_script("set", kind, name)
            self.assertEqual(r.returncode, 1)
            self.assertTrue(r.stderr.startswith("Error:") and len(r.stderr.splitlines()) == 1, r.stderr)
        self.assertEqual(self.log(), [])
        self.assertFalse(self.terminals.exists())

    def test_says_so_when_another_file_decides(self):
        (self.root / "overridden").touch()
        r = self.run_script("set", "browser", "zen.desktop")
        self.assertEqual(r.returncode, 1)
        self.assertIn("another file", r.stderr)

    def test_a_terminal_program_is_offered_only_if_something_can_start_it(self):
        self.change("edit.desktop", Terminal=True)
        self.assertEqual(self.kind("text"), ("", []))
        starter = self.root / "xdg-terminal-exec"
        starter.write_text("#!/bin/sh\n")
        starter.chmod(0o755)
        self.assertEqual(self.kind("text"), ("", ["edit.desktop"]))

    def test_unknown_kinds_and_commands(self):
        self.assertEqual(self.run_script("set", "nope", "x").returncode, 1)
        self.assertEqual(self.run_script("check", "nope").returncode, 1)
        self.assertEqual(self.run_script("open", "nope").returncode, 2)
        self.assertEqual(self.run_script().returncode, 2)

    def test_the_terminal_is_alacritty_until_one_is_chosen(self):
        self.assertEqual(self.kind("terminal"), ("Alacritty.desktop", ["Alacritty.desktop", "foot.desktop"]))
        self.assertEqual(self.kind("terminal", "set", "terminal", "foot.desktop")[0], "foot.desktop")
        self.assertEqual(self.terminals.read_text(), "foot.desktop\n")

    def test_the_terminal_list_skips_what_is_not_an_installed_app(self):
        self.config.mkdir()
        self.terminals.write_text("# mine\n-Alacritty.desktop\nuninstalled.desktop\nfoot.desktop:new-window\n")
        self.assertEqual(self.kind("terminal")[0], "foot.desktop")

    def test_choosing_a_terminal_keeps_the_other_lines_and_a_link(self):
        self.config.mkdir()
        real = self.root / "real.list"
        real.write_text("# mine\nAlacritty.desktop\nfoot.desktop:new-window\n")
        real.chmod(0o640)
        self.terminals.symlink_to(real)
        self.run_script("set", "terminal", "foot.desktop")
        self.assertTrue(self.terminals.is_symlink())
        self.assertEqual(real.read_text(), "foot.desktop\n# mine\nAlacritty.desktop\n")
        self.assertEqual(real.stat().st_mode & 0o777, 0o640)
        self.assertEqual(list(self.root.glob(".xdg-terminals*")), [])

    def test_opens_the_default(self):
        self.assertEqual(self.run_script("open", "browser").returncode, 0)
        self.assertEqual(self.log(), ["launched fox.desktop", "flushed"])

    def test_says_so_when_there_is_nothing_to_open(self):
        self.assertEqual(self.run_script("open", "files").returncode, 1)
        self.assertEqual(self.log(), ["notified No file manager found"])

    def test_says_so_when_it_does_not_start(self):
        self.change("fox.desktop", broken=True)
        self.assertEqual(self.run_script("open", "browser").returncode, 1)
        self.assertEqual(self.log(), ["notified The web browser didn't open"])

    def test_a_terminal_that_does_not_start_fails_quietly_for_the_fallback(self):
        self.change("Alacritty.desktop", broken=True)
        self.assertEqual(self.run_script("open", "terminal").returncode, 1)
        self.assertEqual(self.log(), [])

    def test_check_only_looks(self):
        r = self.run_script("check", "browser")
        self.assertEqual((r.returncode, r.stdout), (0, "fox.desktop\n"))
        self.assertEqual(self.run_script("check", "files").returncode, 1)
        self.assertEqual(self.log(), [])

    def test_an_app_missing_from_the_mime_cache_is_still_a_choice(self):
        self.change("zen.desktop", uncached=True)
        self.assertEqual(self.kind("browser"), ("fox.desktop", ["fox.desktop", "zen.desktop"]))
        self.assertEqual(self.kind("browser", "set", "browser", "zen.desktop")[0], "zen.desktop")

    def test_the_shipped_yazi_is_a_files_choice_beside_nautilus_and_the_default(self):
        """Super+E opens the Files choice. Yazi runs in Alacritty itself, so it is offered even without a GLib terminal."""
        repo = Path(__file__).parent.parent
        entry = configparser.ConfigParser(interpolation=None)
        entry.read(repo / "apps/.local/share/applications/yazi.desktop")
        d = entry["Desktop Entry"]
        yazi = {"name": d["Name"], "cat": d["Categories"], "types": d["MimeType"].strip(";").split(";"),
                "Terminal": d.getboolean("Terminal")}
        nautilus = {"name": "Files", "cat": "GNOME;Utility;Core;FileManager;", "types": ["inode/directory"]}
        (self.root / "apps.json").write_text(json.dumps({**APPS, "yazi.desktop": yazi, "org.gnome.Nautilus.desktop": nautilus}))
        shipped = (repo / "apps/.local/share/applications/niri-mimeapps.list").read_text()
        self.assertIn("inode/directory=yazi.desktop", shipped.splitlines())
        # Offered while Nautilus is the default (the current app is always listed, so not the other way round).
        self.defaults(**{"inode/directory": "org.gnome.Nautilus.desktop"})
        self.assertEqual(self.kind("files"), ("org.gnome.Nautilus.desktop", ["org.gnome.Nautilus.desktop", "yazi.desktop"]))
        self.assertEqual(self.kind("files", "set", "files", "yazi.desktop")[0], "yazi.desktop")
