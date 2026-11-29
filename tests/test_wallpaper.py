"""Tests for theme/wallpaper.py default-wallpaper fallback."""
import importlib.util
import os
import pathlib
import tempfile
import unittest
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
        d = pathlib.Path(self.home, "Wallpapers")
        d.mkdir()
        (d / "mine.jpg").write_bytes(b"x")
        self.assertEqual(self.mod.get_active_wallpaper(), str(d / "mine.jpg"))

    def test_no_tree_mp4_reference(self):
        self.assertNotIn('"Tree.mp4"', SCRIPT.read_text())  # no hard-coded fallback literal


class WallpaperBinaryTests(unittest.TestCase):
    def _load_with_path(self, names):
        home = tempfile.mkdtemp(prefix="user name ")
        bindir = pathlib.Path(home, "bin")
        bindir.mkdir()
        for n in names:
            f = bindir / n
            f.write_text("#!/bin/sh\n")
            f.chmod(0o755)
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


class ThemeScriptSourceTests(unittest.TestCase):
    def test_no_tree_mp4_anywhere_in_theme_scripts(self):
        for f in ("apply.py", "wallpaper.py"):
            self.assertNotIn("Tree.mp4", (SCRIPT.parent / f).read_text().replace("Tree.mp4.jpg for Tree.webp", ""))


class AccentFallbackTests(unittest.TestCase):
    def test_unreadable_siblings_end_in_default_color(self):
        home = tempfile.mkdtemp(prefix="user name ")
        mod = load(home)
        d = pathlib.Path(home, "Wallpapers")
        d.mkdir()
        for name in ("foo.png", "foo-2.png", "foo-3.png"):
            (d / name).write_bytes(b"junk")
        self.assertEqual(mod.extract_accent_color(str(d / "foo.png")), "#90d5ff")


class AccentColorTests(unittest.TestCase):
    PIXELS = 48 * 48

    def accent(self, pixels):
        home = tempfile.mkdtemp(prefix="user name ")
        mod = load(home)
        image = pathlib.Path(home, "image.png")
        image.write_bytes(b"x")
        with mock.patch.object(mod, "_sample_pixels", return_value=bytes(c for p in pixels for c in p)):
            return mod.extract_accent_color(str(image))

    def greys(self, count):
        return [(v, v, v) for v in (40 + i % 180 for i in range(count))]

    def test_grey_image_gets_the_neutral_accent(self):
        self.assertEqual(self.accent(self.greys(self.PIXELS)), "#e0e0e0")

    def test_faint_tint_gets_the_neutral_accent(self):
        self.assertEqual(self.accent([(100, 108, 123)] * self.PIXELS), "#e0e0e0")  # strength 23

    def test_tint_at_the_cutoff_keeps_its_color(self):
        self.assertNotEqual(self.accent([(100, 108, 124)] * self.PIXELS), "#e0e0e0")  # strength 24

    def test_small_colorful_detail_sets_the_accent(self):
        detail = self.PIXELS * 2 // 100
        accent = self.accent(self.greys(self.PIXELS - detail) + [(40, 80, 200)] * detail)
        r, g, b = (int(accent[i:i + 2], 16) for i in (1, 3, 5))
        self.assertGreater(b - max(r, g), 40, accent)

    def test_stray_colored_pixels_do_not(self):
        self.assertEqual(self.accent(self.greys(self.PIXELS - 10) + [(255, 0, 0)] * 10), "#e0e0e0")


class FfmpegOutputTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.video = pathlib.Path(self.home, "clip.mp4")
        self.video.write_bytes(b"x")
        self.cache = pathlib.Path(self.mod.WALLPAPER_CACHE)

    def run_with_ffmpeg(self, exit_code):
        """Calls get_thumbnail with an ffmpeg that writes its output file, then exits."""
        bindir = pathlib.Path(self.home, "bin")
        bindir.mkdir(exist_ok=True)
        fake = bindir / "ffmpeg"
        fake.write_text(f'#!/bin/sh\nfor last; do :; done\nprintf data >"$last"\nexit {exit_code}\n')
        fake.chmod(0o755)
        with mock.patch.dict(os.environ, {"PATH": f"{bindir}:/usr/bin:/bin"}):
            return self.mod.get_thumbnail(str(self.video))

    def test_failed_run_leaves_no_thumbnail(self):
        self.assertEqual(self.run_with_ffmpeg(1), str(self.video))
        self.assertEqual(list(self.cache.iterdir()), [])

    def test_finished_run_is_kept(self):
        thumb = pathlib.Path(self.run_with_ffmpeg(0))
        self.assertEqual(thumb, self.cache / "clip.mp4.jpg")
        self.assertEqual(list(self.cache.iterdir()), [thumb])


if __name__ == "__main__":
    unittest.main()
