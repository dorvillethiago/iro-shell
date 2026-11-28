"""Tests for theme/apply.py state handling. Desktop commands are stubbed."""
import json
import os
import pathlib
import subprocess
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
APPLY = REPO / "theme/apply.py"


class ApplyStateTests(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        os.symlink(REPO, self.home / "dotfiles")
        stubs = self.home / "stubs"
        stubs.mkdir()
        # ffmpeg answers with a solid red 48x48 frame
        scripts = {n: "exit 0" for n in ("qs", "niri", "alacritty", "awww", "awww-daemon", "pkill")}
        scripts["ffmpeg"] = "i=0; while [ $i -lt 2304 ]; do printf '\\310\\036\\036'; i=$((i+1)); done"
        for name, body in scripts.items():
            f = stubs / name
            f.write_text(f"#!/bin/sh\n{body}\n")
            f.chmod(0o755)
        self.env = {"HOME": str(self.home), "PATH": f"{stubs}:/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1"}
        self.cache = self.home / ".cache/theme"
        self.state = self.cache / "state.json"

    def apply(self, *args, ok=True):
        res = subprocess.run(["python3", str(APPLY), *args], env=self.env, capture_output=True, text=True)
        if ok:
            self.assertEqual(res.returncode, 0, res.stderr)
        return res

    def saved(self):
        return json.loads(self.state.read_text())

    def write_state(self, text):
        self.cache.mkdir(parents=True, exist_ok=True)
        self.state.write_text(text)

    def test_theme_json_defaults_to_shipped_wallpaper(self):
        self.apply()
        theme = json.loads((self.cache / "theme.json").read_text())
        self.assertEqual(os.path.realpath(theme["wallpaper"]), str(REPO / "theme/default-wallpaper.png"))

    def test_damaged_state_is_kept_and_reported(self):
        self.write_state('{"base":"oled",')
        res = self.apply("--radius", "4")
        kept = list(self.cache.glob("state.json.damaged-*"))
        self.assertEqual([k.read_text() for k in kept], ['{"base":"oled",'])
        self.assertIn("damaged", res.stderr)
        self.assertEqual(self.saved()["border_radius"], 4)

    def test_one_bad_value_does_not_drop_the_others(self):
        wp = self.home / "mine.png"
        wp.write_bytes(b"x")
        self.write_state(json.dumps({"anim_speed": "fast", "border_radius": "big", "base": "oled",
                                     "accent": 7, "wallpaper": str(wp)}))
        res = self.apply()
        state = self.saved()
        self.assertEqual((state["base"], state["wallpaper"]), ("oled", str(wp)))
        self.assertEqual((state["anim_speed"], state["border_radius"], state["accent"]), (1.0, 16, "#e0e0e0"))
        self.assertIn("anim_speed", res.stderr)

    def test_transition_preference_survives(self):
        self.write_state(json.dumps({"wallpaper_transition": "wave"}))
        self.apply("--radius", "8")
        self.assertEqual(self.saved()["wallpaper_transition"], "wave")

    def test_reset_drops_saved_overrides(self):
        self.write_state(json.dumps({"base": "oled", "wallpaper_transition": "wave"}))
        self.apply("--reset")
        self.assertEqual(self.saved()["base"], "minimal")
        self.assertNotIn("wallpaper_transition", self.saved())

    def test_new_wallpaper_updates_auto_accent(self):
        wp = self.home / "red.png"
        wp.write_bytes(b"x")
        self.write_state(json.dumps({"auto_accent": True, "accent": "#00ff00"}))
        self.apply("--wallpaper", str(wp))
        state = self.saved()
        self.assertTrue(state["auto_accent"])
        self.assertEqual(state["wallpaper"], str(wp))
        red, green, blue = (int(state["accent"][i:i + 2], 16) for i in (1, 3, 5))
        self.assertTrue(red > green and red > blue, state["accent"])
        theme = json.loads((self.cache / "theme.json").read_text())
        self.assertEqual(theme["accent"], state["accent"])

    def test_non_finite_speed_is_rejected(self):
        for value in ("nan", "inf"):
            res = self.apply("--anim-speed", value, ok=False)
            self.assertEqual(res.returncode, 1, value)
        self.assertFalse(self.state.exists())

    def test_outputs_are_replaced_not_rewritten(self):
        self.apply()
        before = (self.cache / "theme.json").stat().st_ino
        self.apply("--radius", "2")
        self.assertNotEqual((self.cache / "theme.json").stat().st_ino, before)
        self.assertEqual(list(self.cache.glob(".*.tmp")), [])


if __name__ == "__main__":
    unittest.main()
