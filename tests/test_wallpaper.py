"""Tests for theme/wallpaper.py default-wallpaper fallback."""
import importlib.util, os, pathlib, tempfile, unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "theme/wallpaper.py"


def load(home):
    with mock.patch.dict(os.environ, {"HOME": home}):
        spec = importlib.util.spec_from_file_location("wallpaper_mod", SCRIPT)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
    return mod


class WallpaperDefaultTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)

    def test_default_wallpaper_is_shipped(self):
        self.assertTrue(os.path.isfile(self.mod.DEFAULT_WALLPAPER))
        self.assertEqual(self.mod.DEFAULT_WALLPAPER,
                         str(SCRIPT.parent.resolve() / "default-wallpaper.png"))

    def test_empty_wallpaper_dir_falls_back_to_default(self):
        os.makedirs(os.path.join(self.home, "Wallpapers"))
        self.assertEqual(self.mod.get_active_wallpaper(), self.mod.DEFAULT_WALLPAPER)

    def test_missing_wallpaper_dir_falls_back_to_default(self):
        self.assertEqual(self.mod.get_active_wallpaper(), self.mod.DEFAULT_WALLPAPER)

    def test_user_wallpaper_preferred_over_default(self):
        d = pathlib.Path(self.home, "Wallpapers"); d.mkdir()
        (d / "mine.jpg").write_bytes(b"x")
        self.assertEqual(self.mod.get_active_wallpaper(), str(d / "mine.jpg"))

    def test_no_tree_mp4_reference(self):
        self.assertNotIn('"Tree.mp4"', SCRIPT.read_text())  # no hard-coded fallback literal


class WallpaperBinaryTests(unittest.TestCase):
    def _load_with_path(self, names):
        home = tempfile.mkdtemp(prefix="user name ")
        bindir = pathlib.Path(home, "bin"); bindir.mkdir()
        for n in names:
            f = bindir / n; f.write_text("#!/bin/sh\n"); f.chmod(0o755)
        with mock.patch.dict(os.environ, {"PATH": str(bindir)}):
            return load(home)

    def test_prefers_awww(self):
        mod = self._load_with_path(["awww", "awww-daemon", "swww", "swww-daemon"])
        self.assertEqual((mod.WALL_BIN, mod.WALL_DAEMON), ("awww", "awww-daemon"))

    def test_falls_back_to_swww(self):
        mod = self._load_with_path(["swww", "swww-daemon"])
        self.assertEqual((mod.WALL_BIN, mod.WALL_DAEMON), ("swww", "swww-daemon"))

    def test_no_hardcoded_swww_commands(self):
        src = SCRIPT.read_text()
        self.assertNotIn('["swww"', src)
        self.assertNotIn('"swww-daemon", "--no-cache"', src)


class ApplyDefaultWallpaperTests(unittest.TestCase):
    def test_theme_json_defaults_to_shipped_wallpaper(self):
        import json, subprocess
        home = tempfile.mkdtemp(prefix="user name ")
        os.symlink(str(SCRIPT.parent.parent), os.path.join(home, "dotfiles"))
        env = dict(os.environ, HOME=home)
        subprocess.run(["python3", str(SCRIPT.parent / "apply.py")], env=env, check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        theme = json.load(open(os.path.join(home, ".cache/theme/theme.json")))
        self.assertEqual(os.path.realpath(theme["wallpaper"]),
                         str((SCRIPT.parent / "default-wallpaper.png").resolve()))

    def test_no_tree_mp4_anywhere_in_theme_scripts(self):
        for f in ("apply.py", "wallpaper.py"):
            self.assertNotIn("Tree.mp4", (SCRIPT.parent / f).read_text().replace("Tree.mp4.jpg for Tree.webp", ""))


class AccentFallbackTests(unittest.TestCase):
    def test_unreadable_siblings_end_in_default_color(self):
        home = tempfile.mkdtemp(prefix="user name ")
        mod = load(home)
        d = pathlib.Path(home, "Wallpapers"); d.mkdir()
        for name in ("foo.png", "foo-2.png", "foo-3.png"):
            (d / name).write_bytes(b"junk")
        self.assertEqual(mod.extract_accent_color(str(d / "foo.png")), "#90d5ff")


if __name__ == "__main__":
    unittest.main()
