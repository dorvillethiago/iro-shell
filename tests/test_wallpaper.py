"""Tests for theme/wallpaper.py default-wallpaper fallback."""
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "theme/wallpaper.py"


def load(home):
    # Never the desktop's runtime folder: its PID file and lock belong to the real wallpaper.
    with mock.patch.dict(os.environ, {"HOME": home, "XDG_RUNTIME_DIR": home}):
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

    def test_a_near_white_highlight_does_not_pick_a_hue(self):
        # A black hole: blue-gray clouds, a blue glint, and a highlight one unit off white. To HLS,
        # #fffeff is a fully saturated magenta, and it used to win the accent over the clouds.
        clouds = [(79, 88, 104)] * (self.PIXELS - 60) + [(40, 80, 160)] * 50
        for highlight in ((255, 254, 255), (253, 255, 255), (2, 0, 2)):
            accent = self.accent(clouds + [highlight] * 10)
            r, g, b = (int(accent[i:i + 2], 16) for i in (1, 3, 5))
            self.assertGreater(b, max(r, g), f"blue, whatever the highlight: {highlight} gave {accent}")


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

    def test_the_list_marks_what_moves_but_shows_still(self):
        self.put("moves.gif", gif(2))
        self.put("one.gif", gif(1))
        self.put("film.mp4")
        self.put("photo.png")
        with mock.patch.object(self.mod, "_ffmpeg_to_file", return_value=False):
            items = self.mod.list_wallpapers_data()["wallpapers"]
        self.assertEqual({w["name"]: w["still"] for w in items},
                         {"moves": True, "one": False, "film": True, "photo": False})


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


# Stands in for swaybg: notes its arguments, ends on TERM, and by itself after 5 s.
FAKE_SWAYBG = """#!/bin/sh
echo "$*" >> "$HOME/swaybg.log"
trap 'exit 0' TERM
i=0; while [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
"""


class TriedTests(FolderCase):
    def tried(self, n: int, age: int) -> pathlib.Path:
        p = pathlib.Path(self.mod.TRY_DIR, f"wallhaven-t{n:05}.jpg")
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"x")
        os.utime(p, (1_700_000_000 - age, 1_700_000_000 - age))
        return p

    def test_the_last_few_tried_stay_after_another_replaces_them(self):
        tried = self.tried(0, 0)
        self.assertTrue(self.mod.set_wallpaper(str(tried), retheme=False, shown=True))
        self.assertTrue(self.mod.set_wallpaper(self.put("b.png"), retheme=False, shown=True))
        self.assertTrue(tried.exists(), "replaced, but still among the last tried")

    def test_beyond_the_last_few_the_oldest_tried_go_but_never_the_one_shown(self):
        kept = self.mod.TRIED_KEPT
        pictures = [self.tried(n, n * 10) for n in range(kept + 2)]   # t00000 the newest
        shown = pictures[-1]   # the oldest, shown again from the cache
        self.assertTrue(self.mod.set_wallpaper(str(shown), retheme=False, shown=True))
        left = sorted(os.listdir(self.mod.TRY_DIR))
        self.assertEqual(len(left), kept)
        self.assertIn(shown.name, left)
        self.assertEqual(left[:-1], [p.name for p in pictures[:kept - 1]], "the newest stay")


class SwaybgCase(FolderCase):
    """A stand-in swaybg on PATH, and this test's own runtime folder."""
    def setUp(self):
        super().setUp()
        self.bin = pathlib.Path(self.home, "bin")
        self.bin.mkdir()
        self.swaybg(FAKE_SWAYBG)
        env = mock.patch.dict(os.environ, {"PATH": f"{self.bin}:/usr/bin:/bin", "HOME": self.home, "XDG_RUNTIME_DIR": self.home})
        env.start()
        self.addCleanup(env.stop)
        os.environ.pop("NIRI_SOCKET", None)

    def swaybg(self, script):
        f = self.bin / "swaybg"
        f.write_text(script)
        f.chmod(0o755)

    def shown(self):
        log = pathlib.Path(self.home, "swaybg.log")
        return log.read_text().splitlines() if log.exists() else []

    def stop(self, pid):
        self.addCleanup(lambda: os.kill(pid, 15) if self.mod._alive(pid) else None)

    def started(self, *marker):
        """A swaybg we didn't start through show_wallpaper; `marker` makes it look like ours."""
        p = subprocess.Popen([*marker, str(self.bin / "swaybg")], env={**os.environ, **dict(m.split("=", 1) for m in marker[1:])})
        self.addCleanup(p.wait)
        self.addCleanup(lambda: p.poll() is None and p.terminate())
        for _ in range(40):
            if self.mod._alive(p.pid):
                break
            time.sleep(0.05)
        return p

    def ours_running(self):
        return [p for p in self.mod._pids("swaybg") if self.mod._alive(p) and self.mod._ours(p)]


class SwaybgTests(SwaybgCase):
    def test_never_the_desktops_pid_file(self):
        self.assertTrue(self.mod.PID_FILE.startswith(self.home), self.mod.PID_FILE)

    def test_shows_the_picture_and_replaces_the_one_before(self):
        a, b = self.put("a.png"), self.put("b.jpg")
        self.assertTrue(self.mod.show_wallpaper(a))
        first = self.mod._swaybg_pid()
        self.stop(first)
        self.assertEqual(self.shown(), [f"-o * -m fill -i {a}"])
        self.assertTrue(self.mod.show_wallpaper(b))
        second = self.mod._swaybg_pid()
        self.stop(second)
        self.assertNotEqual(first, second)
        for _ in range(20):
            if not self.mod._alive(first):
                break
            time.sleep(0.05)
        self.assertFalse(self.mod._alive(first), "the old one is stopped")
        self.assertTrue(self.mod._alive(second))

    def test_one_that_exits_at_once_is_not_shown(self):
        self.swaybg("#!/bin/sh\nexit 1\n")
        self.assertFalse(self.mod.show_wallpaper(self.put("a.png")))
        self.assertIsNone(self.mod._swaybg_pid())

    def test_a_stray_one_of_ours_is_stopped(self):
        stray = self.started("env", f"IRO_WALLPAPER={self.mod.PID_FILE}")
        self.assertTrue(self.mod.show_wallpaper(self.put("a.png")))
        self.stop(self.mod._swaybg_pid())
        stray.wait(3)
        self.assertEqual(self.ours_running(), [self.mod._swaybg_pid()])

    def test_someone_elses_swaybg_is_left_alone(self):
        theirs = self.started()
        other_home = self.started("env", "IRO_WALLPAPER=/elsewhere/iro-wallpaper.pid")
        self.assertTrue(self.mod.show_wallpaper(self.put("a.png")))
        self.stop(self.mod._swaybg_pid())
        time.sleep(0.2)
        self.assertIsNone(theirs.poll(), "a swaybg we didn't start")
        self.assertIsNone(other_home.poll(), "another wallpaper.py's, such as the desktop's while tests run")

    def test_two_at_once_leave_one(self):
        env = {**os.environ}
        runs = [subprocess.Popen([sys.executable, str(SCRIPT), "--show", self.put(n)], env=env) for n in ("a.png", "b.png")]
        for r in runs:
            r.wait(20)
        self.addCleanup(lambda: [os.kill(p, 15) for p in self.ours_running()])
        for _ in range(40):   # the stopped one ends within its 0.1 s sleep
            if len(self.ours_running()) == 1:
                break
            time.sleep(0.05)
        self.assertEqual(len(self.ours_running()), 1)
        self.assertEqual(self.ours_running(), [self.mod._swaybg_pid()])

    def test_a_pid_that_is_not_swaybg_is_left_alone(self):
        other = subprocess.Popen(["sleep", "5"])
        self.addCleanup(other.wait)
        self.addCleanup(other.kill)
        pathlib.Path(self.mod.PID_FILE).write_text(f"{other.pid}\n")
        self.assertIsNone(self.mod._swaybg_pid())
        self.assertTrue(self.mod.show_wallpaper(self.put("a.png")))
        self.stop(self.mod._swaybg_pid())
        time.sleep(0.1)
        self.assertIsNone(other.poll(), "a reused PID isn't stopped")

    def test_outside_niri_it_never_asks_niri(self):
        niri = self.bin / "niri"
        niri.write_text('#!/bin/sh\necho "$*" >> "$HOME/niri.log"\n')
        niri.chmod(0o755)
        self.assertTrue(self.mod.show_wallpaper(self.put("a.png")))
        self.stop(self.mod._swaybg_pid())
        log = pathlib.Path(self.home, "niri.log")
        self.assertNotIn("spawn", log.read_text() if log.exists() else "", "started by us, not through niri")


class ProcessTests(unittest.TestCase):
    def test_finds_this_users_processes_by_name_without_pgrep(self):
        mod = load(tempfile.mkdtemp())
        child = subprocess.Popen(["sleep", "5"])
        self.addCleanup(child.wait)
        self.addCleanup(child.kill)
        with mock.patch.dict(os.environ, {"PATH": "/nonexistent"}):
            self.assertIn(child.pid, mod._pids("sleep"))
            self.assertNotIn(os.getpid(), mod._pids("sleep"))
            self.assertEqual(mod._pids("no-such-program"), [])


class LoginTests(SwaybgCase):
    """--start: the shell fades the saved wallpaper in from black; without one, swaybg shows it."""

    def setUp(self):
        super().setUp()
        self.picture = self.put("saved.png")
        for name, value in (("get_active_wallpaper", self.picture), ("_screens", []), ("generate_blurred_backdrop", None),
                            ("generate_glass", None)):
            patch = mock.patch.object(self.mod, name, return_value=value)
            patch.start()
            self.addCleanup(patch.stop)

    def shell(self, answers_after):
        """A `qs` that fails its first `answers_after` calls, as a shell still loading does."""
        f = self.bin / "qs"
        f.write_text(f'''#!/bin/sh
echo "$*" >> "$HOME/qs.log"
[ "$(wc -l < "$HOME/qs.log")" -gt {answers_after} ]
''')
        f.chmod(0o755)

    def asked(self):
        log = pathlib.Path(self.home, "qs.log")
        return log.read_text().splitlines() if log.exists() else []

    def test_the_shell_fades_it_in_once_it_answers(self):
        self.shell(answers_after=3)
        self.mod.start_daemon()
        self.assertEqual(self.asked(), [f"ipc call wallpaper start {self.picture}"] * 4)
        self.assertEqual(self.shown(), [], "the shell starts swaybg after its fade")

    def test_without_a_shell_swaybg_shows_it(self):
        self.shell(answers_after=1000)
        self.mod.start_daemon(wait=0.3)
        self.stop(self.mod._swaybg_pid())
        self.assertGreater(len(self.asked()), 1, "asked again while it might still be loading")
        self.assertEqual(self.shown(), [f"-o * -m fill -i {self.picture}"])

    def test_with_a_swaybg_already_showing_the_shell_isnt_asked(self):
        self.shell(answers_after=0)
        self.assertTrue(self.mod.show_wallpaper(self.picture))
        self.stop(self.mod._swaybg_pid())
        self.mod.start_daemon()
        self.stop(self.mod._swaybg_pid())
        self.assertEqual(self.asked(), [], "fading in from black would blank what's shown")
        self.assertEqual(len(self.shown()), 2)


class ScreenCopyTests(FolderCase):
    SCREENS = [(2560, 1080), (3840, 2160)]

    def test_plans_keep_what_fill_shows_at_each_screens_size(self):
        plan = self.mod.screen_copy_plan
        self.assertEqual(plan((4000, 4000), self.SCREENS), (4000, 2250, 3840, 2160), "square: the 16:9 band")
        self.assertEqual(plan((4000, 6000), self.SCREENS), (4000, 2250, 3840, 2160), "tall: the same band")
        self.assertEqual(plan((9600, 5400), self.SCREENS), (9600, 5400, 3840, 2160), "wide enough: only scaled")
        self.assertEqual(plan((7680, 1080), [(2560, 1080)]), (2560, 1080, 2560, 1080), "a panorama: the middle")
        for small in ((3440, 1440), (3840, 2160), (1920, 1080)):
            self.assertIsNone(plan(small, self.SCREENS), small)
        self.assertIsNone(plan((4000, 4000), []), "no screens known")

    def test_the_list_shows_a_copy_once_it_is_made(self):
        big = self.put("big.png")
        self.put("small.png")
        sizes = {big: (4000, 4000)}
        spawned = []
        with mock.patch.object(self.mod, "_screens", return_value=self.SCREENS), \
             mock.patch.object(self.mod, "_picture_size", side_effect=lambda p: sizes.get(p, (1920, 1080))), \
             mock.patch.object(self.mod, "_ffmpeg_to_file", return_value=False), \
             mock.patch.object(self.mod.subprocess, "Popen", side_effect=lambda *a, **k: spawned.append(a[0])):
            shown = {w["name"]: w["display"] for w in self.mod.list_wallpapers_data()["wallpapers"]}
            self.assertEqual(shown, {"big": big, "small": self.mod.WALLPAPER_DIR + "/small.png"})
            self.assertTrue(any("--prepare" in c for c in spawned), "the missing copy is made afterwards")
            copy = self.mod._copy_name(big, (4000, 2250, 3840, 2160))
            pathlib.Path(copy).write_bytes(b"jpg")
            for picture in (big, self.mod.WALLPAPER_DIR + "/small.png"):   # and the gallery's thumbnails
                pathlib.Path(self.mod.still_thumb_name(picture)).write_bytes(b"jpg")
            with mock.patch.object(self.mod, "measure_look", return_value=None):   # and their looks
                self.mod.prepare_looks([big, self.mod.WALLPAPER_DIR + "/small.png"])
            spawned.clear()
            shown = {w["name"]: w["display"] for w in self.mod.list_wallpapers_data()["wallpapers"]}
            self.assertEqual(shown["big"], copy)
            self.assertEqual(spawned, [], "nothing left to make")


class StillFrameTests(FolderCase):
    def test_png_and_jpeg_are_shown_as_they_are(self):
        for name in ("a.png", "b.jpg", "c.JPEG"):
            path = self.put(name)
            self.assertEqual(self.mod.resolve_displayable_image(path), path)

    def test_anything_else_is_one_full_size_frame(self):
        calls = []

        def fake(args, dest, timeout):
            calls.append(args)
            pathlib.Path(dest).write_bytes(b"jpg")
            return True
        with mock.patch.object(self.mod, "_ffmpeg_to_file", fake):
            for name in ("a.gif", "b.webp", "c.mp4"):
                still = self.mod.resolve_displayable_image(self.put(name))
                self.assertTrue(still.endswith(f"{name}.still.jpg"), still)
            self.mod.resolve_displayable_image(self.put("a.gif", b"x"))   # newer than its still? same second: kept
        self.assertFalse(any("scale" in " ".join(c) for c in calls), "not a thumbnail")



class ListCacheTests(FolderCase):
    SCREENS = [(2560, 1080), (3840, 2160)]

    def listed(self, measured):
        def size(path):
            measured.append(os.path.basename(path))
            return (1920, 1080)
        with mock.patch.object(self.mod, "_screens", return_value=self.SCREENS), \
             mock.patch.object(self.mod, "_picture_size", side_effect=size), \
             mock.patch.object(self.mod, "_ffmpeg_to_file", return_value=False), \
             mock.patch.object(self.mod.subprocess, "Popen"):
            return [w["filename"] for w in self.mod.list_wallpapers_data()["wallpapers"]]

    def saved(self):
        return [w["filename"] for w in json.loads(pathlib.Path(self.mod.WALLPAPERS_JSON).read_text())["wallpapers"]]

    def test_the_saved_list_has_every_picture_found(self):
        self.put("a.png")
        self.listed([])
        self.assertEqual(self.saved(), ["a.png"])
        self.put("b.png")   # nothing left to make for it: small pictures need no copy
        self.listed([])
        self.assertEqual(self.saved(), ["a.png", "b.png"], "Settings opens with it, not after a scan")

    def test_a_size_is_measured_once_for_each_version_of_a_file(self):
        a = self.put("a.png")
        self.put("b.png")
        measured = []
        self.listed(measured)
        self.assertEqual(sorted(measured), ["a.png", "b.png"])
        measured.clear()
        self.listed(measured)
        self.assertEqual(measured, [], "known already")
        pathlib.Path(a).write_bytes(b"a different picture")
        self.listed(measured)
        self.assertEqual(measured, ["a.png"], "replaced, so measured again")
        os.remove(a)
        self.listed([])
        self.assertEqual(list(json.loads(pathlib.Path(self.mod.SIZES_JSON).read_text())), [self.mod.WALLPAPER_DIR + "/b.png"],
                         "a picture that is gone is forgotten")

    def test_a_damaged_size_file_is_measured_again(self):
        self.put("a.png")
        pathlib.Path(self.mod.SIZES_JSON).write_text("{not json")
        measured = []
        self.assertEqual(self.listed(measured), ["a.png"])
        self.assertEqual(measured, ["a.png"])



class StillThumbTests(FolderCase):
    def test_the_gallery_gets_a_small_copy_once_it_is_made(self):
        big = self.put("big.png")
        self.assertEqual(self.mod.get_thumbnail(big), big, "the picture itself until then")
        made = []

        def fake(args, dest, timeout):
            made.append((args, dest))
            pathlib.Path(dest).write_bytes(b"jpg")
            return True
        with mock.patch.object(self.mod, "_ffmpeg_to_file", fake), \
             mock.patch.object(self.mod, "_screens", return_value=[]), \
             mock.patch.object(sys, "argv", ["wallpaper.py", "--prepare"]):
            self.mod.main()
        self.assertEqual([d for _, d in made], [self.mod.still_thumb_name(big)])
        self.assertIn("scale=540:304:force_original_aspect_ratio=increase", " ".join(made[0][0]), "covers the card, keeping its shape")
        self.assertEqual(self.mod.get_thumbnail(big), self.mod.still_thumb_name(big))

    def test_a_changed_picture_gets_a_new_one(self):
        big = self.put("big.png")
        thumb = pathlib.Path(self.mod.still_thumb_name(big))
        thumb.write_bytes(b"jpg")
        os.utime(thumb, (time.time() - 100, time.time() - 100))
        self.assertEqual(self.mod.get_thumbnail(big), big, "older than the picture: not used")

    def test_listing_asks_for_missing_ones_in_the_background(self):
        self.put("a.png")
        spawned = []
        with mock.patch.object(self.mod, "_screens", return_value=[]), \
             mock.patch.object(self.mod.subprocess, "Popen", side_effect=lambda *a, **k: spawned.append(a[0])):
            items = self.mod.list_wallpapers_data()["wallpapers"]
        self.assertEqual(items[0]["thumb"], self.mod.WALLPAPER_DIR + "/a.png")
        self.assertTrue(any("--prepare" in c for c in spawned))



class LookCacheTests(FolderCase):
    """Each picture is measured once, in the background, for the look shown over its card."""

    def listed(self, spawned):
        with mock.patch.object(self.mod, "_screens", return_value=[]), \
             mock.patch.object(self.mod, "_ffmpeg_to_file", return_value=False), \
             mock.patch.object(self.mod.subprocess, "Popen", side_effect=lambda *a, **k: spawned.append(a[0])):
            return {w["filename"]: w.get("look") for w in self.mod.list_wallpapers_data()["wallpapers"]}

    def saved(self):
        return {w["filename"]: w.get("look") for w in json.loads(pathlib.Path(self.mod.WALLPAPERS_JSON).read_text())["wallpapers"]}

    def test_each_version_of_a_picture_is_measured_once_and_reaches_the_list(self):
        a, b = self.put("a.png"), self.put("b.png")
        for picture in (a, b):   # the gallery's thumbnails, so only the look is missing
            pathlib.Path(self.mod.still_thumb_name(picture)).write_bytes(b"jpg")
        measured = []

        def measure(path):
            measured.append(os.path.basename(path))
            return {"edge": 5.0, "accent": "#90d5ff"} if path == a else None   # b can't be read
        spawned = []
        self.assertEqual(self.listed(spawned), {"a.png": None, "b.png": None})
        self.assertTrue(any("--prepare" in c for c in spawned), "measured afterwards")
        with mock.patch.object(self.mod, "measure_look", side_effect=measure):
            self.mod.prepare_looks([a, b])
            self.assertEqual(self.saved(), {"a.png": {"edge": 5.0, "accent": "#90d5ff"}, "b.png": None},
                             "the gallery sees it at once")
            self.mod.prepare_looks([a, b])
        self.assertEqual(measured, ["a.png", "b.png"], "once, also when it couldn't be read")
        spawned.clear()
        self.assertEqual(self.listed(spawned)["a.png"], {"edge": 5.0, "accent": "#90d5ff"})
        self.assertEqual(spawned, [], "nothing left to measure")

        pathlib.Path(a).write_bytes(b"a new picture")
        with mock.patch.object(self.mod, "measure_look", side_effect=measure):
            self.mod.prepare_looks([a, b])
        self.assertEqual(measured, ["a.png", "b.png", "a.png"], "a changed file is measured again")

    def test_a_picture_not_in_the_gallery_is_measured_once_when_asked(self):
        tried = self.put("tried.png")
        measured = []
        with mock.patch.object(self.mod, "measure_look", side_effect=lambda p: measured.append(p) or {"hues": [1.0]}):
            self.assertEqual(self.mod.look_of(tried), {"hues": [1.0]})
            self.assertEqual(self.mod.look_of(tried), {"hues": [1.0]})
        self.assertEqual(measured, [tried])


class GlassTests(FolderCase):
    """The shell's glass: the wallpaper blurred as niri would at the Blur setting, with its grain."""

    def setUp(self):
        super().setUp()
        self.picture = self.put("wall.jpg")
        self.calls = []

        def ffmpeg(args, dest, timeout):
            self.calls.append(args)
            pathlib.Path(dest).write_bytes(b"jpg")
            return True
        for name, kw in (("_ffmpeg_to_file", {"side_effect": ffmpeg}), ("_screens", {"return_value": [(2560, 1080)]}),
                         ("_picture_size", {"return_value": (3840, 2160)}), ("_tell_shell_blurred", {})):
            patch = mock.patch.object(self.mod, name, **kw)
            started = patch.start()
            self.addCleanup(patch.stop)
            if name == "_tell_shell_blurred":
                self.told = started

    def filters(self):
        return self.calls[-1][self.calls[-1].index("-vf") + 1]

    def test_the_blur_matches_niris_on_the_largest_screen(self):
        # 50: niri reaches 24 screen pixels; a sigma of 0.9 times that, in the picture's pixels
        self.assertEqual(self.mod.glass_sigma(50, (1920, 1080), [(2560, 1080)]), 16.2, "fill shows a pixel as 4/3")
        self.assertEqual(self.mod.glass_sigma(100, (1920, 1080), [(1920, 1080)]), 43.2)
        self.assertEqual(self.mod.glass_sigma(50, (1920, 1080), [(1920, 1080), (3840, 2160)]), 10.8, "the largest")
        self.assertEqual(self.mod.glass_sigma(50, (1920, 1080), []), 21.6, "no screens known: as the picture")
        self.assertLess(self.mod.glass_sigma(10, (1920, 1080), []), self.mod.glass_sigma(20, (1920, 1080), []))

    def test_it_follows_the_settings_and_tells_the_shell(self):
        pathlib.Path(self.mod.THEME_JSON).write_text(json.dumps({"blur": 50, "grain": 20}))
        self.assertEqual(self.mod.generate_glass(self.picture), self.mod.GLASS_WALLPAPER)
        self.assertEqual(self.filters(), "scale=1920:1080,gblur=sigma=16.2:steps=6,noise=alls=3:allf=u")
        self.assertTrue(os.path.isfile(self.mod.GLASS_WALLPAPER))
        self.assertEqual(self.told.call_count, 1)
        self.mod.generate_glass(self.picture, 100, 0)
        self.assertEqual(self.filters(), "scale=1920:1080,gblur=sigma=32.4:steps=6", "no grain: no noise")

    def test_with_the_blur_off_it_is_the_wallpaper_as_it_is(self):
        self.mod.generate_glass(self.picture, 0, 50)
        self.assertEqual(self.filters(), "scale=1920:1080", "no blur and no grain")
        pathlib.Path(self.mod.THEME_JSON).write_text(json.dumps({"blur": 0}))
        self.mod.generate_glass(self.picture)
        self.assertEqual(self.filters(), "scale=1920:1080")
        self.assertEqual(self.told.call_count, 2)

    def test_settings_that_make_no_sense_read_as_the_defaults(self):
        pathlib.Path(self.mod.THEME_JSON).write_text(json.dumps({"blur": "foggy", "grain": True}))
        self.assertEqual(self.mod._blur_settings(), (50, 50))
        pathlib.Path(self.mod.THEME_JSON).write_text(json.dumps({"blur": 400, "grain": -5}))
        self.assertEqual(self.mod._blur_settings(), (100, 0))

    def test_it_saves_how_bright_the_glass_is_for_the_shell(self):
        # Mostly dark, with a bright patch: the median, so a sun in one corner doesn't count
        raw = bytes([20, 20, 20]) * (96 * 40 - 500) + bytes([250, 250, 250]) * 500
        with mock.patch.object(self.mod, "_sample_pixels", return_value=raw) as sample:
            self.mod.generate_glass(self.picture, 50, 0)
        self.assertEqual(sample.call_args.args[0], self.mod.GLASS_WALLPAPER, "the glass, not the wallpaper")
        self.assertEqual(json.loads(pathlib.Path(self.mod.GLASS_LEVEL_JSON).read_text()), {"level": 0.078, "behind": 0.078},
                         "the bright patch is the last rows, the frame's edge: not behind the windows")

    def test_behind_the_windows_the_brightest_tenth_counts_and_the_frames_edge_doesnt(self):
        def picture(bright):
            """A dark 96x40 sample with the pixels `bright(x, y)` says at 250."""
            return b"".join(bytes([250] * 3) if bright(x, y) else bytes([20] * 3) for y in range(40) for x in range(96))
        sunlit = picture(lambda x, y: 30 <= x < 66 and 12 <= y < 28)   # a sunlit middle, a sixth of the picture
        self.assertEqual(self.mod.glass_level(sunlit), 0.078, "the middle value calls it dark")
        self.assertEqual(self.mod.glass_behind_windows(sunlit), 0.98, "behind the windows it is bright")
        self.assertEqual(self.mod.glass_behind_windows(picture(lambda x, y: x < 3 or y >= 37)), 0.078, "the frame's edge")
        self.assertIsNone(self.mod.glass_behind_windows(b"\x00" * 30))
        blue = b"".join(bytes([0, 0, 255]) if y < 20 else bytes([20] * 3) for y in range(40) for x in range(96))
        self.assertEqual(self.mod.glass_behind_windows(blue), 0.536, "a vivid blue counts as it looks, not by its luma")

    def test_a_glass_that_cant_be_read_leaves_the_last_level(self):
        pathlib.Path(self.mod.GLASS_LEVEL_JSON).write_text('{"level": 0.5}')
        with mock.patch.object(self.mod, "_sample_pixels", return_value=None):
            self.mod.generate_glass(self.picture, 50, 0)
        self.assertEqual(json.loads(pathlib.Path(self.mod.GLASS_LEVEL_JSON).read_text()), {"level": 0.5})
        self.assertIsNone(self.mod.glass_level(b"\x00" * 30), "too short a sample")
        self.assertEqual(self.mod.glass_level(bytes([255, 0, 0]) * (96 * 40)), 0.213, "by luma")


class WindowOpacityTests(FolderCase):
    """Without a theme that follows the wallpaper, a new glass still re-themes the windows' opacity."""

    def theme(self, **kw):
        data = {"window_opacity": 0.95, "background": "#000000", "window_opacity_shown": 0.95}
        data.update(kw)
        pathlib.Path(self.mod.THEME_JSON).write_text(json.dumps(data))

    def test_it_re_themes_only_when_the_windows_opacity_changes(self):
        pathlib.Path(self.mod.GLASS_LEVEL_JSON).write_text('{"level": 0.7, "behind": 0.125}')
        self.theme()
        self.assertTrue(self.mod._window_opacity_changed(), "a dark glass: 0.75, not 0.95")
        self.theme(window_opacity_shown=0.75)
        self.assertFalse(self.mod._window_opacity_changed(), "already written")
        pathlib.Path(self.mod.GLASS_LEVEL_JSON).write_text('{"level": 0.125, "behind": 0.7}')
        self.assertTrue(self.mod._window_opacity_changed(), "back to a light one: what is behind the windows counts")
        self.theme(background="not a color")
        self.assertFalse(self.mod._window_opacity_changed())

    def test_setting_a_wallpaper_runs_the_theme_engine_for_it(self):
        picture = self.put("wall.png")
        runs = []
        with mock.patch.object(self.mod, "_show_wallpaper", return_value=(True, False)), \
             mock.patch.object(self.mod, "_window_opacity_changed", side_effect=[True, False]), \
             mock.patch.object(self.mod.subprocess, "run", side_effect=lambda cmd, **kw: runs.append(cmd[2:])):
            self.mod.set_wallpaper(picture)
            self.mod.set_wallpaper(picture)
        self.assertEqual(runs, [[]], "once, with nothing changed but what follows the glass")


if __name__ == "__main__":
    unittest.main()
