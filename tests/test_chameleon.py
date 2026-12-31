"""Tests for theme/chameleon.py: the Chameleon theme, made from the wallpaper with matugen."""

import json
import math
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "theme"))
import chameleon  # noqa: E402
import grade  # noqa: E402

ROLES = {
    "primary": "#83d5c4", "secondary": "#b1ccc5", "tertiary": "#d1bcfe", "surface": "#13140d", "surface_container": "#1f2018",
    "surface_container_high": "#2a2b22", "surface_container_highest": "#323634", "on_surface": "#e0e3e1",
    "on_surface_variant": "#bec9c5", "outline": "#89938f", "outline_variant": "#47483b", "secondary_container": "#314e48",
}


def lab(hex_code):
    return grade.oklab(hex_code)


def area(L, c, h, n):
    """n pixels of one color."""
    return [(L, c * math.cos(math.radians(h)), c * math.sin(math.radians(h)))] * n


def hue(hex_code):
    _, a, b = lab(hex_code)
    return math.degrees(math.atan2(b, a)) % 360


def chroma(hex_code):
    return math.hypot(*lab(hex_code)[1:])


def apart(a, b):
    return abs(chameleon.turn(a, b))


class LeadTests(unittest.TestCase):
    def leads(self, px, want):
        got = chameleon.lead(px)
        self.assertIsNotNone(got)
        self.assertLess(apart(got, want), 5, got)

    def test_the_leading_hue_covers_the_picture_and_isnt_a_few_vivid_specks(self):
        self.leads(area(0.5, 0.09, 180, 900) + area(0.6, 0.2, 30, 20), 180)

    def test_vivid_areas_count_more_than_dull_ones(self):
        self.leads(area(0.6, 0.06, 260, 1000) + area(0.6, 0.19, 335, 250), 335)

    def test_nearly_black_areas_dont_lead(self):
        self.leads(area(0.13, 0.04, 220, 1900) + area(0.65, 0.12, 67, 200), 67)

    def test_a_hue_at_either_end_of_the_circle_is_found_once(self):
        px = area(0.6, 0.1, 357, 100) + area(0.6, 0.1, 3, 100)
        self.assertEqual(len(chameleon.hues(px)), 1)
        self.leads(px, 0)

    def test_one_small_light_in_a_dark_picture_is_its_color_but_specks_arent(self):
        dark = area(0.08, 0.0, 0, 2240)
        self.leads(dark + area(0.6, 0.15, 65, 60), 65)
        self.assertIsNone(chameleon.lead(dark + area(0.6, 0.15, 65, 5)))

    def test_a_beam_from_red_to_orange_gives_orange_and_only_red_stays_red(self):
        self.leads(area(0.6, 0.2, 27, 700) + area(0.65, 0.18, 45, 170) + area(0.7, 0.14, 55, 100), chameleon.ORANGE)
        self.leads(area(0.6, 0.2, 27, 700), 27)

    def test_orange_elsewhere_doesnt_change_another_leading_hue(self):
        self.leads(area(0.6, 0.12, 245, 700) + area(0.7, 0.14, 55, 200), 245)

    def test_a_nearly_grey_picture_has_none_and_a_quiet_one_does(self):
        self.assertIsNone(chameleon.lead(area(0.6, 0.018, 236, 300) + area(0.6, 0.0, 0, 200)))
        self.assertIsNone(chameleon.lead(area(0.5, 0.0, 0, 400)))
        self.leads(area(0.4, 0.03, 135, 400), 135)


class ThemeTests(unittest.TestCase):
    def whole(self, t):
        catalog = json.loads((REPO / "theme/colors.json").read_text())["themes"]["iro"]
        self.assertEqual(set(t), set(catalog))
        self.assertTrue(t["neutral"], "made from the picture: never tinted toward itself")
        for kind in ("normal", "bright"):
            self.assertEqual(list(t["ansi"][kind]), list(catalog["ansi"][kind]))

    def test_a_black_and_white_theme_has_next_to_no_color(self):
        for px in (area(0.6, 0.018, 236, 300) + area(0.6, 0.0, 0, 200), area(0.5, 0.0, 0, 400)):
            t = chameleon.black_and_white(px)
            self.whole(t)
            for key in ("accent", "support", "selection_bg", "background"):
                self.assertLess(chroma(t[key]), 0.02, (key, t[key]))
            self.assertGreater(lab(t["accent"])[0], lab(t["support"])[0] + 0.1, "told apart by lightness")
            red, green = t["ansi"]["normal"]["red"], t["ansi"]["normal"]["green"]
            self.assertLess(chroma(red), 0.09)
            self.assertGreater(apart(hue(red), hue(green)), 80, "still red and green")

    def test_matugens_roles_become_an_iro_theme(self):
        t = chameleon.from_matugen(ROLES)
        self.whole(t)
        self.assertEqual((t["accent"], t["support"], t["selection_bg"]), (ROLES["primary"], ROLES["secondary"], ROLES["secondary_container"]))
        self.assertLess(apart(hue(t["accent"]), hue(t["support"])), 10, "support brings no hue of its own")

    def test_backgrounds_and_borders_are_nearly_grey_and_as_light_as_materials(self):
        t = chameleon.from_matugen(ROLES)
        for key, role in (("background", "surface"), ("surface", "surface_container"),
                          ("surface_variant", "surface_container_high"), ("border", "outline_variant")):
            self.assertGreater(chroma(ROLES[role]), 0.012, "tinted before")
            self.assertLess(chroma(t[key]), 0.006, (key, t[key]))
            self.assertAlmostEqual(lab(t[key])[0], lab(ROLES[role])[0], delta=0.005, msg=key)

    def test_terminal_colors_turn_a_little_toward_the_accent_but_red_away_from_a_warm_one(self):
        t = chameleon.from_matugen(ROLES)
        for name, base in chameleon.TERMINAL_HUES.items():
            moved = chameleon.turn(base, hue(t["ansi"]["normal"][name]))
            toward = chameleon.turn(base, hue(ROLES["primary"]))
            self.assertLessEqual(abs(moved), 17, name)
            self.assertTrue(abs(moved) < 2 or (moved > 0) == (toward > 0), (name, moved, toward))
        for accent in ("#ffb786", "#fbba73"):
            t = chameleon.from_matugen(ROLES | {"primary": accent})
            self.assertGreater(apart(hue(accent), hue(t["ansi"]["normal"]["red"])), 25, accent)


class ThemeForTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="chameleon ")
        self.addCleanup(tmp.cleanup)
        self.dir = pathlib.Path(tmp.name)
        self.pic = self.dir / "a.png"
        self.pic.write_bytes(b"x")
        self.log = self.dir / "matugen.log"
        patch = mock.patch.object(chameleon, "CACHE", str(self.dir / "chameleon.json"))
        patch.start()
        self.addCleanup(patch.stop)

    def reads(self, px):
        return mock.patch.object(chameleon, "pixels", return_value=px)

    def matugen(self, ok=True):
        """A stand-in for matugen (CI has none) that logs how it was called."""
        roles = json.dumps({"colors": {k: {"dark": {"color": v}} for k, v in ROLES.items()}})
        exe = self.dir / "bin/matugen"
        exe.parent.mkdir(exist_ok=True)
        exe.write_text(f"#!/bin/sh\necho \"$*\" >> '{self.log}'\n" + (f"printf '%s' '{roles}'\n" if ok else "exit 1\n"))
        exe.chmod(0o755)
        return mock.patch.dict(os.environ, {"PATH": f"{exe.parent}:{os.environ['PATH']}"})

    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def test_matugen_gets_the_leading_hue_and_the_theme_is_kept_until_the_picture_changes(self):
        with self.matugen(), self.reads(area(0.6, 0.1, 245, 400)):
            t = chameleon.theme_for(str(self.pic))
            self.assertEqual(t["accent"], ROLES["primary"])
            args = self.calls()[0].split()
            self.assertEqual(args[:2], ["color", "hex"])
            self.assertLess(apart(hue(args[2]), 245), 3)
            self.assertIn("scheme-tonal-spot", args)
            self.assertEqual(chameleon.theme_for(str(self.pic)), t)
            self.assertEqual(len(self.calls()), 1, "the second time, from the cache")
            self.pic.write_bytes(b"another")
            chameleon.theme_for(str(self.pic))
            self.assertEqual(len(self.calls()), 2)

    def test_a_black_and_white_picture_doesnt_need_matugen(self):
        with self.matugen(), self.reads(area(0.5, 0.0, 0, 400)):
            self.assertLess(chroma(chameleon.theme_for(str(self.pic))["accent"]), 0.01)
        self.assertEqual(self.calls(), [])

    def test_a_failure_isnt_remembered(self):
        with self.matugen(ok=False), self.reads(area(0.6, 0.1, 245, 400)):
            self.assertIsNone(chameleon.theme_for(str(self.pic)))
        with self.matugen(), self.reads([]):
            self.assertIsNone(chameleon.theme_for(str(self.pic)), "the picture couldn't be read")
        with self.matugen(), self.reads(area(0.6, 0.1, 245, 400)):
            self.assertIsNotNone(chameleon.theme_for(str(self.pic)))

    def test_no_picture_no_ffmpeg_or_no_matugen_no_theme(self):
        self.assertIsNone(chameleon.theme_for(str(self.dir / "missing.png")))
        with mock.patch.object(chameleon.subprocess, "run", side_effect=FileNotFoundError):
            self.assertIsNone(chameleon.theme_for(str(self.pic)))
        with mock.patch.object(chameleon.shutil, "which", return_value=None), self.reads(area(0.6, 0.1, 245, 400)):
            self.assertIsNone(chameleon.theme_for(str(self.pic)))


if __name__ == "__main__":
    unittest.main()
