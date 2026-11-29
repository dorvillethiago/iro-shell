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



def gif(frames, palette=True, extension=True):
    """A minimal GIF with that many frames."""
    out = b"GIF89a" + b"\x01\0\x01\0" + (b"\x80" if palette else b"\0") + b"\0\0" + (b"\0" * 6 if palette else b"")
    for _ in range(frames):
        out += (b"\x21\xf9\x04\0\x05\0\0\0" if extension else b"")
        out += b"\x2c" + b"\0\0\0\0\x01\0\x01\0" + (b"\0" if palette else b"\x80" + b"\0" * 6)
        out += b"\x02" + b"\x02\x44\x2c" + b"\0"   # the data holds the byte that starts a frame
    return out + b"\x3b"


def webp(flags, kind=b"VP8X"):
    return b"RIFF" + b"\x20\0\0\0" + b"WEBP" + kind + b"\x0a\0\0\0" + bytes([flags]) + b"\0" * 9


class FolderCase(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.mod.ensure_dirs()

    def put(self, name, data=b"x"):
        path = pathlib.Path(self.mod.WALLPAPER_DIR, name)
        path.write_bytes(data)
        return str(path)


class AnimationTests(FolderCase):
    def animated(self, name, data):
        return self.mod.is_animated(self.put(name, data))

    def test_gifs_with_several_frames_are_animated(self):
        for palette in (True, False):
            for extension in (True, False):
                for frames, want in ((0, False), (1, False), (2, True), (30, True)):
                    self.assertIs(self.animated("a.gif", gif(frames, palette, extension)), want,
                                  (palette, extension, frames))

    def test_broken_gifs_are_not(self):
        whole = gif(3)
        for end in range(0, whole.index(b"\x2c", whole.index(b"\x2c") + 14)):
            self.assertIs(self.animated("a.gif", whole[:end]), False, end)
        self.assertIs(self.animated("a.gif", b"not a gif" * 20), False)

    def test_webps_with_the_animation_flag_are_animated(self):
        self.assertIs(self.animated("a.webp", webp(0x02)), True)
        self.assertIs(self.animated("a.webp", webp(0x12)), True)
        for data in (webp(0x10), webp(0x02, b"VP8L"), webp(0x02)[:20], b"", b"RIFF"):
            self.assertIs(self.animated("a.webp", data), False, data)

    def test_other_files_are_not(self):
        for name in ("a.png", "a.jpg", "a.mp4"):
            self.assertIs(self.animated(name, gif(3)), False, name)
        self.assertIs(self.mod.is_animated("/does/not/exist.gif"), False)

    def test_one_shown_as_a_still_is_not(self):
        big = webp(0x02) + b"\0" * (6 * 1024 * 1024)
        self.assertIs(self.animated("a.webp", big), True)
        self.put("a-Still.png")
        self.assertIs(self.animated("a.webp", big), False)

    def test_the_list_says_what_is_animated(self):
        self.put("moves.gif", gif(2))
        self.put("still.gif", gif(1))
        with mock.patch.object(self.mod, "_ffmpeg_to_file", return_value=False):
            items = self.mod.list_wallpapers_data()["wallpapers"]
        self.assertEqual({w["name"]: w["animated"] for w in items}, {"moves": True, "still": False})


class ThumbnailTests(FolderCase):
    def ffmpeg(self, works):
        """Stands in for ffmpeg; `works(args)` decides whether it makes the file."""
        calls = []

        def fake(args, dest, timeout):
            calls.append(args)
            if works(args):
                pathlib.Path(dest).write_bytes(b"jpg")
                return True
            return False
        patch = mock.patch.object(self.mod, "_ffmpeg_to_file", fake)
        patch.start()
        self.addCleanup(patch.stop)
        return calls

    def test_one_second_in(self):
        calls = self.ffmpeg(lambda args: True)
        self.assertTrue(self.mod.get_thumbnail(self.put("a.gif")).endswith("a.gif.jpg"))
        self.assertEqual([c[:2] for c in calls], [["-ss", "00:00:01"]])

    def test_the_first_frame_if_it_is_shorter(self):
        self.ffmpeg(lambda args: "-ss" not in args)
        self.assertTrue(self.mod.get_thumbnail(self.put("a.gif")).endswith("a.gif.jpg"))

    def test_the_file_itself_if_there_is_none(self):
        self.ffmpeg(lambda args: False)
        path = self.put("a.gif")
        self.assertEqual(self.mod.get_thumbnail(path), path)

    def test_made_again_only_when_the_file_is_newer(self):
        calls = self.ffmpeg(lambda args: True)
        path = self.put("a.gif")
        thumb = self.mod.get_thumbnail(path)
        self.mod.get_thumbnail(path)
        self.assertEqual(len(calls), 1)
        os.utime(path, (os.stat(thumb).st_mtime + 10,) * 2)
        self.mod.get_thumbnail(path)
        self.assertEqual(len(calls), 2)


class SettleTests(FolderCase):
    def wait(self, changes, limit=60.0):
        """Runs wait_until_settled with a fake clock; `changes` run one per pause."""
        now, pauses = [0.0], []

        def sleep(seconds):
            now[0] += seconds
            pauses.append(seconds)
            if changes:
                changes.pop(0)()
        with mock.patch.object(self.mod.time, "sleep", sleep), mock.patch.object(self.mod.time, "monotonic", lambda: now[0]):
            return self.mod.wait_until_settled(limit=limit), len(pauses)

    def test_a_quiet_folder_takes_one_look(self):
        self.put("a.png")
        self.assertEqual(self.wait([]), (True, 1))

    def test_waits_while_a_file_grows(self):
        self.put("a.png")
        grow = [lambda n=n: self.put("a.png", b"x" * n) for n in (10, 20, 30)]
        self.assertEqual(self.wait(grow), (True, 4))

    def test_waits_for_a_file_that_appears_or_goes(self):
        self.put("a.png")
        self.assertEqual(self.wait([lambda: self.put("b.png")]), (True, 2))
        self.assertEqual(self.wait([lambda: os.remove(os.path.join(self.mod.WALLPAPER_DIR, "b.png"))]), (True, 2))

    def test_gives_up_after_a_while(self):
        grow = [lambda n=n: self.put("a.png", b"x" * n) for n in range(1, 50)]
        settled, pauses = self.wait(grow, limit=7.0)
        self.assertIs(settled, False)
        self.assertLessEqual(pauses, 11)


if __name__ == "__main__":
    unittest.main()
