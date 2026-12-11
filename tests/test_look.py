"""Tests for theme/look.py: the look a wallpaper suggests."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "theme"))
import look  # noqa: E402
import palette  # noqa: E402

W, H = look.WIDTH, look.HEIGHT
GRAY = "#1a1b1e"


def picture(fill, inside=None, box=(30, 10, 66, 30)):
    """A sample of `fill`, with `inside` covering the box (x0, y0, x1, y1); a function of x gives stripes."""
    out = bytearray()
    for y in range(H):
        for x in range(W):
            inner = inside is not None and box[0] <= x < box[2] and box[1] <= y < box[3]
            color = inside if inner else fill
            out += bytes(color(x) if callable(color) else color)
    return bytes(out)


class SuggestTests(unittest.TestCase):
    def test_darkness_follows_the_edges(self):
        self.assertEqual(look.suggest(picture((5, 5, 5), (240, 240, 240), box=(3, 3, W - 3, H - 3)), "#90d5ff",
                                      GRAY)[0], "oled", "only the edge counts, however bright the middle")
        self.assertEqual(look.suggest(picture((60, 60, 60)), "#90d5ff", GRAY)[0], "minimal")
        self.assertEqual(look.suggest(picture((150, 160, 170)), "#90d5ff", GRAY)[0], "grayish")

    def test_a_light_edge_with_a_warm_accent_gets_charcoal(self):
        self.assertEqual(look.suggest(picture((150, 160, 170)), "#e8a060", GRAY)[0], "minimal",
                         "Gray's cool cast would fight a warm accent")

    def test_a_gray_accent_gets_no_tint(self):
        self.assertEqual(look.suggest(picture((30, 60, 200)), "#e0e0e0", GRAY)[1], "accent")

    def test_a_picture_of_one_strong_hue_gets_rich(self):
        self.assertEqual(look.suggest(picture((30, 60, 200)), "#90a0ff", GRAY)[1], "rich")

    def test_a_few_colored_lights_on_black_get_the_accent_only(self):
        lights = picture((4, 4, 4), (230, 140, 60), box=(40, 15, 52, 21))
        self.assertEqual(look.suggest(lights, "#e8a060", GRAY), ("oled", "accent"))

    def test_a_picture_of_every_hue_gets_the_accent_only(self):
        hues = [(220, 40, 40), (40, 200, 60), (40, 70, 230), (230, 200, 40)]
        self.assertEqual(look.suggest(picture(lambda x: hues[x // 8 % 4]), "#e06c75", GRAY)[1], "accent",
                         "a tinted frame would clash with most of it")

    def test_a_measured_picture_gives_the_look_for_any_accent(self):
        # case_wallpaper.qml expects the same of ThemePalette.choose()
        nebula = {"edge": 1.0, "concentration": 0.993, "hues": [0] * 28 + [4.89, 4.21, 1.31, 0.27, 0.03, 0, 0, 0]}
        busy = {"edge": 40.0, "concentration": 0.2, "hues": [3.0] * 36}
        self.assertEqual(look.choose(nebula, "#9a63da", GRAY), ("oled", "rich"))
        self.assertEqual(look.choose(busy, "#e8a060", GRAY), ("minimal", "accent"))
        self.assertEqual(look.choose(busy, "#e0e0e0", GRAY), ("grayish", "accent"))
        faint = dict(nebula, hues=[0] * 28 + [1.96, 1.68, 0.52, 0.11, 0.01, 0, 0, 0])
        self.assertEqual(look.choose(faint, "#9a63da", GRAY), ("oled", "soft"), "one hue, but too little of it")
        self.assertEqual(look.choose(dict(nebula, edge=40.0), "#9a63da", GRAY), ("grayish", "rich"))
        self.assertEqual(look.choose(dict(nebula, edge=20.0, concentration=0.6), "#9a63da", GRAY), ("minimal", "soft"))

    def test_measuring_keeps_what_the_look_needs_of_any_accent(self):
        measured = look.measure(picture((4, 4, 4), (40, 70, 230), box=(3, 3, W - 3, H - 3)))
        self.assertEqual(set(measured), {"edge", "concentration", "hues"})
        self.assertLess(measured["edge"], look.OLED_BELOW)
        self.assertEqual(measured["concentration"], 1.0)
        self.assertEqual(len(measured["hues"]), look.BINS)
        self.assertEqual([i for i, v in enumerate(measured["hues"]) if v], [27], "all blue, in one slice")

    def test_a_short_sample_suggests_nothing(self):
        self.assertIsNone(look.suggest(b"\0" * 30, "#90d5ff", GRAY))
        self.assertIsNone(look.suggest(None, "#90d5ff", GRAY))



class SupportTests(unittest.TestCase):
    """palette.support(); case_colors.qml expects the same colors of ThemePalette.support()."""

    def test_each_mode_gives_its_color_beside_the_accent(self):
        two = [0] * 36
        two[19], two[33] = 3.0, 1.0
        self.assertEqual({m: palette.support("#61c7db", m, two) for m in palette.SUPPORTS},
                         {"off": "#61c7db", "neighbor": "#88bdf9", "quiet": "#9fbec5", "wallpaper": "#e9a2de"})

    def test_without_a_strong_color_far_away_the_wallpaper_gives_quiet(self):
        self.assertEqual(palette.support("#61c7db", "wallpaper", [0.1] * 36), "#9fbec5")
        self.assertEqual(palette.support("#61c7db", "wallpaper", None), "#9fbec5")

    def test_a_gray_accent_stays_gray(self):
        for mode in palette.SUPPORTS:
            self.assertEqual(palette.support("#e0e0e0", mode, [3.0] * 36), "#e0e0e0", mode)



class GradientTests(unittest.TestCase):
    def test_turns_the_hue_the_short_way_and_keeps_the_ends(self):
        self.assertEqual(palette.gradient("#61c7db", "#e9a2de", 5), ["#61c7db", "#7dc0f4", "#a3b6fe", "#c9abf8", "#e9a2de"])
        hues = [palette.hct(c)[0] for c in palette.gradient("#e9a2de", "#61c7db", 3)]
        self.assertTrue(hues[2] < hues[1] < hues[0], "back the same way, not through green")


if __name__ == "__main__":
    unittest.main()
