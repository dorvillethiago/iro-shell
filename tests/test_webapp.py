"""Tests for webapps/.local/bin/webapp (no network)."""
import importlib.machinery
import http.server
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "webapps/.local/bin/webapp"
# Loading the script must not leave __pycache__ inside a stow package.
sys.dont_write_bytecode = True


def load(home):
    env = {"HOME": home, "XDG_CONFIG_HOME": f"{home}/.config", "XDG_DATA_HOME": f"{home}/.local/share"}
    with mock.patch.dict(os.environ, env):
        loader = importlib.machinery.SourceFileLoader("webapp_mod", str(SCRIPT))
        spec = importlib.util.spec_from_loader("webapp_mod", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
    return mod


PNG = b"\x89PNG" + b"0" * 200


class IconTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.src = pathlib.Path(self.home, "i.png")
        self.src.write_bytes(PNG)
        self.old = pathlib.Path(self.mod.install_icon("demo", "https://a.example", str(self.src)))

    def test_failed_fetch_keeps_icon(self):
        with mock.patch.object(self.mod, "_fetch", side_effect=OSError("offline")):
            self.assertIsNone(self.mod.install_icon("demo", "https://a.example"))
        self.assertEqual(self.old.read_bytes(), PNG)

    def test_missing_source_file_keeps_icon(self):
        with self.assertRaises(SystemExit):
            self.mod.install_icon("demo", "https://a.example", f"{self.home}/nope.png")
        self.assertTrue(self.old.is_file())

    def test_new_format_replaces_old_icon(self):
        svg = pathlib.Path(self.home, "i.svg")
        svg.write_text("<svg/>")
        new = self.mod.install_icon("demo", "https://a.example", str(svg))
        self.assertEqual([str(p) for p in self.mod.ICONS_DIR.iterdir()], [new])

    def test_reinstalling_from_the_stored_icon(self):
        self.mod.install_icon("demo", "https://a.example", str(self.old))
        self.assertEqual(self.old.read_bytes(), PNG)


def decode_exec(value):
    """Splits an Exec= value as the Desktop Entry spec describes."""
    value = value.replace("\\\\", "\\")  # string-value escape, applied first
    args = []
    for quoted, bare in re.findall(r'"((?:\\.|[^"\\])*)"|([^\s"]+)', value):
        arg = re.sub(r'\\(["`$\\])', r"\1", quoted) if quoted else bare
        args.append(arg.replace("%%", "%"))
    return args


class ExecLineTests(unittest.TestCase):
    def test_awkward_script_paths_survive_the_exec_line(self):
        for folder in ("plain", "with space", "it's", 'dq"uote', "dollar$x", "per%cent", "back\\slash", "a&b;(c)`d"):
            path = f"/home/{folder}/.local/bin/webapp"
            mod = load(tempfile.mkdtemp())
            with mock.patch.object(mod, "self_path", return_value=path):
                mod.write_desktop("chat", {"url": "https://chat.example.com"})
            (line,) = [x for x in mod.desktop_path("chat").read_text().splitlines() if x.startswith("Exec=")]
            self.assertEqual(decode_exec(line.removeprefix("Exec=")), [path, "open", "chat"], line)

    def test_ordinary_path_is_left_bare(self):
        mod = load(tempfile.mkdtemp())
        self.assertEqual(mod.exec_arg("/home/me/.local/bin/webapp"), "/home/me/.local/bin/webapp")


class CommandTests(unittest.TestCase):
    """Runs the real CLI in a temp HOME. The browser and niri are stand-ins; nothing is fetched."""

    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        self.data = self.home / ".local/share/webapps"
        self.apps = self.home / ".local/share/applications"
        self.defaults = self.home / ".config/webapps/defaults.json"
        self.defaults.parent.mkdir(parents=True)
        self.defaults.write_text(json.dumps({"apps": {"chat": {"title": "Chat", "url": "https://chat.example.com"}}}))
        bindir = self.home / "bin"
        bindir.mkdir()
        self.log = self.home / "calls.log"
        for name, body in (("browser", f"""echo "browser $*" >>'{self.log}'"""),
                           ("niri", f"""case "$*" in
  "msg --json windows") cat "$HOME/windows.json" 2>/dev/null || echo '[]' ;;
  *) echo "niri $*" >>'{self.log}' ;;
esac""")):
            f = bindir / name
            f.write_text(f"#!/bin/sh\n{body}\n")
            f.chmod(0o755)
        self.env = {"HOME": str(self.home), "PATH": f"{bindir}:/usr/bin:/bin", "NIRI_SOCKET": "fake",
                    "WEBAPP_BROWSER": str(bindir / "browser"), "PYTHONDONTWRITEBYTECODE": "1"}

    def webapp(self, *args, status=0):
        res = subprocess.run(["python3", str(SCRIPT), *args], env=self.env, capture_output=True, text=True)
        self.assertEqual(res.returncode, status, f"{args}: {res.stdout}{res.stderr}")
        return res

    def listed(self):
        return {row["name"]: row for row in json.loads(self.webapp("list", "--json").stdout)}

    def desktop(self, name):
        return self.apps / f"webapp-{name}.desktop"

    def calls(self, expect):
        """The log, waiting briefly: `open` starts the browser without waiting for it."""
        for _ in range(50):
            text = self.log.read_text() if self.log.exists() else ""
            if expect in text:
                break
            time.sleep(0.1)
        return text

    def test_add_creates_entry_and_registry(self):
        self.webapp("add", "Mail", "mail.example.com/inbox", "--no-icon", "--title", "My Mail")
        entry = self.desktop("mail").read_text()
        self.assertIn("Name=My Mail\n", entry)
        self.assertIn("Comment=https://mail.example.com/inbox\n", entry)
        self.assertIn("StartupWMClass=chrome-mail.example.com__inbox-Default\n", entry)
        self.assertIn(" open mail\n", entry)
        self.assertEqual(self.listed()["mail"]["source"], "user")

    def test_add_rejects_bad_input(self):
        for name, url in (("bad name", "example.com"), ("ok", "ftp://example.com"), ("ok", "nodomain")):
            self.webapp("add", name, url, "--no-icon", status=1)
        self.assertEqual(list(self.listed()), ["chat"])

    def test_replacing_needs_force(self):
        self.webapp("add", "mail", "a.example.com", "--no-icon")
        self.webapp("add", "mail", "b.example.com", "--no-icon", status=1)
        self.assertEqual(self.listed()["mail"]["url"], "https://a.example.com")
        self.webapp("add", "mail", "b.example.com", "--no-icon", "--force")
        self.assertEqual(self.listed()["mail"]["url"], "https://b.example.com")

    def test_remove_user_app(self):
        self.webapp("add", "mail", "a.example.com", "--no-icon")
        self.webapp("remove", "mail")
        self.assertNotIn("mail", self.listed())
        self.assertFalse(self.desktop("mail").exists())
        self.webapp("remove", "mail", status=1)

    def test_removing_a_default_leaves_tracked_file_alone(self):
        before = self.defaults.read_text()
        self.webapp("remove", "chat")
        self.assertEqual(self.defaults.read_text(), before)
        self.assertEqual(self.listed(), {})
        self.webapp("sync", "--no-icons")  # must not bring it back
        self.assertFalse(self.desktop("chat").exists())

    def test_purge_deletes_isolated_profile(self):
        self.webapp("add", "work", "a.example.com", "--no-icon", "--isolated")
        profile = self.data / "profiles/work"
        profile.mkdir(parents=True)
        self.webapp("remove", "work", "--purge")
        self.assertFalse(profile.exists())

    def test_purge_keeps_shared_profile_while_in_use(self):
        self.webapp("add", "mail", "a.example.com", "--no-icon")
        shared = self.data / "profiles/shared"
        shared.mkdir(parents=True)
        self.webapp("remove", "mail", "--purge")
        self.assertTrue(shared.exists())  # the default "chat" app still uses it
        self.webapp("remove", "chat", "--purge")
        self.assertFalse(shared.exists())

    def test_sync_adds_defaults_and_drops_stale_entries(self):
        self.apps.mkdir(parents=True)
        self.desktop("gone").write_text("[Desktop Entry]\n")
        other = self.apps / "unrelated.desktop"
        other.write_text("[Desktop Entry]\n")
        self.webapp("sync", "--no-icons")
        self.assertTrue(self.desktop("chat").exists())
        self.assertFalse(self.desktop("gone").exists())
        self.assertTrue(other.exists())

    def test_open_starts_browser_with_the_app(self):
        self.webapp("open", "chat")
        call = self.calls("browser ")
        self.assertIn("--app=https://chat.example.com", call)
        self.assertIn(f"--user-data-dir={self.data}/profiles/shared", call)
        self.assertTrue(self.desktop("chat").exists())  # created if it was missing

    def test_open_focuses_a_running_window(self):
        (self.home / "windows.json").write_text(json.dumps([{"id": 42, "app_id": "chrome-chat.example.com__-Default"}]))
        self.assertTrue(self.listed()["chat"]["running"])
        self.webapp("open", "chat")
        self.assertEqual(self.calls("focus-window").strip(), "niri msg action focus-window --id 42")

    def test_commands_run_during_a_slow_add_are_kept(self):
        asked, release = threading.Event(), threading.Event()

        class SlowIcon(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                asked.set()
                release.wait(20)
                self.send_response(404)
                self.end_headers()

            def log_message(self, *args):
                pass

        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), SlowIcon)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        env = dict(self.env, no_proxy="*")
        slow = subprocess.Popen(["python3", str(SCRIPT), "add", "slow", "a.example.com", "--icon",
                                 f"http://127.0.0.1:{server.server_port}/i.png"],
                                env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            self.assertTrue(asked.wait(10), "the slow add never fetched its icon")
            self.webapp("add", "quick", "b.example.com", "--no-icon")  # must not wait for the fetch
            self.webapp("remove", "chat")
        finally:
            release.set()
            slow.wait(30)
        self.assertEqual(sorted(self.listed()), ["quick", "slow"])

    def test_add_with_only_an_address_makes_a_free_name_and_says_it(self):
        self.assertTrue(self.webapp("add", "x.example.com", "--no-icon").stdout.startswith("added example-x: https://x.example.com\n"))
        self.assertTrue(self.webapp("add", "x.example.com/2", "--no-icon").stdout.startswith("added example-x-2: "))
        self.assertTrue(self.desktop("example-x-2").exists())
        self.webapp("add", "a", "b", "x.example.com", "--no-icon", status=2)

    def test_invalid_registry_is_reported_and_kept(self):
        self.data.mkdir(parents=True)
        (self.data / "apps.json").write_text("{broken")
        res = self.webapp("add", "mail", "a.example.com", "--no-icon", status=1)
        self.assertIn("invalid JSON", res.stderr)
        self.assertEqual((self.data / "apps.json").read_text(), "{broken")


class NameTests(unittest.TestCase):
    def test_a_name_comes_from_the_site(self):
        mod = load(tempfile.mkdtemp())
        for url, name in (("https://web.whatsapp.com", "whatsapp"), ("https://www.figma.com/files", "figma"),
                          ("https://mail.google.com", "google-mail"), ("https://app.notion.com", "notion"),
                          ("https://www.bbc.co.uk", "bbc"), ("http://localhost:8080", "localhost")):
            self.assertEqual(mod.name_for(url, None, {}), name, url)

    def test_a_title_names_it_and_a_taken_name_gets_a_number(self):
        mod = load(tempfile.mkdtemp())
        self.assertEqual(mod.name_for("https://x.example.com", "My Mail!", {}), "my-mail")
        self.assertEqual(mod.name_for("https://web.whatsapp.com", None, {"whatsapp": {}, "whatsapp-2": {}}), "whatsapp-3")


class FirefoxTests(CommandTests):
    """Apps on the Firefox engine: their own profile, toolbars hidden, the theme's CSS."""

    def setUp(self):
        super().setUp()
        self.defaults.write_text(json.dumps({"apps": {"chat": {"title": "Chat", "url": "https://chat.example.com", "engine": "firefox"}}}))
        fox = self.home / "bin/firefox"
        fox.write_text(f"""#!/bin/sh\necho "firefox $*" >>'{self.log}'\n""")
        fox.chmod(0o755)
        self.env["WEBAPP_FIREFOX"] = str(fox)
        self.profile = self.data / "firefox/chat"
        # Firefox's folder, without the live theme until a test installs it
        self.firefox_lib = self.home / "firefox-lib"
        self.firefox_lib.mkdir()
        self.env["WEBAPP_FIREFOX_LIBS"] = str(self.firefox_lib)

    def install_live_theme(self):
        (self.firefox_lib / "defaults/pref").mkdir(parents=True)
        (self.firefox_lib / "iro-webapps.cfg").write_text("// cfg\n")
        (self.firefox_lib / "defaults/pref/iro-webapps.js").write_text("// pref\n")

    def test_with_the_live_theme_profiles_link_no_css_and_old_links_go(self):
        self.webapp("open", "chat")
        self.assertTrue((self.profile / "chrome/userContent.css").is_symlink())
        own = self.profile / "chrome/userChrome.css"
        own.unlink()
        own.write_text("/* the user's own */\n")
        self.install_live_theme()
        self.webapp("sync")  # what the installer runs after putting the theme in Firefox's folder
        self.assertFalse((self.profile / "chrome/userContent.css").exists())
        self.assertEqual(own.read_text(), "/* the user's own */\n")
        self.webapp("open", "chat")
        self.assertFalse((self.profile / "chrome/userContent.css").exists())
        self.assertIn("toolkit.legacyUserProfileCustomizations.stylesheets", (self.profile / "user.js").read_text())

    def test_without_the_live_theme_sync_links_the_css_again(self):
        self.install_live_theme()
        self.webapp("open", "chat")
        self.assertFalse((self.profile / "chrome/userContent.css").exists())
        for f in self.firefox_lib.rglob("iro-webapps.*"):
            f.unlink()
        self.webapp("sync")
        self.assertTrue((self.profile / "chrome/userContent.css").is_symlink())

    def test_open_starts_firefox_in_the_apps_own_profile(self):
        self.webapp("open", "chat")
        call = self.calls("firefox ")
        self.assertIn(f"--profile {self.profile} --name webapp-chat https://chat.example.com", call)
        self.assertNotIn("browser ", call)
        self.assertIn("StartupWMClass=webapp-chat\n", self.desktop("chat").read_text())

    def test_the_profile_is_see_through_and_takes_the_themes_css(self):
        self.webapp("open", "chat")
        self.calls("firefox ")
        prefs = (self.profile / "user.js").read_text()
        for pref in ("browser.tabs.allow_transparent_browser", "widget.transparent-windows",
                     "toolkit.legacyUserProfileCustomizations.stylesheets"):
            self.assertIn(f'user_pref("{pref}", true);', prefs)
        theme = self.home / ".cache/theme/webapps"
        for sheet in ("userChrome.css", "userContent.css"):
            link = self.profile / "chrome" / sheet
            self.assertTrue(link.is_symlink(), sheet)  # Firefox ignores a file: @import in userContent.css
            self.assertEqual(pathlib.Path(os.readlink(link)), theme / sheet)

    def test_a_running_app_is_found_by_its_own_window(self):
        (self.home / "windows.json").write_text(json.dumps([{"id": 7, "app_id": "webapp-chat"}]))
        row = self.listed()["chat"]
        self.assertTrue(row["running"])
        self.assertEqual((row["engine"], row["isolated"]), ("firefox", True))
        self.webapp("open", "chat")
        self.assertEqual(self.calls("focus-window").strip(), "niri msg action focus-window --id 7")

    def test_purge_deletes_its_profile(self):
        self.profile.mkdir(parents=True)
        self.webapp("remove", "chat", "--purge")
        self.assertFalse(self.profile.exists())

    def test_add_can_pick_firefox(self):
        self.webapp("add", "mail", "a.example.com", "--no-icon", "--engine", "firefox")
        self.assertEqual(self.listed()["mail"]["engine"], "firefox")
        self.assertIn("StartupWMClass=webapp-mail\n", self.desktop("mail").read_text())

    # inherited tests about Chromium's shared profile don't apply to this default app
    test_open_starts_browser_with_the_app = test_open_focuses_a_running_window = None
    test_purge_keeps_shared_profile_while_in_use = None


if __name__ == "__main__":
    unittest.main()


class LiveThemeScriptTests(unittest.TestCase):
    """theme/firefox/iro-webapps.cfg runs inside Firefox, so only a live web app shows it
    working; this keeps it pointed at the folders webapp and the theme engine use."""

    def test_the_script_looks_where_profiles_and_the_themes_css_are(self):
        root = SCRIPT.parents[3]
        cfg = (root / "theme/firefox/iro.cfg").read_text()
        self.assertTrue(cfg.startswith("//"))  # Firefox skips the first line
        mod = load("/home/u")
        self.assertEqual(mod.FIREFOX_DIR, pathlib.Path("/home/u/.local/share/webapps/firefox"))
        self.assertIn('data + "/webapps/firefox/"', cfg)
        self.assertEqual(mod.THEME_CSS, pathlib.Path("/home/u/.cache/theme/webapps"))
        self.assertIn('home + "/.cache/theme/" + (zen ? "zen/" : "webapps/")', cfg)
        sys.path.insert(0, str(root / "theme"))
        try:
            import webapps
            import zen
        finally:
            sys.path.pop(0)
        self.assertEqual(webapps.CACHE, os.path.expanduser("~/.cache/theme/webapps"))
        for sheet in ("userChrome.css", "userContent.css"):
            self.assertIn(f'"{sheet}"', cfg)
        self.assertIn('Services.appinfo.name === "Zen"', cfg)
        self.assertIn("!zen && !profile.startsWith(webapps)", cfg, "in Firefox, web apps only; in Zen, every profile")
        self.assertEqual(zen.CACHE, os.path.expanduser("~/.cache/theme/zen"))
        for name in ("iro-webapps", "iro-zen"):
            pref = (root / f"theme/firefox/{name}.js").read_text()
            self.assertIn(f'pref("general.config.filename", "{name}.cfg");', pref)
