"""column-width.py, with a stand-in for niri."""
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).parent.parent
SCRIPT = REPO / "quickshell/.config/quickshell/scripts/column-width.py"
NIRI = f"""#!{sys.executable}
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
if sys.argv[1:3] == ["msg", "--json"]:
    print(open(os.path.join(here, sys.argv[3])).read())
else:
    open(os.path.join(here, "log"), "a").write(" ".join(sys.argv[1:]) + "\\n")
"""
GAP = 22


class ColumnWidth(unittest.TestCase):
    def press(self, window, screen=1920):
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp)
            (fake / "niri").write_text(NIRI)
            (fake / "niri").chmod(0o755)
            (fake / "focused-window").write_text(json.dumps(window))
            (fake / "focused-output").write_text(json.dumps({"logical": {"width": screen}}))
            res = subprocess.run([sys.executable, "-B", SCRIPT], env={**os.environ, "PATH": tmp},
                                 capture_output=True, text=True, timeout=10)
            self.assertEqual((res.returncode, res.stderr), (0, ""))
            log = fake / "log"
            return log.read_text().splitlines() if log.exists() else []

    def column(self, share, screen):
        """A column as wide as niri makes it for this share of the screen."""
        return {"layout": {"tile_size": [(screen - GAP) * share - GAP, 800]}}

    def test_wide_and_half_alternate_and_the_rest_becomes_wide(self):
        for screen in (1080, 1280, 1920, 2133, 3440):
            for share, want in ((0.8665, "50%"), (0.5, "86.65%"), (0.33333, "86.65%"), (0.66667, "86.65%"), (1, "86.65%")):
                self.assertEqual(self.press(self.column(share, screen), screen),
                                 [f"msg action set-column-width {want}"], (screen, share))

    def test_no_window_does_nothing(self):
        self.assertEqual(self.press(None), [])

    def test_the_widths_and_keys_match_config_kdl(self):
        config = (REPO / "niri/.config/niri/config.kdl").read_text()
        presets = re.search(r"^    preset-column-widths \{\n(.*?)^    \}", config, re.M | re.S)[1]
        shares = [float(n) for n in re.findall(r"^\s*proportion ([\d.]+)", presets, re.M)]
        self.assertEqual(shares, [0.33333, 0.5, 0.66667, 0.8665])
        for width in re.search(r'^HALF, WIDE = "([\d.]+)%", "([\d.]+)%"', SCRIPT.read_text(), re.M).groups():
            self.assertTrue(any(abs(float(width) / 100 - share) < 1e-9 for share in shares), width)
        self.assertRegex(config, r"(?m)^    Mod\+R .*scripts/column-width\.py")
        self.assertRegex(config, r"(?m)^    Mod\+Shift\+R \{ switch-preset-column-width-back; \}")


if __name__ == "__main__":
    unittest.main()
