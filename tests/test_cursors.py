import pathlib
import struct
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
THEMES = sorted((REPO / "cursors/.local/share/icons").glob("*/cursors"))
IMAGE = 0xFFFD0002
# niri asks for xcursor-size times the output scale rounded up, so a scale
# of 1.25 or 1.75 wants 48. A missing size gets the nearest one drawn at the
# wrong scale, and the cursor shrinks.
SIZES = {24: 32, 48: 64, 72: 96, 96: 128}


def images(path):
    data = path.read_bytes()
    count = struct.unpack("<I", data[12:16])[0]
    for i in range(count):
        kind, nominal, pos = struct.unpack("<III", data[16 + 12 * i:28 + 12 * i])
        if kind == IMAGE:
            width, height, xhot, yhot = struct.unpack("<IIII", data[pos + 16:pos + 32])
            yield nominal, width, height, xhot, yhot


class CursorThemeTest(unittest.TestCase):
    def test_both_themes_are_there(self):
        self.assertEqual(len(THEMES), 2)

    def test_every_cursor_has_an_image_for_each_scale(self):
        for theme in THEMES:
            for path in sorted(p for p in theme.iterdir() if not p.is_symlink()):
                with self.subTest(path.relative_to(REPO)):
                    self.assertEqual(path.read_bytes()[:4], b"Xcur")
                    found = list(images(path))
                    frames = {n: sum(1 for f in found if f[0] == n) for n in SIZES}
                    self.assertEqual(set(f[0] for f in found), set(SIZES))
                    self.assertEqual(len(set(frames.values())), 1, frames)
                    for nominal, width, height, xhot, yhot in found:
                        self.assertEqual((width, height), (SIZES[nominal],) * 2)
                        self.assertLess(max(xhot, yhot), width)

    def test_links_point_at_a_cursor(self):
        for theme in THEMES:
            for path in theme.iterdir():
                if path.is_symlink():
                    with self.subTest(path.relative_to(REPO)):
                        self.assertTrue(path.resolve().is_file())


if __name__ == "__main__":
    unittest.main()
