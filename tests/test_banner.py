import json
import os
import pathlib
import re
import subprocess
import sys
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
BANNER = REPO / "fastfetch/.local/bin/ff-banner"
CONFIG = REPO / "fastfetch/.config/fastfetch/config.jsonc"


def row(number, user="someone"):
    run = subprocess.run([sys.executable, str(BANNER), "--line", str(number)], capture_output=True, text=True,
                         check=True, env={**os.environ, "USER": user, "PYTHONUTF8": "1"})
    return run.stdout.removesuffix("\n")


class BannerTest(unittest.TestCase):
    def test_says_iro_shell(self):
        self.assertEqual(row(1).strip(), "█ █▀█ █▀█    █▀ █ █ █▀▀ █   █")
        self.assertEqual(row(2).strip(), "█ █▀▄ █▄█    ▄█ █▀█ ██▄ █▄▄ █▄▄")

    def test_does_not_depend_on_the_user(self):
        for number in (1, 2):
            self.assertEqual(row(number, "someone"), row(number, "a-very-long-login-name-123"))

    def test_rows_line_up_and_are_centered_on_the_card(self):
        border = next(m["format"] for m in json.loads(CONFIG.read_text(encoding="utf-8"))["modules"]
                      if m.get("format", "").startswith("╰"))
        card = len(re.sub(r"\{[^}]*\}", "", border))
        for number in (1, 2):
            text = row(number)
            left = len(text) - len(text.lstrip())
            right = card - len(text)
            self.assertLessEqual(abs(left - right), 1, f"row {number}: {left} left, {right} right")
        self.assertEqual(len(row(1)), len(row(2)))


    def test_indexes_paint_the_columns_left_to_right_and_leave_the_text_as_it_was(self):
        run = subprocess.run([sys.executable, str(BANNER), "--line", "2", "--indexes", "88-95"],
                             capture_output=True, text=True, check=True, env={**os.environ, "PYTHONUTF8": "1"})
        shown = run.stdout.removesuffix("\n")
        self.assertEqual(re.sub(r"\033\[[0-9;]*m", "", shown), row(2), "same letters, same place")
        self.assertTrue(shown.endswith("\033[0m"), "the color ends with the banner")
        text = row(2).strip()
        painted = re.findall(r"\033\[38;5;(\d+)m(.)", shown)
        self.assertEqual([ch for _, ch in painted], [ch for ch in text if ch != " "])
        self.assertEqual([int(n) for n, _ in painted], [88 + round(i * 7 / 30) for i, ch in enumerate(text) if ch != " "],
                         "88 at the left end, 95 at the right, evenly between")


if __name__ == "__main__":
    unittest.main()
