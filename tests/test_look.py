"""Tests for theme/look.py: the look a wallpaper suggests."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "theme"))
import look  # noqa: E402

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

    def test_a_gray_accent_gets_no_color(self):
        self.assertEqual(look.suggest(picture((30, 60, 200)), "#e0e0e0", GRAY)[1], "none")

    def test_a_picture_of_one_strong_hue_gets_rich(self):
        self.assertEqual(look.suggest(picture((30, 60, 200)), "#90a0ff", GRAY)[1], "rich")

    def test_a_few_colored_lights_on_black_get_the_accent_only(self):
        lights = picture((4, 4, 4), (230, 140, 60), box=(40, 15, 52, 21))
        self.assertEqual(look.suggest(lights, "#e8a060", GRAY), ("oled", "accent"))

    def test_a_picture_of_every_hue_gets_the_accent_only(self):
        hues = [(220, 40, 40), (40, 200, 60), (40, 70, 230), (230, 200, 40)]
        self.assertEqual(look.suggest(picture(lambda x: hues[x // 8 % 4]), "#e06c75", GRAY)[1], "accent",
                         "a tinted frame would clash with most of it")

    def test_a_short_sample_suggests_nothing(self):
        self.assertIsNone(look.suggest(b"\0" * 30, "#90d5ff", GRAY))
        self.assertIsNone(look.suggest(None, "#90d5ff", GRAY))


if __name__ == "__main__":
    unittest.main()
