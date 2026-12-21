"""Tests for theme/apply.py curated themes, lutgen wallpaper theming, light mode, and state handling."""
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
APPLY = REPO / "theme/apply.py"
EXPECTED_THEMES = {
    "arcdark", "atomdark", "catppuccin", "cyberpunk", "dracula", "everforest",
    "github-light", "gruvbox", "material", "night-owl", "nord", "oceanic-next",
    "onedark", "shades-of-purple", "solarized", "sunset-aurant", "sunset-saffron",
    "sunset-tangerine", "synthwave-84", "tokyo-dark", "tokyo-moon", "tokyo-storm",
}


class ApplyStateTests(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        os.symlink(REPO, self.home / "dotfiles")
        stubs = self.home / "stubs"
        stubs.mkdir()
        scripts = {n: "exit 0" for n in ("qs", "niri", "alacritty", "pkill")}
        scripts["swaybg"] = "trap 'exit 0' TERM\ni=0; while [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done"
        scripts["ffprobe"] = "echo 3840,2160"
        scripts["lutgen"] = """echo "$*" >> "$HOME/lutgen.log"
out=""
while [ $# -gt 0 ]; do
  if [ "$1" = "-o" ]; then out="$2"; shift 2; else shift; fi
done
[ -n "$out" ] && printf lutdata > "$out"
exit 0"""
        scripts["ffmpeg"] = """echo "$*" >> "$HOME/ffmpeg.log"
case "$*" in *slow*) : >"$HOME/ffmpeg-running"; sleep 1 ;; esac
for last; do :; done
case "$last" in
  pipe:1)
    i=0; while [ $i -lt 3840 ]; do printf '\\036\\036\\036'; i=$((i+1)); done ;;
  *)
    printf jpgdata > "$last" ;;
esac"""
        for name, body in scripts.items():
            f = stubs / name
            f.write_text(f"#!/bin/sh\n{body}\n")
            f.chmod(0o755)
        self.env = {"HOME": str(self.home), "PATH": f"{stubs}:/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1"}
        self.cache = self.home / ".cache/theme"
        self.icons = self.home / ".local/share/icons/Papirus-Dark"
        system = self.home / "system/Papirus-Dark"
        self.env["IRO_ICON_SOURCE"] = str(system)
        for name, svg in {"64x64/places/folder-blue": "#4877B1 #e4e4e4 #5294e2 #1d344f #123456",
                          "64x64/places/folder-blue-music": "#5294e2 #1d344f", "64x64/places/folder-red": "#e4e4e4",
                          "64x64/places/user-trash": "#5294e2", "16x16/places/folder": "currentColor"}.items():
            f = system / f"{name}.svg"
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_text(svg)
        for link, to in (("folder", "folder-blue"), ("folder-music", "folder-blue-music"), ("user-home", "user-blue-home"),
                         ("user-blue-home", "folder-blue-music"), ("folder-red-music", "folder-red")):
            (system / f"64x64/places/{link}.svg").symlink_to(f"{to}.svg")
        (system / "64x64@2x").symlink_to("64x64")
        self.state = self.cache / "state.json"

    def apply(self, *args, ok=True):
        res = subprocess.run(["python3", str(APPLY), *args], env=self.env, capture_output=True, text=True)
        if ok:
            self.assertEqual(res.returncode, 0, res.stderr)
        return res

    def saved(self):
        return json.loads(self.state.read_text())

    def theme_json(self):
        return json.loads((self.cache / "theme.json").read_text())

    def write_state(self, text):
        self.cache.mkdir(parents=True, exist_ok=True)
        self.state.write_text(text)

    def picture(self, name):
        f = self.home / name
        f.write_bytes(b"x")
        return str(f)

    def btop_colors(self):
        return dict(re.findall(r'^theme\[([^\]]+)\]="([^"]*)"$', (self.cache / "btop.theme").read_text(), re.M))

    def test_catalog_has_all_22_curated_themes_and_tokyo_dark_default(self):
        catalog = json.loads((REPO / "theme/colors.json").read_text())
        self.assertEqual(set(catalog["themes"].keys()), EXPECTED_THEMES)
        self.assertEqual(catalog["default"]["theme"], "tokyo-dark")
        self.assertTrue(catalog["default"]["theme_wallpaper"])
        self.apply()
        t = self.theme_json()
        self.assertEqual((t["theme"], t["light"], t["theme_wallpaper"]), ("tokyo-dark", False, True))
        self.assertEqual(os.path.realpath(t["wallpaper"]), str(REPO / "theme/default-wallpaper.png"))

    def test_every_curated_theme_applies_cleanly_and_keeps_readable_contrast(self):
        def lum(color):
            parts = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
            r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)
            return 0.2126 * r + 0.7152 * g + 0.0722 * b

        def cr(a, b):
            la, lb = lum(a), lum(b)
            return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)

        catalog = json.loads((REPO / "theme/colors.json").read_text())["themes"]
        for name, entry in catalog.items():
            self.assertGreaterEqual(cr(entry["foreground"], entry["background"]), 5.0, f"{name}: fg on bg")
            self.assertGreaterEqual(cr(entry["foreground_muted"], entry["background"]), 3.5, f"{name}: muted on bg")
            self.assertGreaterEqual(cr(entry["accent"], entry["background"]), 3.5, f"{name}: accent on bg")
            self.assertGreaterEqual(cr(entry["support"], entry["background"]), 3.5, f"{name}: support on bg")
        for sample in ("tokyo-dark", "catppuccin", "nord", "gruvbox", "github-light"):
            self.apply("--theme", sample)
            t = self.theme_json()
            self.assertEqual(t["theme"], sample)
            self.assertEqual(t["background"], catalog[sample]["background"])
            self.assertEqual(t["accent"], catalog[sample]["accent"])
            self.assertEqual(t["support_color"], catalog[sample]["support"])
            self.assertEqual(t["ansi"], catalog[sample]["ansi"])

    def test_github_light_sets_light_mode_and_dark_text_or_light_accent_text(self):
        self.apply("--theme", "github-light")
        t = self.theme_json()
        self.assertTrue(t["light"])
        self.assertEqual(t["background"], "#ffffff")
        self.assertEqual(t["accent_text"], "#ffffff", "dark blue accent gets white text")
        css = (self.cache / "gtk-4.css").read_text()
        self.assertIn("--window-bg-color: #ffffff;", css)
        self.assertIn("--window-fg-color: #1f2328;", css)
        self.assertIn("--accent-fg-color: #ffffff;", css)

    def test_switching_theme_recolors_wallpaper_via_lutgen_when_enabled(self):
        log = self.home / "lutgen.log"
        wp = self.picture("wall.png")
        self.apply("--wallpaper", wp, "--theme", "nord", "--theme-wallpaper", "on")
        self.assertTrue(log.exists(), "lutgen ran")
        self.assertIn("2e3440", log.read_text())
        before = len(log.read_text().splitlines())
        self.apply("--theme", "dracula")
        self.assertGreater(len(log.read_text().splitlines()), before, "switching theme runs lutgen for the new palette")
        self.assertIn("282a36", log.read_text().splitlines()[-1])
        before2 = len(log.read_text().splitlines())
        self.apply("--theme-wallpaper", "off")
        self.assertEqual(len(log.read_text().splitlines()), before2, "off skips lutgen")
        self.assertFalse(self.theme_json()["theme_wallpaper"])

    def test_damaged_state_is_kept_and_reported(self):
        self.write_state('{"theme":"nord",')
        res = self.apply("--radius", "4")
        kept = list(self.cache.glob("state.json.damaged-*"))
        self.assertEqual([k.read_text() for k in kept], ['{"theme":"nord",'])
        self.assertIn("damaged", res.stderr)
        self.assertEqual(self.saved()["border_radius"], 4)

    def test_one_bad_value_and_legacy_keys_do_not_drop_valid_state(self):
        wp = self.home / "mine.png"
        wp.write_bytes(b"x")
        self.write_state(json.dumps({
            "anim_speed": "fast", "border_radius": "big", "theme": "nord",
            "base": "oled", "auto_accent": True, "wallpaper": str(wp),
        }))
        res = self.apply()
        state = self.saved()
        self.assertEqual((state["theme"], state["wallpaper"]), ("nord", str(wp)))
        self.assertEqual((state["anim_speed"], state["border_radius"]), (1.0, 16))
        self.assertNotIn("base", state)
        self.assertNotIn("auto_accent", state)
        self.assertIn("anim_speed", res.stderr)

    def test_reset_drops_saved_overrides(self):
        self.write_state(json.dumps({"theme": "dracula", "theme_wallpaper": False, "wallpaper_transition": "wave"}))
        self.apply("--reset")
        self.assertEqual((self.saved()["theme"], self.saved()["theme_wallpaper"]), ("tokyo-dark", True))
        self.assertNotIn("wallpaper_transition", self.saved())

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

    def test_gtk_colors_follow_the_theme_and_only_files_is_see_through(self):
        self.apply("--theme", "catppuccin")
        css = (self.cache / "gtk-4.css").read_text()
        blocks = {b.split("{")[0].split("*/")[-1].strip(): b.split("{")[1] for b in css.split("}") if "{" in b}
        root = blocks.pop(":root")
        for line in ("--window-bg-color: #1e1e2e;", "--sidebar-bg-color: #26263a;", "--accent-bg-color: #cba6f7;",
                     "--accent-fg-color: #111111;"):
            self.assertIn(line, root)
        self.assertEqual([name for name, body in blocks.items() if "alpha(" in body], ["window.view"])
        self.assertIn('import url("../../.cache/theme/gtk-4.css")', (REPO / "gtk/.config/gtk-4.0/gtk.css").read_text())

    def test_folder_icons_follow_the_theme_and_leave_the_rest_alone(self):
        self.apply("--theme", "tokyo-dark")
        self.assertEqual(self.saved()["folder_icons"], "muted")
        self.assertTrue(self.icons.exists())
        self.apply("--folder-icons", "original")
        self.assertFalse(self.icons.exists())
        self.apply("--folder-icons", "neutral", "--theme", "gruvbox")
        for size in ("64x64", "64x64@2x"):
            self.assertEqual(sorted(p.name for p in (self.icons / size / "places").iterdir()),
                             ["folder-music.svg", "folder.svg", "user-home.svg"])
        self.assertFalse((self.icons / "16x16").exists())
        self.assertTrue((self.icons / "64x64@2x/places/user-home.svg").read_text().endswith(" #fe8019"))
        self.apply("--theme", "nord")
        self.assertTrue((self.icons / "64x64/places/folder-music.svg").read_text().endswith(" #88c0d0"))
        folder = (self.icons / "64x64/places/folder.svg").read_text()
        self.assertIn("#123456", folder)
        self.assertIn("#e4e4e4", folder)
        self.assertNotRegex(folder, "(?i)#4877b1|#5294e2|#1d344f")
        self.apply("--folder-icons", "original")
        self.assertFalse(self.icons.exists())

    def test_folder_icons_from_before_papirus_are_cleared_once(self):
        old = self.home / ".local/share/icons/Adwaita/scalable/places"
        old.mkdir(parents=True)
        (old / "folder.svg").write_text("<!-- Generated by the Iro Shell theme engine --><svg/>")
        (old / "mine.svg").write_text("<svg/>")
        self.apply("--folder-icons", "muted")
        self.assertEqual([p.name for p in old.iterdir()], ["mine.svg"])

    def test_folder_icons_never_touch_the_users_own(self):
        mine = self.icons / "64x64/places/folder.svg"
        mine.parent.mkdir(parents=True)
        mine.write_text("mine")
        (self.icons / "64x64/places/folder-music.svg").symlink_to(self.home / "elsewhere.svg")
        for style in ("accent", "original"):
            self.apply("--folder-icons", style)
            self.assertEqual(mine.read_text(), "mine")
            self.assertTrue((self.icons / "64x64/places/folder-music.svg").is_symlink())
        self.assertFalse((self.home / "elsewhere.svg").exists())

    def test_gtk_apps_reread_colors_and_switch_color_scheme(self):
        log, value = self.home / "gsettings.log", self.home / "contrast"
        stub = self.home / "stubs/gsettings"
        stub.write_text('#!/bin/sh\n[ "$1" = get ] && exec cat "$HOME/contrast"\n'
                        'echo "$3 $4" >>"$HOME/gsettings.log"\n'
                        '[ "$3" = high-contrast ] && echo "$4" >"$HOME/contrast"\n')
        stub.chmod(0o755)
        value.write_text("false\n")
        self.apply("--theme", "tokyo-dark")
        self.assertFalse(log.exists(), "outside a desktop session")
        self.env["WAYLAND_DISPLAY"] = "wayland-test"
        self.apply("--theme", "tokyo-dark")
        self.assertFalse(log.exists(), "the same colors")
        self.apply("--theme", "github-light")
        lines = log.read_text().splitlines()
        self.assertIn("color-scheme prefer-light", lines)
        self.assertIn("gtk-theme Adwaita", lines)
        self.assertIn("high-contrast true", lines)
        self.assertIn("high-contrast false", lines)
        log.unlink()
        self.apply("--theme", "nord")
        lines = log.read_text().splitlines()
        self.assertIn("color-scheme prefer-dark", lines)
        self.assertIn("gtk-theme Adwaita-dark", lines)

    def test_shadows_are_kept_and_the_windows_one_reaches_niri(self):
        def niri():
            return (self.cache / "niri.kdl").read_text()

        self.apply()
        self.assertEqual([self.theme_json()["frame_shadow"], self.theme_json()["window_shadow"]], ["off", "off"])
        self.assertRegex(niri(), r"shadow \{\s*off\s*\}")
        self.apply("--frame-shadow", "soft", "--window-shadow", "deep")
        self.assertEqual([self.saved()["frame_shadow"], self.saved()["window_shadow"]], ["soft", "deep"])
        self.assertIn("softness 48", niri())
        self.assertIn('color "#000000b3"', niri())
        self.apply("--theme", "dracula")
        self.assertEqual(self.theme_json()["window_shadow"], "deep", "kept by later changes")
        self.apply("--window-shadow", "off")
        self.assertRegex(niri(), r"shadow \{\s*off\s*\}")

    def test_blur_grain_and_window_opacity_reach_niri_alacritty_and_files(self):
        def read(name):
            return (self.cache / name).read_text()

        self.apply()
        self.assertEqual([self.theme_json()["blur"], self.theme_json()["grain"], self.theme_json()["window_opacity"]], [80, 50, 0.95])
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 2.4\s*noise 0.05\s*\}")
        self.apply("--window-opacity", "0.65")
        self.assertIn("opacity = 0.65\n", read("alacritty.toml"))
        self.assertIn(", 0.65);", read("gtk-4.css"))
        self.apply("--blur", "100", "--grain", "60")
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 3.0\s*noise 0.06\s*\}")
        self.assertEqual(self.theme_json()["window_opacity"], 0.65, "saved window opacity is preserved")
        self.assertIn(f"opacity = {self.theme_json()['window_opacity_shown']}\n", read("alacritty.toml"))
        self.apply("--blur", "0")
        self.assertRegex(read("niri.kdl"), r"blur \{\s*off\s*\}")
        for bad in (("--blur", "101"), ("--grain", "101"), ("--window-opacity", "0.3")):
            self.assertNotEqual(self.apply(*bad, ok=False).returncode, 0, bad)

    def test_focus_border_style_and_width_reach_niri(self):
        def border():
            niri = (self.cache / "niri.kdl").read_text()
            block = niri[niri.index("    border {"):]
            return block[:block.index("}")]

        self.apply("--theme", "tokyo-dark")
        self.assertEqual([self.theme_json()["focus_border"], self.theme_json()["border_width"]], ["plain", 1])
        self.assertIn("width 1\n", border())
        self.assertIn('active-color "#3b4261"', border())
        self.apply("--focus-border", "spread", "--border-width", "3")
        self.assertIn("width 3\n", border())
        self.assertIn('active-gradient from="#7aa2f7"', border())
        self.apply("--border-width", "0")
        self.assertEqual(border() + "}", "    border {\n        off\n    }")

    def test_btop_starship_and_fastfetch_use_curated_accent_and_support(self):
        self.apply("--theme", "tokyo-dark")
        colors = self.btop_colors()
        self.assertEqual(colors["hi_fg"], "#7aa2f7")
        self.assertEqual(colors["cpu_mid"], "#7aa2f7")
        self.assertEqual(colors["free_mid"], "#bb9af7")
        starship = (self.cache / "starship.toml").read_text()
        self.assertIn("[→](bold #7aa2f7)", starship)
        self.assertIn('style = "bold #bb9af7"', starship)
        indexed = dict(re.findall(r'index = (\d+)\ncolor = "(#[0-9a-f]{6})"', (self.cache / "alacritty.toml").read_text()))
        self.assertEqual((indexed["88"], indexed["95"]), ("#7aa2f7", "#bb9af7"))

    def test_more_blur_reaches_further_and_the_offset_stays_clean(self):
        spec = importlib.util.spec_from_file_location("iro_apply", APPLY)
        apply_mod = importlib.util.module_from_spec(spec)
        sys.path.insert(0, str(APPLY.parent))
        try:
            spec.loader.exec_module(apply_mod)
        finally:
            sys.path.remove(str(APPLY.parent))
        reach = 0
        for strength in range(10, 101, 10):
            passes, offset = apply_mod.blur_params(strength)
            self.assertTrue(2.0 <= offset <= 4.0, (strength, offset))
            self.assertGreater(offset * 2 ** passes, reach, strength)
            reach = offset * 2 ** passes
        self.assertIsNone(apply_mod.blur_params(0))


class GlassTests(unittest.TestCase):
    """glass.py: how see-through windows are over the wallpaper's glass (dark and light themes)."""

    def test_a_window_is_as_see_through_as_its_text_allows(self):
        sys.path.insert(0, str(REPO / "lib"))
        sys.path.insert(0, str(REPO / "theme"))
        import glass
        self.assertEqual(glass.see_through(0.95, "#000000", 0.5), 0.83)
        self.assertEqual(glass.see_through(0.95, "#000000", 1.0), 0.91)
        self.assertEqual(glass.see_through(0.95, "#000000", 0.1), 0.75)
        self.assertEqual(glass.see_through(0.95, "#000000", None), 0.95)
        self.assertEqual(glass.see_through(0.95, "#808080", 0.5), 0.75)
        # Light theme over dark wallpaper stays solid enough for dark text
        self.assertEqual(glass.see_through(0.95, "#ffffff", 0.2), 0.89)
        self.assertEqual(glass.see_through(0.95, "#ffffff", 0.95), 0.75)
        self.assertEqual(glass.brightness(0, 0, 1), 0.5361)
        self.assertEqual(glass.brightness(0.5, 0.5, 0.5), 0.5)


if __name__ == "__main__":
    unittest.main()
