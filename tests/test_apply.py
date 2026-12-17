"""Tests for theme/apply.py state handling. Desktop commands are stubbed."""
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
sys.path.insert(0, str(REPO / "theme"))
import look  # noqa: E402
import palette  # noqa: E402


class ApplyStateTests(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        os.symlink(REPO, self.home / "dotfiles")
        stubs = self.home / "stubs"
        stubs.mkdir()
        # ffmpeg answers with a solid frame of the size asked for (48x48 unless told),
        # blue for a "blue" input, black for a "black" one and red otherwise.
        # For a "slow" input it first creates a marker file, then takes a second.
        scripts = {n: "exit 0" for n in ("qs", "niri", "alacritty", "pkill")}
        # swaybg stays up for a while, then ends by itself so no test leaves it behind
        scripts["swaybg"] = "trap 'exit 0' TERM\ni=0; while [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done"
        # ffprobe: every picture is 3840x2160 (CI has no ffmpeg tools)
        scripts["ffprobe"] = "echo 3840,2160"
        scripts["ffmpeg"] = """echo "$*" >> "$HOME/ffmpeg.log"
case "$*" in *slow*) : >"$HOME/ffmpeg-running"; sleep 1 ;; esac
case "$*" in *blue*) px='\\036\\036\\310' ;; *black*) px='\\000\\000\\000' ;; *) px='\\310\\036\\036' ;; esac
n=2304; case "$*" in *scale=96:40*) n=3840 ;; esac
i=0; while [ $i -lt $n ]; do printf "$px"; i=$((i+1)); done"""
        for name, body in scripts.items():
            f = stubs / name
            f.write_text(f"#!/bin/sh\n{body}\n")
            f.chmod(0o755)
        self.env = {"HOME": str(self.home), "PATH": f"{stubs}:/usr/bin:/bin", "PYTHONDONTWRITEBYTECODE": "1",
                    "IRO_FLATPAK_SYSTEM": str(self.home / "system-flatpak"),
                    # Zen's folder, without the live theme unless a test puts it there
                    "IRO_ZEN_LIBS": str(self.home / "zen-lib")}
        self.cache = self.home / ".cache/theme"
        self.icons = self.home / ".local/share/icons/Papirus-Dark"
        # Like Papirus-Dark: sizes whose folder names link to blue drawings, one size a link
        # to another, color variants and one-color 16 px folders to leave alone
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

    def assert_failed_switch_changes_nothing(self, script, *args):
        old, new = self.picture("old.png"), self.picture("blue.png")
        self.write_state(json.dumps({"auto_accent": True, "wallpaper": old}))
        self.apply("--wallpaper", old)
        (self.cache / "wallpapers.json").write_text(json.dumps({"active": old, "wallpapers": []}))
        (self.home / "stubs/swaybg").write_text('#!/bin/sh\nexit 1\n')
        (self.home / "stubs/qs").write_text('#!/bin/sh\nexit 1\n')   # no shell: --set shows it itself and can tell

        def snapshot():
            files = {f.name: f.read_bytes() for f in self.cache.iterdir() if f.is_file() and f.suffix != ".lock"}
            return files, os.readlink(self.cache / "active-wallpaper")

        before = snapshot()
        res = subprocess.run(["python3", str(script), *args, new], env=self.env, capture_output=True, text=True)
        self.assertEqual(res.returncode, 1, res.stderr)
        self.assertIn("couldn't show blue.png", res.stderr)
        self.assertEqual(snapshot(), before)

    def test_failed_switch_changes_nothing(self):
        self.assert_failed_switch_changes_nothing(REPO / "theme/wallpaper.py", "--set")

    def test_apply_with_a_failed_switch_changes_nothing(self):
        self.assert_failed_switch_changes_nothing(APPLY, "--base", "oled", "--wallpaper")

    def picture(self, name):
        f = self.home / name
        f.write_bytes(b"x")
        return str(f)

    def while_slow(self, slow_args, other_script, *other_args):
        """Runs apply.py with `slow_args` and, while its ffmpeg is busy, a second command."""
        slow = subprocess.Popen(["python3", str(APPLY), *slow_args], env=self.env,
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
        marker = self.home / "ffmpeg-running"
        for _ in range(100):
            if marker.exists():
                break
            time.sleep(0.05)
        self.assertTrue(marker.exists(), "the slow run never reached ffmpeg")
        other = subprocess.run(["python3", str(other_script), *other_args], env=self.env,
                               capture_output=True, text=True, timeout=30)
        self.assertEqual(other.returncode, 0, other.stderr)
        _, err = slow.communicate(timeout=30)
        self.assertEqual(slow.returncode, 0, err)

    def test_concurrent_theme_changes_are_both_kept(self):
        self.apply()
        self.while_slow(["--extract-accent", self.picture("slow.png"), "--radius", "8"],
                        APPLY, "--base", "oled")
        self.assertEqual((self.saved()["border_radius"], self.saved()["base"]), (8, "oled"))
        theme = json.loads((self.cache / "theme.json").read_text())
        self.assertEqual((theme["border_radius"], theme["base"]), (8, "oled"))

    def test_wallpaper_picked_during_a_theme_change_is_kept(self):
        self.apply()
        new = self.picture("new.png")
        self.while_slow(["--extract-accent", self.picture("slow.png")],
                        REPO / "theme/wallpaper.py", "--set", new)
        self.assertEqual(self.saved()["wallpaper"], new)

    def test_list_run_does_not_bring_back_the_old_active_wallpaper(self):
        walls = self.home / "Wallpapers"
        walls.mkdir()
        old, new = walls / "old.png", walls / "new.png"
        old.write_bytes(b"x")
        new.write_bytes(b"x")
        (walls / "slow.mp4").write_bytes(b"x")  # its thumbnail keeps --list busy
        self.write_state(json.dumps({"wallpaper": str(old)}))
        script = REPO / "theme/wallpaper.py"
        listing = subprocess.Popen(["python3", str(script), "--list"], env=self.env, stdout=subprocess.PIPE, text=True)
        marker = self.home / "ffmpeg-running"
        for _ in range(100):
            if marker.exists():
                break
            time.sleep(0.05)
        self.assertTrue(marker.exists(), "--list never reached ffmpeg")
        subprocess.run(["python3", str(script), "--set", str(new)], env=self.env, check=True,
                       stdout=subprocess.DEVNULL, timeout=30)
        out, _ = listing.communicate(timeout=30)
        for data in (json.loads(out), json.loads((self.cache / "wallpapers.json").read_text())):
            self.assertEqual(data["active"], str(new))
            self.assertEqual([w["path"] for w in data["wallpapers"] if w["active"]], [str(new)])

    def test_auto_accent_follows_the_last_wallpaper(self):
        self.write_state(json.dumps({"auto_accent": True}))
        slow, blue = self.picture("slow-red.png"), self.picture("blue.png")
        self.while_slow(["--wallpaper", slow], REPO / "theme/wallpaper.py", "--set", blue)
        state = self.saved()
        self.assertEqual(state["wallpaper"], blue)
        red, _, blue_channel = (int(state["accent"][i:i + 2], 16) for i in (1, 3, 5))
        self.assertGreater(blue_channel, red, state["accent"])

    def test_extracted_accent_does_not_override_a_manual_one(self):
        self.write_state(json.dumps({"auto_accent": False, "accent": "#00ff00"}))
        self.apply("--extract-accent", "--keep-auto-accent")
        self.assertEqual(self.saved()["accent"], "#00ff00")

    def test_muted_text_is_readable_on_every_base(self):
        def luminance(color):
            parts = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
            r, g, b = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts)
            return 0.2126 * r + 0.7152 * g + 0.0722 * b

        for name, base in json.loads((REPO / "theme/colors.json").read_text())["bases"].items():
            for under in ("background", "surface", "surface_variant"):
                light, dark = luminance(base["foreground_muted"]) + 0.05, luminance(base[under]) + 0.05
                self.assertGreaterEqual(light / dark, 4.5, f"{name}: muted text on {under}")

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
        self.apply("--base", "oled", "--accent", "#123456")
        css = (self.cache / "gtk-4.css").read_text()
        blocks = {b.split("{")[0].split("*/")[-1].strip(): b.split("{")[1] for b in css.split("}") if "{" in b}
        root = blocks.pop(":root")
        for line in ("--window-bg-color: #000000;", "--sidebar-bg-color: #0a0a0a;", "--accent-bg-color: #123456;",
                     "--accent-fg-color: #ffffff;"):
            self.assertIn(line, root)
        self.assertEqual([name for name, body in blocks.items() if "alpha(" in body], ["window.view"])
        self.assertIn('import url("../../.cache/theme/gtk-4.css")', (REPO / "gtk/.config/gtk-4.0/gtk.css").read_text())

    def test_folder_icons_follow_the_accent_and_leave_the_rest_alone(self):
        self.apply()
        self.assertEqual(self.saved()["folder_icons"], "muted")
        self.assertTrue(self.icons.exists())
        self.apply("--folder-icons", "original")
        self.assertFalse(self.icons.exists())
        self.apply("--folder-icons", "neutral", "--accent", "#ff0000")
        for size in ("64x64", "64x64@2x"):
            self.assertEqual(sorted(p.name for p in (self.icons / size / "places").iterdir()),
                             ["folder-music.svg", "folder.svg", "user-home.svg"])
        self.assertFalse((self.icons / "16x16").exists())
        self.assertTrue((self.icons / "64x64@2x/places/user-home.svg").read_text().endswith(" #ff0000"))
        self.apply("--accent", "#00ff00")
        self.assertTrue((self.icons / "64x64/places/folder-music.svg").read_text().endswith(" #00ff00"))
        folder = (self.icons / "64x64/places/folder.svg").read_text()
        self.assertIn("#123456", folder)
        self.assertIn("#e4e4e4", folder)
        self.assertNotRegex(folder, "(?i)#4877b1|#5294e2|#1d344f")
        self.assertEqual(json.loads((self.cache / "theme.json").read_text())["folder_icons"], "neutral")
        self.apply("--folder-icons", "original")
        self.assertFalse(self.icons.exists())

    def test_folder_icons_from_before_papirus_are_cleared_once(self):
        old = self.home / ".local/share/icons/Adwaita/scalable/places"
        old.mkdir(parents=True)
        (old / "folder.svg").write_text("<!-- Generated by the Iro Shell theme engine --><svg/>")
        (old / "mine.svg").write_text("<svg/>")
        self.apply("--folder-icons", "muted")
        self.assertEqual([p.name for p in old.iterdir()], ["mine.svg"])

    def test_the_settings_page_previews_the_real_folder_colors(self):
        # case_colors.qml expects the same colors of the previews
        seen = []
        for base, style, accent in (
                ("minimal", "neutral", "#f39f4d"), ("minimal", "muted", "#f39f4d"), ("minimal", "accent", "#f39f4d"),
                ("grayish", "neutral", "#90d5ff"), ("grayish", "muted", "#90d5ff"), ("grayish", "accent", "#90d5ff")):
            self.apply("--base", base, "--folder-icons", style, "--accent", accent)
            seen.append(re.findall("#[0-9a-f]{6}", (self.icons / "64x64/places/folder.svg").read_text())[:3:2])
        self.assertEqual(seen, [
            ["#444444", "#5b5b5b"], ["#675646", "#796958"], ["#bb7c3e", "#f6ba7f"],
            [seen[3][0], "#65676b"], [seen[4][0], "#6d7d88"], [seen[5][0], "#afe1ff"]])
        # ThemePalette.qml has its own copy of the bases, for the previews
        page = (REPO / "quickshell/.config/quickshell/components/ThemePalette.qml").read_text()
        for name, base in json.loads((REPO / "theme/colors.json").read_text())["bases"].items():
            colors = ", ".join(f'{k}: "{v}"' for k, v in base.items() if k != "name")
            self.assertIn(f"{name}: {{ {colors} }}", page)

    def test_running_apps_are_told_when_the_folder_icons_change(self):
        self.apply("--folder-icons", "neutral", "--accent", "#ff0000")
        folders = (self.icons, self.icons.parent)
        for accent, told in (("#00ff00", True), ("#00ff00", False)):
            for f in folders:
                os.utime(f, (1, 1))
            self.apply("--accent", accent)
            self.assertEqual([f.stat().st_mtime > 1 for f in folders], [told, told])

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

    def test_folder_icons_that_cannot_be_written_do_not_stop_the_theme(self):
        (self.home / ".local/share").mkdir(parents=True)
        (self.home / ".local/share/icons").write_text("not a folder")
        self.assertIn("folder icons", self.apply("--folder-icons", "accent").stderr)
        self.assertEqual(self.saved()["folder_icons"], "accent")
        self.assertTrue((self.cache / "theme.json").exists())

    def test_gtk_apps_reread_their_colors_only_when_they_changed(self):
        log, value = self.home / "gsettings.log", self.home / "contrast"
        stub = self.home / "stubs/gsettings"
        stub.write_text('#!/bin/sh\n[ "$1" = get ] && exec cat "$HOME/contrast"\n'
                        'echo "$4" >>"$HOME/gsettings.log"; echo "$4" >"$HOME/contrast"\n')
        stub.chmod(0o755)
        value.write_text("false\n")
        self.apply("--accent", "#ff0000")
        self.assertFalse(log.exists(), "outside a desktop session")
        self.env["WAYLAND_DISPLAY"] = "wayland-test"
        self.apply("--accent", "#ff0000")
        self.assertFalse(log.exists(), "the same colors")
        for setting, flips in (("false", ["true", "false"]), ("true", ["false", "true"])):
            value.write_text(setting + "\n")
            self.apply("--accent", "#00ff00" if setting == "false" else "#0000ff")
            self.assertEqual(log.read_text().split(), flips)
            log.unlink()
        value.write_text("")
        self.apply("--accent", "#ffffff")
        self.assertFalse(log.exists(), "the setting is unknown")

    def test_shadows_are_kept_and_the_windows_one_reaches_niri(self):
        def niri():
            return (self.cache / "niri.kdl").read_text()

        def theme():
            return json.loads((self.cache / "theme.json").read_text())

        self.apply()
        self.assertEqual([theme()["frame_shadow"], theme()["window_shadow"]], ["off", "off"])
        self.assertRegex(niri(), r"shadow \{\s*off\s*\}")
        self.apply("--frame-shadow", "soft", "--window-shadow", "deep")
        self.assertEqual([self.saved()["frame_shadow"], self.saved()["window_shadow"]], ["soft", "deep"])
        self.assertEqual(theme()["frame_shadow"], "soft")
        self.assertIn('softness 48', niri())
        self.assertIn('color "#000000b3"', niri())
        self.apply("--accent", "#ff0000")
        self.assertEqual(theme()["window_shadow"], "deep", "kept by later changes")
        self.apply("--window-shadow", "off")
        self.assertRegex(niri(), r"shadow \{\s*off\s*\}")
        self.assertEqual(theme()["frame_shadow"], "soft", "each on its own")
        self.write_state('{"frame_shadow": "sideways", "window_shadow": "faint"}')
        self.apply()
        self.assertEqual([theme()["frame_shadow"], theme()["window_shadow"]], ["off", "faint"])

    def test_blur_and_window_opacity_are_kept_and_reach_niri_alacritty_and_files(self):
        def read(name):
            return (self.cache / name).read_text()

        def theme():
            return json.loads(read("theme.json"))

        self.apply()
        self.assertEqual([theme()["blur"], theme()["window_opacity"]], [80, 0.95])
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 2.4\s*noise 0.05\s*\}", "Iro's default")
        self.assertRegex(read("alacritty.toml"), r"\[window\]\nopacity = 0.95\n")
        self.assertIn(", 0.95);", read("gtk-4.css"))
        self.apply("--blur", "100", "--window-opacity", "0.65")
        self.assertEqual([self.saved()["blur"], self.saved()["window_opacity"]], [100, 0.65])
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 3.0")
        self.assertIn("opacity = 0.65\n", read("alacritty.toml"))
        self.assertIn(", 0.65);", read("gtk-4.css"))
        self.apply("--accent", "#ff0000")
        self.assertEqual([theme()["blur"], theme()["window_opacity"]], [100, 0.65], "kept by later changes")
        self.apply("--blur", "0")
        self.assertRegex(read("niri.kdl"), r"blur \{\s*off\s*\}")
        self.assertEqual(theme()["window_opacity"], 0.65, "each on its own")
        for bad in (("--blur", "101"), ("--window-opacity", "0.3")):
            self.assertNotEqual(self.apply(*bad, ok=False).returncode, 0, bad)
        self.write_state('{"blur": "foggy", "window_opacity": 0.3}')
        self.apply()
        self.assertEqual([theme()["blur"], theme()["window_opacity"]], [80, 0.95])

    def test_over_a_dark_glass_the_windows_let_more_through_and_the_setting_is_kept(self):
        def read(name):
            return (self.cache / name).read_text()

        def glass(behind, level=0.1):
            self.cache.mkdir(parents=True, exist_ok=True)
            (self.cache / "wallpaper_glass.json").write_text(json.dumps({"level": level, "behind": behind}))

        glass(0.5)
        self.apply("--base", "oled", "--window-opacity", "0.95")
        theme = json.loads(read("theme.json"))
        self.assertEqual([theme["window_opacity"], theme["window_opacity_shown"]], [0.95, 0.83], "the theme's is kept")
        self.assertIn("opacity = 0.83\n", read("alacritty.toml"))
        self.assertIn("alpha(#000000, 0.83);", read("gtk-4.css"))
        glass(0.9, level=0.05)
        self.apply()
        self.assertIn("opacity = 0.9\n", read("alacritty.toml"), "bright behind the windows: solid, however dark the rest")
        (self.cache / "wallpaper_glass.json").write_text('{"level": 0.1}')
        self.apply()
        self.assertIn("opacity = 0.95\n", read("alacritty.toml"), "a glass measured before the windows' measure")
        (self.cache / "wallpaper_glass.json").unlink()
        self.apply()
        self.assertIn("opacity = 0.95\n", read("alacritty.toml"), "an unknown glass too")

    def test_grain_is_kept_and_becomes_niris_blur_noise(self):
        def read(name):
            return (self.cache / name).read_text()

        def theme():
            return json.loads(read("theme.json"))

        self.apply()
        self.assertEqual(theme()["grain"], 50)
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 2.4\s*noise 0.05\s*\}")
        self.apply("--grain", "60")
        self.assertEqual(self.saved()["grain"], 60)
        self.assertRegex(read("niri.kdl"), r"blur \{\s*passes 4\s*offset 2.4\s*noise 0.06\s*\}")
        self.apply("--grain", "0")
        self.assertRegex(read("niri.kdl"), r"noise 0\s*\}")
        self.apply("--grain", "100", "--blur", "100")
        self.assertRegex(read("niri.kdl"), r"passes 4\s*offset 3.0\s*noise 0.1\s*\}")
        self.apply("--accent", "#ff0000")
        self.assertEqual([theme()["blur"], theme()["grain"]], [100, 100], "kept by later changes")
        self.apply("--blur", "0")
        self.assertRegex(read("niri.kdl"), r"blur \{\s*off\s*\}")
        self.assertEqual(theme()["grain"], 100, "kept while the blur is off")
        for bad in (("--grain", "101"), ("--grain", "-1")):
            self.assertNotEqual(self.apply(*bad, ok=False).returncode, 0, bad)
        self.write_state('{"grain": "sandy"}')
        self.apply()
        self.assertEqual(theme()["grain"], 50)

    def test_the_shells_glass_is_made_again_when_the_blur_or_grain_changes(self):
        log = self.home / "ffmpeg.log"

        def glass_runs():
            return [line for line in log.read_text().splitlines() if "wallpaper_glass" in line] if log.exists() else []

        self.apply()
        self.assertEqual(glass_runs(), [], "nothing about the blur asked")
        self.apply("--blur", "100")
        self.assertEqual(len(glass_runs()), 1)
        self.assertIn("gblur=sigma=", glass_runs()[-1])
        self.apply("--grain", "0")
        self.assertEqual(len(glass_runs()), 2)
        self.assertNotIn("noise=", glass_runs()[-1], "no grain")
        self.apply("--accent", "#ff0000")
        self.assertEqual(len(glass_runs()), 2, "other settings leave it")
        self.apply("--blur", "0")
        self.assertEqual(len(glass_runs()), 3)
        self.assertNotIn("gblur", glass_runs()[-1], "off: the wallpaper as it is")
        self.assertIn("gblur", glass_runs()[0])

    def test_more_blur_reaches_further_and_the_offset_stays_clean(self):
        import importlib.util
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

    def test_the_focused_border_is_lit_from_the_top_with_a_muted_accent(self):
        self.apply("--base", "minimal", "--accent", "#e0b55f", "--focus-border", "lit")
        niri = (self.cache / "niri.kdl").read_text()
        border = niri[niri.index("    border {"):]
        border = border[:border.index("}")]
        self.assertIn('active-gradient from="#c4ae84" to="#2a2a2a" angle=180', border, "half accent, half gray, down to the base's border")
        self.assertIn('inactive-color "#2a2a2a"', border)
        self.assertNotIn("#e0b55f", border, "the full accent is gone from the border")
        self.apply("--accent", "#4ade80")
        self.assertIn('active-gradient from="#79c394"', (self.cache / "niri.kdl").read_text(), "follows the accent")

    def test_the_focus_border_style_and_width_are_kept_and_reach_niri(self):
        def border():
            niri = (self.cache / "niri.kdl").read_text()
            block = niri[niri.index("    border {"):]
            return block[:block.index("}")]

        def theme():
            return json.loads((self.cache / "theme.json").read_text())

        self.apply("--base", "minimal", "--accent", "#e0b55f")
        self.assertEqual([theme()["focus_border"], theme()["border_width"]], ["plain", 1])
        self.assertIn("width 1\n", border())
        self.assertIn('active-color "#2a2a2a"', border(), "the focused window is plain gray by default")
        self.assertNotIn("active-gradient", border())
        expected = {
            "accent": ('active-color "#e0b55f"', None),
            "soft": ('active-color "#c4ae84"', None),
            "neutral": ('active-color "#8c8c8c"', None),
            "spread": ('active-color "#e0b55f"', 'active-gradient from="#e0b55f" to="#5b5b5b" angle=135 relative-to="workspace-view"'),
            "plain": ('active-color "#2a2a2a"', None),
            "lit": ('active-color "#c4ae84"', 'active-gradient from="#c4ae84" to="#2a2a2a" angle=180'),
        }
        for style, (color, gradient) in expected.items():
            self.apply("--focus-border", style)
            b = border()
            self.assertIn(color, b, style)
            self.assertIn('inactive-color "#2a2a2a"', b, "the other windows keep the base's border")
            if gradient:
                self.assertIn(gradient, b, style)
            else:
                self.assertNotIn("active-gradient", b, f"{style} is one color all around")
        self.apply("--focus-border", "neutral", "--border-width", "3")
        self.apply("--accent", "#4ade80")
        self.assertEqual([self.saved()["focus_border"], self.saved()["border_width"]], ["neutral", 3], "kept by later changes")
        self.assertIn("width 3\n", border())
        for bad in (("--focus-border", "glow"), ("--border-width", "4")):
            self.assertNotEqual(self.apply(*bad, ok=False).returncode, 0, bad)
        self.write_state('{"focus_border": "glow", "border_width": true}')
        self.apply()
        self.assertEqual([theme()["focus_border"], theme()["border_width"]], ["plain", 1])

    def niri_animations(self):
        text = (self.cache / "niri.kdl").read_text()
        return text[text.index("animations {"):]

    def test_window_animation_style_is_kept_and_reaches_niri(self):
        blocks = {}
        for style in ("grow", "slide", "ink", "bounce"):
            self.apply("--anim-style", style, "--anim-speed", "0.6", "--accent", "#ff0000")
            self.assertEqual(self.saved()["anim_style"], style)
            self.assertEqual(json.loads((self.cache / "theme.json").read_text())["anim_style"], style)
            blocks[style] = self.niri_animations()
            self.assertIn("slowdown 0.6", blocks[style], style)
            self.assertIn("window-open", blocks[style], style)
            self.assertIn("window-close", blocks[style], style)
        self.assertEqual(len(set(blocks.values())), 4, "each style is its own")
        self.assertIn("resize_color", blocks["slide"], "slide resizes without stretching")
        self.assertIn("vec3(1.000, 0.000, 0.000)", blocks["ink"], "ink uses the accent")
        self.apply("--anim-style", "ink", "--accent", "#0000ff")
        self.assertIn("vec3(0.000, 0.000, 1.000)", self.niri_animations(), "and follows it")
        self.assertIn("damping-ratio=0.8", blocks["bounce"], "bounce springs overshoot")
        self.assertNotIn("damping-ratio=0.8", blocks["grow"], "grow's don't")

    def test_speed_off_turns_off_every_style(self):
        self.apply("--anim-style", "ink", "--anim-speed", "0")
        self.assertEqual(self.niri_animations().split("}")[0].split(), ["animations", "{", "off"])
        self.assertEqual(self.saved()["anim_style"], "ink", "the style is kept for when animations come back")

    def test_unknown_style_is_refused_and_a_saved_one_falls_back(self):
        res = self.apply("--anim-style", "wobble", ok=False)
        self.assertNotEqual(res.returncode, 0)
        self.write_state(json.dumps({"anim_style": "wobble", "base": "oled"}))
        res = self.apply()
        self.assertEqual((self.saved()["anim_style"], self.saved()["base"]), ("grow", "oled"))
        self.assertIn("anim_style", res.stderr)


    def btop_colors(self):
        link = self.home / ".config/btop/themes/iro.theme"
        self.assertEqual(link.resolve(), (self.cache / "btop.theme").resolve(), "btop finds the theme as iro")
        return dict(re.findall(r'^theme\[(\w+)\]="([^"]*)"$', link.read_text(), re.M))

    def test_btop_follows_the_theme(self):
        self.apply("--base", "oled", "--accent", "#00ff00")
        colors = self.btop_colors()
        catalog = json.loads((REPO / "theme/colors.json").read_text())
        self.assertEqual(colors["main_bg"], "", "the terminal's background shows through")
        self.assertEqual(colors["main_fg"], catalog["bases"]["oled"]["foreground"])
        self.assertEqual((colors["hi_fg"], colors["used_mid"]), ("#00ff00", "#00ff00"))
        self.assertEqual({colors[f"{g}_mid"] for g in ("cpu", "temp", "process", "free", "download")}, {"#00ff00"},
                         "every graph ramps through the accent, CPU and temperatures too")
        self.assertNotIn(catalog["ansi"]["normal"]["red"], colors.values())
        self.apply("--base", "minimal", "--accent", "#0000ff")
        colors = self.btop_colors()
        self.assertEqual((colors["hi_fg"], colors["main_fg"]), ("#0000ff", catalog["bases"]["minimal"]["foreground"]))

    def test_btops_idle_processes_are_readable(self):
        # proc_colors paints idle processes with the CPU ramp's start; proc_gradient still fades the rows to inactive_fg
        self.apply("--base", "oled", "--accent", "#ff00ff", "--support", "off")
        colors = self.btop_colors()
        oled = json.loads((REPO / "theme/colors.json").read_text())["bases"]["oled"]
        self.assertEqual(oled["foreground_muted"], "#828282")
        self.assertEqual(colors["inactive_fg"], "#828282", "the fade to the bottom ends in the muted gray, as it always has")
        self.assertEqual(colors["graph_text"], "#828282", "the graphs' own text stays muted")
        self.assertEqual({colors[f"{g}_start"] for g in ("cpu", "temp", "process")}, {"#bf00bf"},
                         "three quarters of the way to the accent, not a dark shade of it")
        self.assertEqual(colors["used_start"], "#730073", "the meters' ramps start dim as before")

    def test_btop_theme_of_the_users_own_is_left_alone(self):
        own = self.home / ".config/btop/themes/iro.theme"
        own.parent.mkdir(parents=True)
        own.write_text('theme[main_fg]="#123456"\n')
        self.apply()
        self.assertEqual(own.read_text(), 'theme[main_fg]="#123456"\n')
        self.assertTrue((self.cache / "btop.theme").exists())

    def test_running_btop_is_told_to_reload(self):
        calls = self.home / "pkill-calls"
        (self.home / "stubs/pkill").write_text(f'#!/bin/sh\necho "$*" >> "{calls}"\n')
        self.apply("--accent", "#00ff00")
        self.assertIn(f"-USR2 -x -u {os.getuid()} btop", calls.read_text().splitlines())


    # components/ThemePalette.qml is expected to give the same colors (tests/qml/case_colors.qml)
    def test_the_color_step_reaches_every_file_and_keeps_the_chosen_accent(self):
        def theme():
            return json.loads((self.cache / "theme.json").read_text())

        def shown():
            t = theme()
            return [t[k] for k in ("accent", "background", "surface_variant", "border", "foreground", "foreground_muted")]

        self.apply("--base", "minimal", "--accent", "#61c7db")
        self.assertEqual(theme()["color"], "accent", "the default")
        self.assertEqual(shown(), ["#61c7db", "#111111", "#222222", "#2a2a2a", "#e0e0e0", "#8c8c8c"], "the base's own grays")
        self.apply("--color", "soft")
        self.assertEqual(shown(), ["#61c7db", "#0f1212", "#1f2323", "#262b2c", "#dee0e1", "#878d8f"])
        self.assertIn('background = "#0f1212"', (self.cache / "alacritty.toml").read_text())
        self.assertIn('inactive-color "#262b2c"', (self.cache / "niri.kdl").read_text())
        self.assertIn("--window-bg-color: #0f1212;", (self.cache / "gtk-4.css").read_text())
        self.apply("--color", "rich")
        self.assertEqual(shown(), ["#70d5e9", "#0b1214", "#1c2325", "#212c2e", "#dce1e2", "#818e91"],
                         "more of the hue, and the accent as colorful as Material's")
        self.assertEqual(theme()["chosen_accent"], "#61c7db")
        self.assertNotEqual(self.apply("--color", "none", ok=False).returncode, 0, "no color is a gray accent")
        self.write_state('{"color": "none", "accent": "#61c7db", "auto_accent": true, "base": "minimal"}')
        self.apply()
        self.assertEqual(shown(), ["#e0e0e0", "#111111", "#222222", "#2a2a2a", "#e0e0e0", "#8c8c8c"],
                         "a saved none becomes the gray accent it showed")
        self.assertEqual([self.saved()[k] for k in ("color", "accent", "auto_accent")], ["accent", "#e0e0e0", False])
        self.apply("--color", "soft", "--accent", "#e0e0e0")
        self.assertEqual(shown()[1], "#111111", "a gray accent has no hue to spread")
        self.assertNotEqual(self.apply("--color", "loud", ok=False).returncode, 0)
        self.write_state('{"color": "loud", "accent": "#61c7db", "base": "minimal"}')
        self.apply()
        self.assertEqual([theme()["color"], theme()["background"]], ["accent", "#111111"])

    def test_border_width_zero_turns_the_borders_off(self):
        self.apply("--border-width", "0")
        niri = (self.cache / "niri.kdl").read_text()
        block = niri[niri.index("    border {"):]
        self.assertEqual(block[:block.index("}") + 1], "    border {\n        off\n    }")
        self.assertEqual([self.saved()["border_width"], json.loads((self.cache / "theme.json").read_text())["border_width"]], [0, 0])
        self.apply("--accent", "#4ade80")
        self.assertEqual(self.saved()["border_width"], 0, "kept by later changes")

    def test_the_look_follows_the_wallpaper_until_one_is_chosen(self):
        def look():
            t = json.loads((self.cache / "theme.json").read_text())
            return [t["base"], t["color"], t["auto_look"]]

        red, black = self.picture("red.png"), self.picture("black.png")
        self.write_state(json.dumps({"auto_accent": True, "wallpaper": red, "base": "grayish", "color": "soft"}))
        self.apply("--auto-accent", "on", "--auto-look", "on")   # as Settings sends it
        self.assertEqual(look(), ["minimal", "rich", True], "a mid edge, all one warm hue")
        self.apply("--wallpaper", black)
        self.assertEqual(look(), ["oled", "accent", True], "a black edge, and no tint for a gray accent")
        self.apply("--radius", "12")
        self.assertEqual(look(), ["oled", "accent", True], "other changes leave the pick alone")

        self.write_state(json.dumps({**self.saved(), "auto_accent": False, "accent": "#e06c75"}))
        res = subprocess.run(["python3", str(REPO / "theme/wallpaper.py"), "--set", red], env=self.env,
                             capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(look(), ["minimal", "rich", True], "a new wallpaper with a chosen accent")
        self.assertEqual(self.saved()["accent"], "#e06c75")

        self.apply("--base", "grayish")
        self.assertEqual(look(), ["grayish", "rich", False], "choosing a look turns it off")
        self.apply("--wallpaper", black)
        self.assertEqual(look(), ["grayish", "rich", False])
        self.apply("--auto-look", "off", "--color", "soft")
        self.assertEqual(self.saved()["auto_look"], False)

    def test_the_support_color_is_kept_and_follows_the_wallpaper_when_asked(self):
        def theme():
            t = json.loads((self.cache / "theme.json").read_text())
            return [t["support"], t["support_color"]]

        self.apply("--accent", "#61c7db")
        self.assertEqual(theme(), ["off", "#61c7db"], "off by default: the accent again")
        self.apply("--support", "neighbor")
        self.assertEqual(theme(), ["neighbor", "#88bdf9"])
        self.apply("--radius", "12")
        self.assertEqual(self.saved()["support"], "neighbor", "kept by later changes")
        self.assertNotEqual(self.apply("--support", "loud", ok=False).returncode, 0)

        red, blue = self.picture("red.png"), self.picture("blue.png")
        self.apply("--wallpaper", red, "--support", "wallpaper")
        mode, color = theme()
        hue = palette.hct(color)[0]
        self.assertTrue(mode == "wallpaper" and (hue < 50 or hue > 340), f"the picture's red, far from the cyan: {color}")
        res = subprocess.run(["python3", str(REPO / "theme/wallpaper.py"), "--set", blue], env=self.env,
                             capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, res.stderr)
        blue_hues = look.measure(bytes([30, 30, 200]) * (look.WIDTH * look.HEIGHT))["hues"]
        self.assertEqual(theme()[1], palette.support("#61c7db", "wallpaper", blue_hues), "the new picture's color")
        self.assertNotEqual(theme()[1], color)

    def test_amounts_in_the_apps_take_the_support_color_and_highlights_the_accent(self):
        def branch():
            text = (self.cache / "starship.toml").read_text()
            block = text[text.index("[git_branch]"):]
            return re.search(r'style = "bold (#[0-9a-f]{6})"', block).group(1)

        self.apply("--base", "minimal", "--accent", "#61c7db")
        catalog = json.loads((REPO / "theme/colors.json").read_text())
        self.assertEqual(branch(), catalog["bases"]["minimal"]["foreground_muted"], "off: gray as it was")
        self.assertEqual(self.btop_colors()["cpu_mid"], "#61c7db", "off: the accent as it was")
        self.apply("--support", "neighbor")
        colors = self.btop_colors()
        self.assertEqual({colors[f"{g}_mid"] for g in ("cpu", "temp", "process")} | {colors["hi_fg"]}, {"#61c7db"},
                         "CPU, temperatures, processes and highlights keep the accent")
        self.assertEqual({colors[f"{g}_mid"] for g in ("free", "cached", "available", "used", "download", "upload")},
                         {"#88bdf9"}, "memory and network take the support color")
        self.assertEqual(branch(), "#88bdf9")

    def test_the_fastfetch_banner_runs_from_the_accent_to_the_support_color(self):
        def banner():
            text = (self.cache / "fastfetch.jsonc").read_text()
            data = json.loads(text[text.index("{"):])
            return next(m for m in data["modules"] if "ff-banner --line 1" in m.get("text", ""))

        self.apply("--base", "minimal", "--accent", "#61c7db", "--support", "off")
        self.assertEqual((banner()["text"], banner()["format"]), ("ff-banner --line 1", "{#keys}{result}"), "off: the accent")
        self.apply("--support", "neighbor")
        module = banner()
        self.assertEqual(module["format"], "{result}")
        # Run as fastfetch does, through sh, with the banner on PATH
        env = {**os.environ, "PATH": f"{REPO / 'fastfetch/.local/bin'}:{os.environ['PATH']}", "PYTHONUTF8": "1"}
        shown = subprocess.run(["/bin/sh", "-c", module["text"]], capture_output=True, text=True, check=True, env=env).stdout
        used = sorted({int(n) for n in re.findall(r"\033\[38;5;(\d+)m", shown)})
        self.assertEqual(used, list(range(88, 96)), "the banner's colors are the terminal's own")

        def indexed():
            return dict(re.findall(r'index = (\d+)\ncolor = "(#[0-9a-f]{6})"', (self.cache / "alacritty.toml").read_text()))

        steps = palette.gradient("#61c7db", "#88bdf9", 8)
        self.assertEqual((steps[0], steps[-1]), ("#61c7db", "#88bdf9"))
        self.assertEqual(indexed(), {str(88 + i): c for i, c in enumerate(steps)}, "the terminal has them from the accent to the support color")
        self.apply("--support", "off")
        self.assertEqual(set(indexed().values()), {"#61c7db"}, "off: a banner already shown turns to the accent")

    def vesktop(self, settings=None):
        data = self.home / ".var/app/dev.vencord.Vesktop/config/vesktop"
        (data / "settings").mkdir(parents=True)
        if settings is not None:
            (data / "settings/settings.json").write_text(json.dumps(settings))
        return data

    def test_discord_has_the_terminals_glass_and_keeps_the_users_settings(self):
        data = self.vesktop({"notifyAboutUpdates": False, "enabledThemes": ["mine.css"]})
        self.apply("--base", "oled", "--accent", "#ff0000", "--window-opacity", "0.7")
        terminal = (self.cache / "alacritty.toml").read_text()
        background = re.search(r'\[colors.primary\]\nbackground = "#(\w{6})"', terminal)[1]
        opacity = float(re.search(r"\[window\]\nopacity = ([\d.]+)", terminal)[1])
        r, g, b = (int(background[i:i + 2], 16) for i in (0, 2, 4))
        css = (data / "themes/iro.css").read_text()
        self.assertIn(f"html {{ background: rgba({r}, {g}, {b}, {opacity}) !important; }}", css, "the terminal's color and opacity")
        self.assertIn("--background-brand: #ff0000 !important;", css)
        settings = json.loads((data / "settings/settings.json").read_text())
        self.assertEqual(settings, {"notifyAboutUpdates": False, "enabledThemes": ["mine.css", "iro.css"], "transparent": True})
        self.apply("--accent", "#00ff00")
        self.assertIn("--background-brand: #00ff00 !important;", (data / "themes/iro.css").read_text(), "it follows the theme")
        self.assertEqual(json.loads((data / "settings/settings.json").read_text())["enabledThemes"], ["mine.css", "iro.css"], "once")

    def zen_profile(self, user_js="", user_chrome=None):
        root = self.home / ".config/zen"
        profile = root / "abc.Default (release)"
        (profile / "chrome").mkdir(parents=True)
        (root / "profiles.ini").write_text("[General]\nVersion=2\n\n[Profile0]\nName=Default\nIsRelative=1\nPath=abc.Default (release)\n")
        (profile / "user.js").write_text(user_js)
        (profile / "chrome/zen-themes.css").write_text("/* Zen Mods */\n")
        if user_chrome is not None:
            (profile / "chrome/userChrome.css").write_text(user_chrome)
        return profile

    def test_zen_has_the_terminals_glass_and_keeps_the_users_own(self):
        profile = self.zen_profile('user_pref("zen.theme.content-element-separation", 20);\n', "#mine { color: red; }\n")
        self.apply("--base", "oled", "--accent", "#ff0000", "--window-opacity", "0.7")
        terminal = (self.cache / "alacritty.toml").read_text()
        background = re.search(r'\[colors.primary\]\nbackground = "#(\w{6})"', terminal)[1]
        opacity = float(re.search(r"\[window\]\nopacity = ([\d.]+)", terminal)[1])
        r, g, b = (int(background[i:i + 2], 16) for i in (0, 2, 4))
        chrome = (profile / "chrome/userChrome.css").read_text()
        self.assertTrue(chrome.startswith("#mine { color: red; }\n"), "the user's own rules stay")
        self.assertIn(f"body {{ background: rgba({r}, {g}, {b}, {opacity}) !important; }}", chrome, "the terminal's color and opacity")
        self.assertIn("--zen-primary-color: #ff0000 !important;", chrome)
        self.assertIn('url-prefix("about:newtab")', (profile / "chrome/userContent.css").read_text(), "Zen's own pages on the glass too")
        prefs = (profile / "user.js").read_text()
        self.assertTrue(prefs.startswith('user_pref("zen.theme.content-element-separation", 20);\n'), "the user's settings stay")
        for pref in ("toolkit.legacyUserProfileCustomizations.stylesheets", "zen.widget.linux.transparency", "browser.tabs.allow_transparent_browser"):
            self.assertIn(f'user_pref("{pref}", true);', prefs)
        self.assertEqual((profile / "chrome/zen-themes.css").read_text(), "/* Zen Mods */\n", "Zen Mods' file is Zen's")
        self.apply("--accent", "#00ff00")
        chrome = (profile / "chrome/userChrome.css").read_text()
        self.assertIn("--zen-primary-color: #00ff00 !important;", chrome, "it follows the theme")
        self.assertEqual(chrome.count("Iro Shell theme: begin"), 1, "once")
        self.assertEqual((profile / "user.js").read_text().count("Iro Shell theme: begin"), 1)

    def test_without_zen_nothing_is_made_for_it(self):
        self.apply()
        self.assertFalse((self.home / ".config/zen").exists())
        self.assertFalse((self.home / ".zen").exists())

    def test_removing_takes_out_only_iros_part_of_zens_files(self):
        profile = self.zen_profile('user_pref("a.b", 1);\n', "#mine { color: red; }\n")
        self.apply()
        env = {**os.environ, "HOME": str(self.home), "IRO_ZEN_LIBS": self.env["IRO_ZEN_LIBS"]}
        subprocess.run([sys.executable, "-B", str(REPO / "theme/zen.py"), "--remove"], env=env, check=True)
        self.assertEqual((profile / "chrome/userChrome.css").read_text(), "#mine { color: red; }\n")
        self.assertEqual((profile / "user.js").read_text(), 'user_pref("a.b", 1);\n')
        self.assertFalse((profile / "chrome/userContent.css").exists() and (profile / "chrome/userContent.css").read_text().strip())

    def test_with_the_live_theme_zen_takes_the_css_from_the_cache_not_the_profile(self):
        profile = self.zen_profile("", "#mine { color: red; }\n")
        self.apply("--accent", "#ff0000")
        self.assertIn("--zen-primary-color: #ff0000", (profile / "chrome/userChrome.css").read_text())
        lib = pathlib.Path(self.env["IRO_ZEN_LIBS"])
        (lib / "defaults/pref").mkdir(parents=True)
        (lib / "iro-zen.cfg").write_text("// cfg\n")
        (lib / "defaults/pref/iro-zen.js").write_text("// pref\n")
        self.apply("--accent", "#00ff00")
        self.assertEqual((profile / "chrome/userChrome.css").read_text(), "#mine { color: red; }\n",
                         "Zen would load the profile's after the live CSS, and it would win")
        self.assertIn("zen.widget.linux.transparency", (profile / "user.js").read_text(), "the settings stay")
        self.assertIn("--zen-primary-color: #00ff00", (self.cache / "zen/userChrome.css").read_text())
        self.assertIn('url-prefix("about:newtab")', (self.cache / "zen/userContent.css").read_text())
        env = {**os.environ, "HOME": str(self.home), "IRO_ZEN_LIBS": self.env["IRO_ZEN_LIBS"]}
        subprocess.run([sys.executable, "-B", str(REPO / "theme/zen.py"), "--remove"], env=env, check=True)
        self.assertFalse((self.cache / "zen/userChrome.css").exists())

    def test_web_apps_have_the_terminals_glass_and_the_themes_colors(self):
        self.apply("--base", "oled", "--accent", "#ff0000", "--window-opacity", "0.7")
        terminal = (self.cache / "alacritty.toml").read_text()
        background = re.search(r'\[colors.primary\]\nbackground = "#(\w{6})"', terminal)[1]
        opacity = float(re.search(r"\[window\]\nopacity = ([\d.]+)", terminal)[1])
        r, g, b = (int(background[i:i + 2], 16) for i in (0, 2, 4))
        window = (self.cache / "webapps/userChrome.css").read_text()
        self.assertIn(f"body {{ background: rgba({r}, {g}, {b}, {opacity}) !important; }}", window, "the terminal's color and opacity")
        self.assertIn("#navigator-toolbox", window, "no toolbars")
        sites = (self.cache / "webapps/userContent.css").read_text()
        self.assertIn('@-moz-document domain("web.whatsapp.com")', sites)
        self.assertIn('domain("notion.com")', sites)
        sent = re.search(r"--WDS-systems-bubble-surface-outgoing: #(\w{6})", sites)[1]
        self.assertGreater(int(sent[:2], 16), max(int(sent[2:4], 16), int(sent[4:], 16)), "sent messages lean to the accent")
        self.apply("--accent", "#00ff00")
        sent = re.search(r"--WDS-systems-bubble-surface-outgoing: #(\w{6})", (self.cache / "webapps/userContent.css").read_text())[1]
        self.assertGreater(int(sent[2:4], 16), int(sent[:2], 16), "it follows the theme")

    def test_whatsapps_greens_take_the_accent_even_when_set_inline(self):
        self.apply("--base", "oled", "--accent", "#ff0000")
        sites = (self.cache / "webapps/userContent.css").read_text()
        block = re.search(r'body\.dark, body\.dark \[style\*="--WDS-"\] \{(.*?)\}', sites, re.S)
        self.assertIsNotNone(block, "WhatsApp sets them inline, on body or deeper")
        tokens = dict(re.findall(r"(--[\w-]+): ([^;]+?) !important;", block[1]))
        self.assertEqual(tokens["--WDS-accent"], "#ff0000", "the new-chat button")
        self.assertEqual(tokens["--WDS-accent-RGB"], "255, 0, 0")
        self.assertEqual(tokens["--WDS-content-action-emphasized"], "#ff0000")
        self.assertEqual(tokens["--WDS-content-external-link"], "#ff0000")
        chip = tokens["--WDS-accent-deemphasized"]   # the picked filter chip: dark, leaning red
        self.assertGreater(int(chip[1:3], 16), int(chip[3:5], 16))
        self.assertLess(int(chip[1:3], 16), 0x80)
        self.assertEqual(tokens["--WDS-accent-deemphasized-RGB"], ", ".join(str(int(chip[i:i + 2], 16)) for i in (1, 3, 5)))
        for name in ("--WDS-accent-emphasized", "--WDS-content-on-accent"):
            self.assertIn(name + "-RGB", tokens)
        self.apply("--accent", "#ffff80")   # a pale accent takes dark text, a deep one light text
        light = re.search(r"--WDS-content-on-accent: (#\w{6})", (self.cache / "webapps/userContent.css").read_text())[1]
        self.apply("--accent", "#202080")
        dark = re.search(r"--WDS-content-on-accent: (#\w{6})", (self.cache / "webapps/userContent.css").read_text())[1]
        self.assertLess(int(light[1:3], 16), int(dark[1:3], 16))

    def test_whatsapps_chat_list_fades_out_under_a_side_panel(self):
        self.apply()
        sites = (self.cache / "webapps/userContent.css").read_text()
        chat_list = ':is(#side, [data-testid="chatlist-header"]):not([data-testid="drawer-left"] *)'
        rule = re.search(r'#app:has\(([^)]*)\)\s*' + re.escape(chat_list) + r' \{\s*([^}]*)\}', sites)
        self.assertIsNotNone(rule, "the chats, title, search and filters; not Calls' own list, also named #side")
        # the panel's slot always holds an empty span (drawer-left > div > span), which fills when one opens
        self.assertEqual(rule[1], '[data-testid="drawer-left"] > div > span > *', "only while a panel is open")
        self.assertIn("opacity: 0", rule[2])
        self.assertIn("pointer-events: none", rule[2], "clicks reach the panel, not the hidden list")
        self.assertRegex(sites, re.escape(chat_list) + r" \{ transition: opacity \d+ms", "a fade, not a cut")

    def test_discords_settings_wait_until_vesktop_is_closed(self):
        data = self.vesktop({"transparent": False})
        os.symlink("host-1", data / "SingletonLock")
        self.apply()
        self.assertTrue((data / "themes/iro.css").exists(), "a running Vesktop takes the colors at once")
        self.assertEqual(json.loads((data / "settings/settings.json").read_text()), {"transparent": False},
                         "Vesktop would write its own copy back over a change")
        os.remove(data / "SingletonLock")
        self.apply()
        self.assertEqual(json.loads((data / "settings/settings.json").read_text()), {"transparent": True, "enabledThemes": ["iro.css"]})

    def test_without_vesktop_nothing_is_made_for_it(self):
        self.apply()
        self.assertFalse((self.home / ".var").exists())
        self.assertFalse((self.home / ".config/vesktop").exists())

    def test_a_vesktop_never_started_has_the_theme_on_its_first_start(self):
        (self.home / "system-flatpak/app/dev.vencord.Vesktop").mkdir(parents=True)
        self.apply()
        data = self.home / ".var/app/dev.vencord.Vesktop/config/vesktop"
        self.assertTrue((data / "themes/iro.css").exists())
        self.assertEqual(json.loads((data / "settings/settings.json").read_text()), {"transparent": True, "enabledThemes": ["iro.css"]})

    def test_dialogs_take_the_colors_too(self):
        data = self.vesktop()
        self.apply("--accent", "#ff0000")
        scope = (data / "themes/iro.css").read_text().split("{", 1)[0]
        self.assertIn(".theme-darker", scope, "Settings and other dialogs carry it, and Discord sets its colors there too")
        self.assertRegex((data / "themes/iro.css").read_text(), r'\[class\*="badge_"\]\[class\*=" primary_"\] \{ background: #ff0000 !important;',
                         "a badge such as NEW takes the accent, not Discord's blurple")
        self.assertIn('[style*="background-color: rgb(88, 101, 242)"] { background-color: #ff0000 !important; }',
                      (data / "themes/iro.css").read_text(), "switches, which paint the blurple inline")

    def test_removing_takes_out_only_iros_theme(self):
        data = self.vesktop({"enabledThemes": ["mine.css"]})
        (data / "themes").mkdir()
        (data / "themes/mine.css").write_text("/* the user's */")
        self.apply()
        subprocess.run(["python3", str(REPO / "theme/vesktop.py"), "--remove"], env=self.env, check=True)
        self.assertEqual(sorted(p.name for p in (data / "themes").iterdir()), ["mine.css"])
        self.assertEqual(json.loads((data / "settings/settings.json").read_text()), {"enabledThemes": ["mine.css"], "transparent": True},
                         "transparency stays: the user may want it for a theme of their own")


class GlassTests(unittest.TestCase):
    """glass.py: how see-through windows are over the wallpaper's glass."""

    def test_a_window_is_as_see_through_as_its_text_allows(self):
        sys.path.insert(0, str(REPO / "lib"))
        import glass
        # the brightest tenth comes through at most 22/255 above the window's color
        self.assertEqual(glass.see_through(0.95, "#000000", 0.5), 0.83, "1 - (22/255) / 0.5")
        self.assertEqual(glass.see_through(0.95, "#000000", 1.0), 0.91, "even white behind it: never the theme's, which shows more")
        self.assertEqual(glass.see_through(0.95, "#000000", 0.1), 0.75, "a dark glass: never more than 0.2 under the theme's")
        self.assertEqual(glass.see_through(0.92, "#000000", 0.5), 0.83, "the theme's opacity only bounds it")
        self.assertEqual(glass.see_through(0.8, "#000000", 1.0), 0.8, "never more solid than the theme's")
        self.assertEqual(glass.see_through(0.95, "#000000", None), 0.95, "not known: the theme's")
        self.assertEqual(glass.see_through(0.95, "#808080", 0.5), 0.75, "it is the glass above the window's color that shows")
        self.assertLess(glass.see_through(0.95, "#000000", 0.3), glass.see_through(0.95, "#000000", 0.6), "brighter, more solid")
        self.assertEqual(glass.brightness(0, 0, 1), 0.5361, "a vivid blue counts as brighter than its luma (0.07)")
        self.assertEqual(glass.brightness(0.5, 0.5, 0.5), 0.5, "a gray is its luma")


if __name__ == "__main__":
    unittest.main()
