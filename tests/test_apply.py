"""Tests for theme/apply.py curated themes, wallpaper grading, light mode, and state handling."""
import importlib.util
import json
import math
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import tomllib
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
APPLY = REPO / "theme/apply.py"
EXPECTED_THEMES = {
    "catppuccin", "cyberpunk", "dracula", "everforest", "github-light", "gruvbox", "iro", "chameleon",
    "night-owl", "noir", "nord", "oceanic-next", "onedark", "shades-of-purple", "solarized",
    "sunset-aurant", "synthwave-84", "tokyo-dark",
}


class ApplyStateTests(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        os.symlink(REPO, self.home / "dotfiles")
        stubs = self.home / "stubs"
        stubs.mkdir()
        scripts = {n: "exit 0" for n in ("qs", "niri")}
        scripts["pkill"] = 'echo "$*" >> "$HOME/pkill.log"'
        scripts["swaybg"] = "trap 'exit 0' TERM\ni=0; while [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done"
        scripts["ffprobe"] = "echo 3840,2160"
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

    def test_a_saved_theme_taken_out_of_the_catalog_moves_to_the_one_that_replaced_it(self):
        for gone, kept in (("sunset-saffron", "sunset-aurant"), ("tokyo-storm", "tokyo-dark"), ("arcdark", "oceanic-next"), ("atomdark", "onedark")):
            self.write_state(json.dumps({"theme": gone}))
            self.apply()
            self.assertEqual((self.saved()["theme"], self.theme_json()["theme"]), (kept, kept), gone)
        self.write_state(json.dumps({"theme": "no-such-theme"}))
        self.apply()
        self.assertEqual(self.saved()["theme"], "iro", "anything else still goes to the default")

    def test_the_shell_keeps_one_card_depth_while_apps_get_the_themes_own(self):
        sys.path.insert(0, str(REPO / "theme"))
        import apply as engine
        catalog = json.loads((REPO / "theme/colors.json").read_text())["themes"]
        self.apply("--theme", "nord")
        t = self.theme_json()
        for key, most in engine.SHELL_SURFACE_MAX.items():
            L, a, b = engine._oklab(t[key])
            L0, a0, b0 = engine._oklab(catalog["nord"][key])
            self.assertLessEqual(L, most + 0.005, f"nord {key} in the shell: {t[key]}")
            self.assertLess(L, L0 - 0.02, f"nord {key} is lighter than the shell's depth, so it is lowered")
            self.assertAlmostEqual(math.degrees(math.atan2(b, a)), math.degrees(math.atan2(b0, a0)), delta=6, msg=f"nord {key} keeps its tint (8-bit rounding moves a dark hue a few degrees)")
        niri = (self.cache / "niri.kdl").read_text()
        self.assertIn(f'inactive-color "{t["border"]}"', niri, "niri's window borders: the shell's border, not the theme's own")
        self.assertNotEqual(t["border"], catalog["nord"]["border"])
        css = (self.cache / "gtk-4.css").read_text()
        self.assertIn(f"--window-bg-color: {catalog['nord']['background']};", css, "apps keep the theme's own depth")
        self.apply("--theme", "cyberpunk")
        self.assertEqual(self.theme_json()["surface_variant"], catalog["cyberpunk"]["surface_variant"], "a theme already that deep is left alone")
        self.apply("--theme", "github-light")
        self.assertEqual(self.theme_json()["background"], catalog["github-light"]["background"], "light themes are left alone")

    def test_chameleon_follows_the_wallpaper_and_falls_back_to_iros_colors(self):
        sys.path.insert(0, str(REPO / "theme"))
        import chameleon
        catalog = json.loads((REPO / "theme/colors.json").read_text())["themes"]
        self.assertTrue(catalog["chameleon"]["dynamic"] and catalog["chameleon"]["neutral"])
        pic = self.picture("wall.png")
        made = dict(catalog["iro"], accent="#83d5c4", support="#d1bcfe", name="Chameleon")
        self.cache.mkdir(parents=True, exist_ok=True)
        (self.cache / "chameleon.json").write_text(json.dumps({"key": chameleon._key(pic), "theme": made}))
        self.apply("--theme", "chameleon", "--wallpaper", pic, "--theme-wallpaper", "on")
        t = self.theme_json()
        self.assertEqual((t["theme"], t["accent"], t["support_color"]), ("chameleon", "#83d5c4", "#d1bcfe"), "made from the wallpaper")
        log = self.home / "ffmpeg.log"
        self.assertFalse(log.exists() and "lut3d" in log.read_text(), "never tinted toward itself")
        (self.cache / "chameleon.json").unlink()
        stub = self.home / "stubs/ffmpeg"
        stub.write_text("#!/bin/sh\nhead -c 6912 /dev/zero\n")
        self.apply("--theme", "chameleon")
        accent = self.theme_json()["accent"]
        self.assertEqual({accent[1:3], accent[3:5]}, {accent[5:7]}, "a picture without color: black and white")
        (self.cache / "chameleon.json").unlink()
        stub.write_text("#!/bin/sh\nexit 1\n")
        self.apply("--theme", "chameleon")
        self.assertEqual(self.theme_json()["accent"], catalog["chameleon"]["accent"], "it can't be read: Iro's colors")

    def test_a_saved_material_you_becomes_chameleon(self):
        self.cache.mkdir(parents=True, exist_ok=True)
        (self.cache / "state.json").write_text(json.dumps({"theme": "material-you"}))
        self.apply()
        self.assertEqual(self.theme_json()["theme"], "chameleon")

    def test_catalog_has_the_18_themes_and_iro_default(self):
        catalog = json.loads((REPO / "theme/colors.json").read_text())
        self.assertEqual(set(catalog["themes"].keys()), EXPECTED_THEMES)
        self.assertEqual(catalog["default"]["theme"], "iro")
        self.assertFalse(catalog["default"]["theme_wallpaper"])
        self.assertEqual(catalog["default"]["theme_wallpaper_strength"], 50)
        self.apply()
        t = self.theme_json()
        self.assertEqual((t["theme"], t["light"], t["theme_wallpaper"], t["theme_wallpaper_strength"]), ("iro", False, False, 50))
        self.assertEqual(os.path.realpath(t["wallpaper"]), str(REPO / "theme/wallpapers/night-clouds.jpg"))

    def test_a_saved_wallpaper_that_is_gone_becomes_the_default(self):
        self.cache.mkdir(parents=True, exist_ok=True)
        (self.cache / "state.json").write_text(json.dumps({"wallpaper": str(REPO / "theme/default-wallpaper.png")}))
        self.apply()
        self.assertEqual(os.path.realpath(self.theme_json()["wallpaper"]), str(REPO / "theme/wallpapers/night-clouds.jpg"))

    def test_every_curated_theme_applies_cleanly_and_keeps_readable_contrast(self):
        def lum(color):
            parts = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
            r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)
            return 0.2126 * r + 0.7152 * g + 0.0722 * b

        def cr(a, b):
            la, lb = lum(a), lum(b)
            return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)

        sys.path.insert(0, str(REPO / "theme"))
        import apply as engine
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
            want_bg = catalog[sample]["background"] if catalog[sample].get("light") else engine.shell_surface(catalog[sample]["background"], "background")
            self.assertEqual(t["background"], want_bg, "the shell's background: the theme's, no lighter than its card depth")
            self.assertEqual(t["accent"], catalog[sample]["accent"])
            self.assertEqual(t["support_color"], catalog[sample]["support"])
            self.assertEqual(t["ansi"], catalog[sample]["ansi"])
            for status, name in (("success", "green"), ("warning", "yellow"), ("info", "blue")):
                self.assertIn(t[status], (catalog[sample]["ansi"]["normal"][name], catalog[sample]["ansi"]["bright"][name]),
                              f"{sample}: {status} is the theme's own {name}")
                self.assertGreaterEqual(cr(t[status], t["background"]), 3.0, f"{sample}: {status} stands out")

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

    def test_switching_theme_grades_the_wallpaper_when_enabled(self):
        log = self.home / "ffmpeg.log"
        def grades():
            return [line for line in (log.read_text().splitlines() if log.exists() else []) if "lut3d=file=" in line]
        cubes = self.cache / "wallpapers/grades"
        wp = self.picture("wall.png")
        self.apply("--wallpaper", wp, "--theme", "nord", "--theme-wallpaper", "on")
        self.assertEqual(len(grades()), 1, "the wallpaper went through Nord's grade")
        self.assertTrue(any(f.name.startswith("nord.") and f.name.endswith(".50.cube") for f in cubes.iterdir()), "the grade is kept")
        self.assertIn(".nord.", grades()[-1])
        self.apply("--theme", "dracula")
        self.assertEqual(len(grades()), 2, "switching theme grades it for the new theme")
        self.assertIn(".dracula.", grades()[-1])
        self.apply("--theme-wallpaper-strength", "70")
        self.assertEqual(len(grades()), 3, "changing tint strength grades it again")
        self.assertIn(".70.cube", grades()[-1])
        self.assertEqual(self.theme_json()["theme_wallpaper_strength"], 70)
        self.assertNotEqual(self.apply("--theme-wallpaper-strength", "5", ok=False).returncode, 0)
        self.apply("--theme", "iro")
        self.assertEqual(len(grades()), 3, "Iro leaves the picture as it is: no grade")
        self.assertEqual(os.path.realpath(self.theme_json()["wallpaper"]), os.path.realpath(wp))
        self.apply("--theme", "nord", "--theme-wallpaper", "off")
        self.assertEqual(len(grades()), 3, "off skips the grade")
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
        self.assertEqual(state["border_radius"], 16)
        self.assertNotIn("anim_speed", state, "a speed saved before it stopped being a setting is dropped")
        self.assertNotIn("base", state)
        self.assertNotIn("auto_accent", state)
        self.assertIn("border_radius", res.stderr)

    def test_reset_drops_saved_overrides(self):
        self.write_state(json.dumps({"theme": "dracula", "theme_wallpaper": True, "wallpaper_transition": "wave"}))
        self.apply("--reset")
        self.assertEqual((self.saved()["theme"], self.saved()["theme_wallpaper"]), ("iro", False))
        self.assertNotIn("wallpaper_transition", self.saved())

    def test_animation_speed_is_not_a_setting(self):
        res = self.apply("--anim-speed", "0.6", ok=False)
        self.assertNotEqual(res.returncode, 0, "the option is gone")
        self.assertFalse(self.state.exists())
        self.write_state(json.dumps({"theme": "nord", "anim_speed": 1.4}))
        self.apply()
        self.assertNotIn("anim_speed", self.saved())
        self.assertNotIn("anim_speed", self.theme_json(), "the shell keeps its one pace")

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
        for line in ("--window-bg-color: #11111d;", "--sidebar-bg-color: #1a1a2a;", "--accent-bg-color: #cba6f7;",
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
        self.assertIn("gtk-theme adw-gtk3", lines)
        self.assertIn("cursor-theme Windows-11-Cursors-Concept-Light", lines)
        self.assertIn("high-contrast true", lines)
        self.assertIn("high-contrast false", lines)
        niri_light = (self.cache / "niri.kdl").read_text()
        self.assertIn('xcursor-theme "Windows-11-Cursors-Concept-Light"', niri_light)
        self.assertIn("xcursor-size 24", niri_light)
        log.unlink()
        self.apply("--theme", "nord")
        lines = log.read_text().splitlines()
        self.assertIn("color-scheme prefer-dark", lines)
        self.assertIn("gtk-theme adw-gtk3-dark", lines)
        self.assertIn("cursor-theme Windows-11-Cursors-Concept-Dark", lines)
        self.assertIn('xcursor-theme "Windows-11-Cursors-Concept-Dark"', (self.cache / "niri.kdl").read_text())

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

    def test_blur_grain_and_window_opacity_reach_niri_kitty_and_files(self):
        def read(name):
            return (self.cache / name).read_text()

        self.apply()
        self.assertEqual([self.theme_json()["blur"], self.theme_json()["grain"], self.theme_json()["window_opacity"]], [50, 50, 0.95])
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 3\s*offset 3.0\s*noise 0.05\s*\}")
        self.apply("--window-opacity", "0.65")
        self.assertIn("background_opacity 0.65\n", read("kitty.conf"))
        self.assertIn(", 0.65);", read("gtk-4.css"))
        self.apply("--blur", "100", "--grain", "60")
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 3.0\s*noise 0.06\s*\}")
        self.assertEqual(self.theme_json()["window_opacity"], 0.65, "saved window opacity is preserved")
        self.assertIn("background_opacity 0.65\n", read("kitty.conf"))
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
        sys.path.insert(0, str(REPO / "theme"))
        import apply as engine
        rim = engine.shell_surface(json.loads((REPO / "theme/colors.json").read_text())["themes"]["tokyo-dark"]["border"], "border")
        self.assertIn(f'active-color "{rim}"', border())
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
        self.assertEqual((self.kitty()["color88"], self.kitty()["color95"]), ("#7aa2f7", "#bb9af7"))

    def test_tmux_gets_the_terminal_color_that_holds_the_accent(self):
        self.apply("--theme", "tokyo-dark")
        slot = re.fullmatch(r"set -g @accent (\d+)\n", (self.cache / "tmux.conf").read_text())[1]
        self.assertEqual(self.kitty()[f"color{slot}"], "#7aa2f7")

    def test_yazi_uses_the_themes_own_accent_and_surfaces_and_stays_readable(self):
        """Yazi's file names colors and slots only; kitty has to hold each slot, and they have to suit every theme."""
        def styles(value):
            if isinstance(value, dict):
                yield from [value] if value.keys() & {"fg", "bg"} else []
                value = list(value.values())
            for item in value if isinstance(value, list) else []:
                yield from styles(item)
        look = tomllib.loads((REPO / "yazi/.config/yazi/theme.toml").read_text())
        slots = {s[k] for s in styles(look) for k in ("fg", "bg") if s.get(k, "").isdecimal()}
        themes = json.loads((REPO / "theme/colors.json").read_text())["themes"]
        row, mode, border = look["indicator"]["current"], look["mode"]["normal_main"], look["mgr"]["border_style"]
        for name in ("iro", "github-light"):
            self.apply("--theme", name)
            conf, theme = self.kitty(), themes[name]
            self.assertLessEqual({f"color{slot}" for slot in slots}, conf.keys(), "every slot is set")
            used = [conf[f"color{slot}"] for slot in (row["fg"], row["bg"], mode["fg"], mode["bg"], border["fg"])]
            self.assertEqual(used, [theme[k] for k in ("accent", "surface_variant", "background", "accent", "border")], name)
        sys.path.insert(0, str(REPO / "theme"))
        import apply as engine
        for name, theme in themes.items():
            for surface in ("surface_variant", "background"):
                self.assertGreaterEqual(engine.contrast(theme["accent"], theme[surface]), 3, f"{name}: accent on {surface}")

    def test_the_accent_gets_its_name_for_a_new_terminal(self):
        self.apply("--theme", "tokyo-dark")
        self.assertEqual((self.cache / "color-name").read_text(), "tsuyukusa\ndayflowers\n")

    def kitty(self):
        lines = (self.cache / "kitty.conf").read_text().splitlines()
        return dict(line.split(None, 1) for line in lines if line and not line.startswith("#"))

    def test_kitty_gets_the_whole_palette_and_is_told_to_reload(self):
        self.apply("--theme", "tokyo-dark")
        theme = json.loads((REPO / "theme/colors.json").read_text())["themes"]["tokyo-dark"]
        conf = self.kitty()
        self.assertEqual([conf[k] for k in ("background", "foreground", "cursor", "selection_background")],
                         [theme[k] for k in ("background", "foreground", "accent", "selection_bg")])
        names = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
        self.assertEqual([conf[f"color{i}"] for i in range(16)],
                         [theme["ansi"][kind][n] for kind in ("normal", "bright") for n in names])
        self.assertIn(f"-USR1 -x -u {os.getuid()} kitty", (self.home / "pkill.log").read_text().splitlines())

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


if __name__ == "__main__":
    unittest.main()
