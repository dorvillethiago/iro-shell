"""Tests for theme/wallpaper.py (fallback, thumbnails, grading to the theme, swaybg)."""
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
                         str(SCRIPT.parent.resolve() / "wallpapers/night-clouds.jpg"))

    def test_every_shipped_wallpaper_is_credited(self):
        folder = SCRIPT.parent / "wallpapers"
        credits = (folder / "README.md").read_text()
        for picture in folder.glob("*.jpg"):
            self.assertIn(f"`{picture.name}`", credits)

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
        self.assertNotIn('"Tree.mp4"', SCRIPT.read_text())


class ThemeScriptSourceTests(unittest.TestCase):
    def test_no_tree_mp4_anywhere_in_theme_scripts(self):
        for f in ("apply.py", "wallpaper.py"):
            self.assertNotIn("Tree.mp4", (SCRIPT.parent / f).read_text().replace("Tree.mp4.jpg for Tree.webp", ""))


class FfmpegOutputTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.video = pathlib.Path(self.home, "clip.mp4")
        self.video.write_bytes(b"x")
        self.cache = pathlib.Path(self.mod.WALLPAPER_CACHE)

    def run_with_ffmpeg(self, exit_code):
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
        out += b"\x02" + b"\x02\x44\x2c" + b"\0"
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


class GradeTests(FolderCase):
    """Wallpaper tinting as a grade (grade.py): a lookup table per theme and strength, applied by ffmpeg."""

    def setUp(self):
        super().setUp()
        self.calls = []

        def ffmpeg(args, dest, timeout):
            self.calls.append(args)
            pathlib.Path(dest).write_bytes(b"graded")
            return True
        self.fake = ffmpeg

    def grade_of(self, call):
        vf = call[call.index("-vf") + 1]
        self.assertTrue(vf.startswith("lut3d=file='"), vf)
        return vf[len("lut3d=file='"):-1]

    def test_grades_with_the_themes_table_and_caches(self):
        pic = self.put("scene.png")
        with mock.patch.object(self.mod, "_ffmpeg_to_file", side_effect=self.fake), \
             mock.patch.object(self.mod, "_screens", return_value=[]):
            first = self.mod.themed_image(pic, theme_id="nord", enabled=True)
            self.assertRegex(first, r"\.nord\.[0-9a-f]{8}\.grade-50\.jpg$")
            self.assertEqual(len(self.calls), 1)
            cube = pathlib.Path(self.grade_of(self.calls[0]))
            self.assertTrue(cube.name.startswith("nord.") and cube.name.endswith(".50.cube"), cube.name)
            self.assertEqual(cube.read_text().splitlines()[0], "LUT_3D_SIZE 33")
            self.assertEqual(len(cube.read_text().splitlines()), 33 ** 3 + 1)
            self.assertEqual(self.mod.themed_image(pic, theme_id="nord", enabled=True), first, "the second time, from the cache")
            self.assertEqual(len(self.calls), 1)
            stronger = self.mod.themed_image(pic, theme_id="nord", enabled=True, strength=80)
            self.assertTrue(stronger.endswith(".grade-80.jpg") and self.grade_of(self.calls[-1]).endswith(".80.cube"))
            other = self.mod.themed_image(pic, theme_id="gruvbox", enabled=True)
            self.assertIn(".gruvbox.", other)
            self.assertEqual(len(self.calls), 3)

    def test_off_or_a_theme_that_leaves_pictures_alone_shows_the_original(self):
        pic = self.put("scene.png")
        with mock.patch.object(self.mod, "_ffmpeg_to_file", side_effect=self.fake), \
             mock.patch.object(self.mod, "_screens", return_value=[]):
            self.assertEqual(self.mod.themed_image(pic, theme_id="nord", enabled=False), pic)
            self.assertEqual(self.mod.themed_image(pic, theme_id="iro", enabled=True), pic, "Iro: as it is")
        self.assertEqual(self.calls, [])
        self.assertFalse(self.mod.grade_applies("iro"))
        self.assertTrue(self.mod.grade_applies("noir"), "Noir takes the color out")

    def test_a_failed_grade_falls_back_cleanly_without_leaving_a_picture(self):
        pic = self.put("scene.png")      # not a real picture: ffmpeg fails on it
        with mock.patch.object(self.mod, "_screens", return_value=[]):
            self.assertEqual(self.mod.themed_image(pic, theme_id="nord", enabled=True), pic)
        left = [p.name for p in pathlib.Path(self.mod.WALLPAPER_CACHE).rglob("*") if p.is_file()]
        self.assertTrue(all(n.endswith(".cube") for n in left), left)

    def test_the_lock_screen_gets_the_picture_on_the_desktop(self):
        pic, other = self.put("scene.png"), self.put("other.png")
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme": "nord", "theme_wallpaper": True, "wallpaper": pic}))

        def shown():
            return os.readlink(self.mod.SHOWN_LINK)

        with mock.patch.object(self.mod, "_ffmpeg_to_file", side_effect=self.fake), \
             mock.patch.object(self.mod, "_screens", return_value=[]), \
             mock.patch.object(self.mod, "_tell_shell_blurred"):
            self.assertTrue(self.mod.set_wallpaper(pic, shown=True))
            self.assertIn("scene.png", shown())
            self.assertIn(".nord.", shown(), "tinted, not the original")
            self.assertTrue(self.mod.set_wallpaper(other, shown=True))
            self.assertIn("other.png", shown(), "another wallpaper")
            self.assertEqual(self.mod.reapply_for_theme(other, theme_id="gruvbox", enabled=True), shown(), "another theme")
            self.assertIn(".gruvbox.", shown())
            self.mod.reapply_for_theme(other, theme_id="gruvbox", enabled=False)
            self.assertEqual(shown(), other, "tinting off")

    def test_a_cache_name_follows_the_themes_colors(self):
        pic = self.put("scene.png")
        before = self.mod.themed_copy_name(pic, "nord", 50)
        colors = json.loads(pathlib.Path(self.mod.COLORS_JSON).read_text())
        colors["themes"]["nord"]["accent"] = "#ff0000"
        with mock.patch.object(self.mod, "_load_json", side_effect=lambda p: colors if p == self.mod.COLORS_JSON else {}):
            self.assertNotEqual(self.mod.themed_copy_name(pic, "nord", 50), before, "a changed theme isn't served an old picture")


class FollowThemeTests(FolderCase):
    """A new wallpaper with Chameleon active applies the theme again, so it follows the picture."""

    def set(self, theme, **kw):
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme": theme}))
        pic = self.put("scene.png")
        with mock.patch.object(self.mod, "_show_wallpaper", return_value=True), \
             mock.patch.object(self.mod.subprocess, "run") as run:
            self.assertTrue(self.mod.set_wallpaper(pic, **kw))
        return [c.args[0] for c in run.call_args_list if any(str(a).endswith("apply.py") for a in c.args[0])]

    def test_chameleon_follows_a_new_wallpaper(self):
        self.assertEqual(len(self.set("chameleon")), 1)

    def test_other_themes_and_apply_itself_dont(self):
        self.assertEqual(self.set("nord"), [])
        self.assertEqual(self.set("chameleon", follow_theme=False), [], "apply.py sets the wallpaper, then makes the theme")


class GradeColorTests(unittest.TestCase):
    """The grade on single colors (theme/grade.py)."""

    @classmethod
    def setUpClass(cls):
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "theme"))
        import grade
        cls.g = grade
        cls.themes = json.loads((pathlib.Path(__file__).resolve().parent.parent / "theme/colors.json").read_text())["themes"]

    def lch(self, c):
        import math
        L, a, b = self.g.oklab(c)
        return L, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360

    def test_lightness_is_kept_so_the_picture_keeps_its_shape(self):
        for theme in ("nord", "gruvbox", "tokyo-dark", "noir"):
            for c in ("#00897b", "#c2185b", "#f4f4f0", "#1a1a1a", "#7cb342"):
                self.assertAlmostEqual(self.lch(self.g.graded(self.themes[theme], 1, c))[0], self.lch(c)[0], delta=0.02, msg=(theme, c))

    def test_colors_turn_toward_the_theme_without_going_grey(self):
        teal = "#00897b"
        nord = self.lch(self.g.graded(self.themes["nord"], 1, teal))
        self.assertGreater(nord[2], self.lch(teal)[2] + 15, f"Nord turns teal toward its blue: {nord}")
        for strength in (0.3, 0.6, 1.0):
            self.assertGreater(self.lch(self.g.graded(self.themes["gruvbox"], strength, teal))[1], 0.08, "no muddy middle")

    def test_noir_takes_color_out_iro_leaves_it_and_zero_changes_nothing(self):
        teal = "#00897b"
        self.assertLess(self.lch(self.g.graded(self.themes["noir"], 1, teal))[1], self.lch(teal)[1] * 0.6)
        self.assertEqual(self.g.graded(self.themes["iro"], 1, teal), teal)
        self.assertFalse(self.g.changes(self.themes["iro"]))
        for theme in ("nord", "gruvbox", "noir"):
            self.assertEqual(self.g.graded(self.themes[theme], 0, teal), teal, theme)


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


FAKE_SWAYBG = """#!/bin/sh
echo "$*" >> "$HOME/swaybg.log"
trap 'exit 0' TERM
i=0; while [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
"""


class TriedTests(FolderCase):
    def setUp(self):
        super().setUp()
        # Keep tinting off for tried-cache pruning tests
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme_wallpaper": False}))

    def tried(self, n: int, age: int) -> pathlib.Path:
        p = pathlib.Path(self.mod.TRY_DIR, f"wallhaven-t{n:05}.jpg")
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(b"x")
        os.utime(p, (1_700_000_000 - age, 1_700_000_000 - age))
        return p

    def test_the_last_few_tried_stay_after_another_replaces_them(self):
        tried = self.tried(0, 0)
        self.assertTrue(self.mod.set_wallpaper(str(tried), shown=True))
        self.assertTrue(self.mod.set_wallpaper(self.put("b.png"), shown=True))
        self.assertTrue(tried.exists(), "replaced, but still among the last tried")

    def test_beyond_the_last_few_the_oldest_tried_go_but_never_the_one_shown(self):
        kept = self.mod.TRIED_KEPT
        pictures = [self.tried(n, n * 10) for n in range(kept + 2)]
        shown = pictures[-1]
        self.assertTrue(self.mod.set_wallpaper(str(shown), shown=True))
        left = sorted(os.listdir(self.mod.TRY_DIR))
        self.assertEqual(len(left), kept)
        self.assertIn(shown.name, left)
        self.assertEqual(left[:-1], [p.name for p in pictures[:kept - 1]], "the newest stay")


class SwaybgCase(FolderCase):
    """A stand-in swaybg on PATH, and this test's own runtime folder."""
    def setUp(self):
        super().setUp()
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme_wallpaper": False}))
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
        for _ in range(40):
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
    def setUp(self):
        super().setUp()
        self.picture = self.put("saved.png")
        for name, value in (("get_active_wallpaper", self.picture), ("_screens", []), ("generate_blurred_backdrop", None)):
            patch = mock.patch.object(self.mod, name, return_value=value)
            patch.start()
            self.addCleanup(patch.stop)

    def shell(self, answers_after):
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
        self.assertEqual(os.readlink(self.mod.SHOWN_LINK), self.picture, "the lock screen's, from the first login on")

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
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme_wallpaper": False}))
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
            for picture in (big, self.mod.WALLPAPER_DIR + "/small.png"):
                pathlib.Path(self.mod.still_thumb_name(picture)).write_bytes(b"jpg")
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
            self.mod.resolve_displayable_image(self.put("a.gif", b"x"))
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
        self.put("b.png")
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
        pathlib.Path(self.mod.STATE_JSON).write_text(json.dumps({"theme_wallpaper": False}))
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


if __name__ == "__main__":
    unittest.main()
