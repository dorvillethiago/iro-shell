"""Tests for theme/material.py: the Material You theme, made from the wallpaper with matugen."""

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
import grade  # noqa: E402
import material  # noqa: E402

ROLES = {
    "primary": "#83d5c4", "tertiary": "#d1bcfe", "surface": "#101413", "surface_container": "#1c201f",
    "surface_container_high": "#272b29", "surface_container_highest": "#323634", "on_surface": "#e0e3e1",
    "on_surface_variant": "#bec9c5", "outline": "#89938f", "outline_variant": "#3e4946", "secondary_container": "#314e48",
}


def lab(hex_code):
    return grade.oklab(hex_code)


def hue(hex_code):
    _, a, b = lab(hex_code)
    return math.degrees(math.atan2(b, a)) % 360


class SeedTests(unittest.TestCase):
    def test_the_leading_hue_is_the_one_that_covers_the_picture_not_a_few_vivid_specks(self):
        teal, red = lab("#0b6e60"), lab("#dc2605")
        s = material.seed([teal] * 900 + [red] * 20)
        self.assertLess(abs(((hue(s) - hue("#0b6e60") + 180) % 360) - 180), 10, s)

    def test_vivid_areas_count_more_than_dull_ones_of_the_same_size(self):
        dull_blue, vivid_magenta = lab("#3f5478"), lab("#a0208c")
        # by plain strength the blue would lead (1000 x 0.065 > 250 x 0.196); squared, the magenta
        s = material.seed([dull_blue] * 1000 + [vivid_magenta] * 250)
        self.assertLess(abs(((hue(s) - hue("#a0208c") + 180) % 360) - 180), 12, s)

    def test_a_grey_picture_has_no_seed_and_a_quiet_one_keeps_its_hue(self):
        self.assertEqual(material.seed([lab("#777777")] * 400), None)
        self.assertEqual(material.seed([]), None)
        quiet = [lab("#5d6a5a")] * 300 + [lab("#808080")] * 100      # softly green, mostly
        s = material.seed(quiet)
        self.assertLess(abs(((hue(s) - hue("#5d6a5a") + 180) % 360) - 180), 10, s)


class MappingTests(unittest.TestCase):
    def test_materials_roles_become_an_iro_theme(self):
        t = material.from_matugen(ROLES)
        want = {"name", "light", "background", "surface", "surface_variant", "foreground", "foreground_muted",
                "border", "selection_bg", "accent", "support", "ansi", "neutral"}
        self.assertEqual(set(t), want)
        self.assertEqual((t["accent"], t["support"], t["selection_bg"]), (ROLES["primary"], ROLES["tertiary"], ROLES["secondary_container"]))
        self.assertTrue(t["neutral"], "made from the picture: never tinted toward itself")
        self.assertEqual(list(t["ansi"]["normal"]), ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"])

    def test_backgrounds_and_borders_are_nearly_grey_and_as_light_as_materials(self):
        roles = ROLES | {"surface": "#13140d", "surface_container": "#1f2018", "surface_container_high": "#2a2b22", "outline_variant": "#47483b"}
        t = material.from_matugen(roles)
        for key, role in (("background", "surface"), ("surface", "surface_container"),
                          ("surface_variant", "surface_container_high"), ("border", "outline_variant")):
            (L, a, b), (was, wa, wb) = lab(t[key]), lab(roles[role])
            self.assertGreater(math.hypot(wa, wb), 0.012, "tinted before")
            self.assertLess(math.hypot(a, b), 0.006, (key, t[key]))
            self.assertAlmostEqual(L, was, delta=0.005, msg=key)

    def test_terminal_colors_keep_their_hue_turned_a_little_toward_the_primary(self):
        t = material.from_matugen(ROLES)
        for name, base in material.TERMINAL_HUES.items():
            got = hue(t["ansi"]["normal"][name])
            moved = ((got - base + 180) % 360) - 180
            self.assertLessEqual(abs(moved), 16, (name, got))
            toward = ((hue(ROLES["primary"]) - base + 180) % 360) - 180
            self.assertTrue(moved == 0 or (moved > 0) == (toward > 0), (name, moved, toward))


class ThemeForTests(unittest.TestCase):
    def setUp(self):
        self.dir = pathlib.Path(tempfile.mkdtemp(prefix="material "))
        self.cache = self.dir / "material.json"
        self.bin = self.dir / "bin"
        self.bin.mkdir()
        self.log = self.dir / "matugen.log"
        patch = mock.patch.object(material, "CACHE", str(self.cache))
        patch.start()
        self.addCleanup(patch.stop)

    def picture(self, color):
        """A file to key the cache on, whose pixels are all `color` (no ffmpeg: CI has none)."""
        p = self.dir / f"{color.strip('#')}.png"
        p.write_bytes(color.encode())
        patch = mock.patch.object(material, "pixels", side_effect=lambda path: [lab(pathlib.Path(path).read_text())] * 400)
        patch.start()
        self.addCleanup(patch.stop)
        return str(p)

    def matugen(self, ok=True):
        roles = {k: {"dark": {"color": v}} for k, v in ROLES.items()}
        body = f"echo \"$*\" >> '{self.log}'\n" + (f"printf '%s' '{json.dumps({'colors': roles})}'" if ok else "exit 1")
        f = self.bin / "matugen"
        f.write_text("#!/bin/sh\n" + body + "\n")
        f.chmod(0o755)
        return mock.patch.dict(os.environ, {"PATH": f"{self.bin}:{os.environ['PATH']}"})

    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def test_a_colorful_picture_makes_a_theme_kept_for_next_time(self):
        pic = self.picture("#0b6e60")
        with self.matugen():
            t = material.theme_for(pic)
            self.assertEqual(t["accent"], ROLES["primary"])
            self.assertIn("color hex", self.calls()[0])
            self.assertIn("scheme-tonal-spot", self.calls()[0])
            self.assertEqual(material.theme_for(pic), t, "the second time, from the cache")
            self.assertEqual(len(self.calls()), 1)

    def test_a_quiet_picture_gets_the_same_scheme(self):
        with self.matugen():
            self.assertIsNotNone(material.theme_for(self.picture("#5d6a5a")))
        self.assertIn("scheme-tonal-spot", self.calls()[0])

    def test_a_grey_picture_makes_no_theme_and_asks_nothing(self):
        with self.matugen():
            self.assertIsNone(material.theme_for(self.picture("#777777")))
        self.assertEqual(self.calls(), [])

    def test_when_matugen_fails_it_is_tried_again_next_time(self):
        pic = self.picture("#0b6e60")
        with self.matugen(ok=False):
            self.assertIsNone(material.theme_for(pic))
        with self.matugen():
            self.assertEqual(material.theme_for(pic)["accent"], ROLES["primary"], "nothing was kept from the failure")

    def test_no_picture_no_theme(self):
        self.assertIsNone(material.theme_for(str(self.dir / "missing.png")))


if __name__ == "__main__":
    unittest.main()
