"""Tests for settings/settings.py: what it saves, and the niri configuration it writes."""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
REAL_NIRI = shutil.which("niri")

RULES = """! model
  pc105           Generic 105-key PC
! layout
  us              English (US)
  br              Portuguese (Brazil)
  custom          A user-defined custom Layout
! variant
  nodeadkeys      br: Portuguese (Brazil, no dead keys)
  dvorak          us: English (Dvorak)
! option
  caps:escape     Make Caps Lock an additional Esc
"""


class SettingsTest(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="user name "))
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        with mock.patch.dict(os.environ, {"HOME": str(self.home)}):
            spec = importlib.util.spec_from_file_location("settings_mod", REPO / "settings/settings.py")
            self.mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(self.mod)
        rules = self.home / "evdev.lst"
        rules.write_text(RULES)
        self.udev = self.home / "udev"
        self.udev.mkdir()
        self.mod.XKB_RULES, self.mod.UDEV_DATA = str(rules), str(self.udev)
        bindir = self.home / "bin"
        bindir.mkdir()
        (bindir / "niri").write_text(
            f"#!/bin/sh\ncp \"$3\" '{self.home}/checked.kdl'\n[ -e '{self.home}/reject' ] && exit 1\nexit 0\n")
        (bindir / "busctl").write_text(f"#!/bin/sh\ncat '{self.home}/localed'\n")
        for f in bindir.iterdir():
            f.chmod(0o755)
        self.system("br", "pc105", "", "")
        patch = mock.patch.dict(os.environ, {"PATH": f"{bindir}:/usr/bin:/bin"})
        patch.start()
        self.addCleanup(patch.stop)

    def system(self, *values):
        (self.home / "localed").write_text("".join(json.dumps({"type": "s", "data": v}) + "\n" for v in values))

    def run_cmd(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = self.mod.main(list(args))
        return code, out.getvalue(), err.getvalue()

    def set(self, *args):
        code, out, err = self.run_cmd("set", *args)
        self.assertEqual(code, 0, err)
        return json.loads(out)["values"]

    @property
    def kdl(self):
        p = pathlib.Path(self.mod.NIRI_KDL)
        return p.read_text() if p.exists() else None

    @property
    def saved(self):
        p = pathlib.Path(self.mod.SETTINGS)
        return json.loads(p.read_text()) if p.exists() else None

    def block(self, name):
        m = re.search(rf"^    {name} \{{\n(.*?)^    \}}", self.kdl, re.M | re.S)
        return [line.strip() for line in m[1].splitlines()] if m else None

    def test_nothing_is_written_until_something_changes(self):
        code, out, _ = self.run_cmd("get")
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(out)["values"], self.mod.DEFAULTS)
        self.assertIsNone(self.kdl)
        self.assertIsNone(self.saved)

    def test_gaps_saved_before_they_were_fixed_are_dropped(self):
        pathlib.Path(self.mod.SETTINGS).parent.mkdir(parents=True, exist_ok=True)
        pathlib.Path(self.mod.SETTINGS).write_text(json.dumps({"gaps": 4, "center": "always"}))
        self.set("mouse_speed=0.4")
        self.assertEqual(self.saved, {"center": "always", "mouse_speed": 0.4})
        self.assertNotIn("gaps", self.kdl)

    def test_a_mouse_change_writes_the_whole_section(self):
        self.set("mouse_speed=-0.5")
        self.assertEqual(self.block("mouse"), ['accel-profile "adaptive"', "accel-speed -0.50"])
        self.set("mouse_accel=off", "mouse_natural=on")
        self.assertEqual(self.block("mouse"), ['accel-profile "flat"', "accel-speed -0.50", "natural-scroll"])
        self.assertIsNone(self.block("keyboard"))
        self.assertIsNone(self.block("touchpad"))

    def test_a_touchpad_change_keeps_the_other_flags(self):
        self.set("touchpad_dwt=on")
        self.assertEqual(self.block("touchpad"), ["tap", "natural-scroll", "dwt", "accel-speed 0.00"])
        self.set("touchpad_dwt=off", "touchpad_speed=0.3")
        self.assertEqual(self.block("touchpad"), ["tap", "natural-scroll", "accel-speed 0.30"])
        self.set("touchpad_tap=off", "touchpad_natural=off", "touchpad_speed=0")
        self.assertEqual(self.block("touchpad"), ["accel-speed 0.00"])

    def test_caps_lock_never_drops_the_system_layout(self):
        self.system("br", "pc105", "nodeadkeys", "compose:ralt")
        self.set("caps=escape")
        self.assertEqual(self.block("keyboard")[:-1], [
            "xkb {", 'layout "br"', 'model "pc105"', 'variant "nodeadkeys"', 'options "compose:ralt,caps:escape"'])

    def test_caps_lock_replaces_the_system_caps_option(self):
        self.system("br", "", "", "caps:none,compose:ralt")
        self.set("caps=ctrl")
        self.assertIn('options "compose:ralt,ctrl:nocaps"', self.kdl)

    def test_caps_lock_is_refused_if_the_layout_is_unknown(self):
        for text in ("", "nonsense", '{"data": 3}\n' * 4, '{"data": ""}\n' * 4, '{"data": "a\\"b"}\n' * 4):
            (self.home / "localed").write_text(text)
            code, _, err = self.run_cmd("set", "caps=escape")
            self.assertEqual(code, 1, text)
            self.assertIn("Choose a layout first", err)
            self.assertIsNone(self.kdl)
        self.set("layout=us", "caps=escape")
        self.assertIn('layout "us"', self.kdl)

    def test_layout_and_variant(self):
        self.system("us", "pc105", "dvorak", "")
        self.set("layout=br")
        self.assertIn('layout "br"', self.kdl)
        self.assertNotIn("variant", self.kdl)   # not the system layout's
        self.set("layout=br:nodeadkeys")
        self.assertIn('variant "nodeadkeys"', self.kdl)
        self.set("layout=")
        self.assertNotIn("xkb", self.kdl)

    def test_only_known_layouts(self):
        # niri accepts any name here, and then types in a different layout.
        for bad in ("zz", "br:dvorak", "br:", "custom", 'br" }', "pc105", "caps:escape"):
            code, _, err = self.run_cmd("set", f"layout={bad}")
            self.assertEqual(code, 1, bad)
            self.assertIn("isn't a valid value", err)
        self.assertIsNone(self.kdl)

    def test_layouts_lists_layouts_and_variants(self):
        code, out, _ = self.run_cmd("layouts")
        self.assertEqual(code, 0)
        self.assertEqual([e["id"] for e in json.loads(out)], ["us", "br", "br:nodeadkeys", "us:dvorak"])

    def test_repeat_and_num_lock(self):
        self.set("repeat_delay=300", "repeat_rate=40", "numlock=off")
        self.assertEqual(self.block("keyboard"), ["repeat-delay 300", "repeat-rate 40", "numlock false"])

    def test_bad_values_change_nothing(self):
        self.set("mouse_speed=0.4")
        before = (self.kdl, self.saved)
        for bad in ("mouse_speed=1.01", "mouse_speed=-2", "mouse_speed=nan", "mouse_speed=inf", "mouse_speed=fast",
                    "mouse_speed=", "mouse_accel=maybe", "caps=shift", "repeat_rate=0", "repeat_delay=1e400",
                    "repeat_delay=inf", "gaps=16", "center=left", "column_width=0.5", "focus_follows=1", "nope=1", "mouse_speed"):
            code, _, err = self.run_cmd("set", "numlock=off", bad)
            self.assertEqual(code, 1, bad)
            self.assertTrue(err.startswith("Error: "), err)
        self.assertEqual((self.kdl, self.saved), before)

    def test_a_config_niri_rejects_is_not_saved(self):
        self.set("mouse_speed=0.4")
        before = (self.kdl, self.saved)
        (self.home / "reject").touch()
        code, _, err = self.run_cmd("set", "mouse_speed=0.6")
        self.assertEqual(code, 1)
        self.assertIn("niri rejects", err)
        self.assertEqual((self.kdl, self.saved), before)
        self.assertEqual([p.name for p in pathlib.Path(self.mod.STATE_DIR).glob(".candidate*")], [])

    def test_niri_checks_exactly_what_is_saved(self):
        self.set("mouse_speed=0.4", "caps=escape")
        self.assertEqual((self.home / "checked.kdl").read_text(), self.kdl)

    def test_without_niri_nothing_is_saved(self):
        with mock.patch.dict(os.environ, {"PATH": str(self.home)}):
            code, _, err = self.run_cmd("set", "mouse_speed=0.6")
        self.assertEqual(code, 1)
        self.assertIn("Couldn't check", err)
        self.assertIsNone(self.kdl)

    def test_if_the_choices_cannot_be_saved_niri_is_put_back(self):
        self.set("mouse_speed=0.4")
        before = self.kdl
        real = self.mod.atomic_write_text

        def fail_on_settings(path, text):
            if path == self.mod.SETTINGS:
                raise OSError("disk full")
            real(path, text)
        with mock.patch.object(self.mod, "atomic_write_text", fail_on_settings):
            code, _, err = self.run_cmd("set", "mouse_speed=0.6")
        self.assertEqual(code, 1)
        self.assertIn("disk full", err)
        self.assertEqual(self.kdl, before)

    def test_only_differences_are_saved(self):
        self.set("mouse_speed=0.4", "numlock=off")
        self.assertEqual(self.saved, {"mouse_speed": 0.4, "numlock": False})
        self.set("mouse_speed=0.2")
        self.assertEqual(self.saved, {"numlock": False})

    def test_damaged_or_old_values_are_ignored(self):
        pathlib.Path(self.mod.STATE_DIR).mkdir(parents=True)
        pathlib.Path(self.mod.SETTINGS).write_text(json.dumps(
            {"mouse_speed": 9, "caps": [], "layout": {}, "screenshot_dir": 3, "lock_minutes": 7, "touchpad_speed": True, "gone": 1, "numlock": False}))
        self.assertEqual(self.mod.read(), {**self.mod.DEFAULTS, "numlock": False})

    def test_reset(self):
        self.set("mouse_speed=0.4", "caps=escape", "touchpad_tap=off")
        code, out, _ = self.run_cmd("reset")
        self.assertEqual((code, json.loads(out)["values"]), (0, self.mod.DEFAULTS))
        self.assertEqual(self.saved, {})
        self.assertNotIn("input", self.kdl.split("\n", 1)[1])

    def test_reset_of_one_group_leaves_the_other(self):
        self.set("mouse_speed=0.4", "column_width=third")
        self.assertEqual(self.run_cmd("reset", "windows")[0], 0)
        self.assertEqual(self.saved, {"mouse_speed": 0.4})
        self.set("column_width=third")
        self.assertEqual(self.run_cmd("reset", "input")[0], 0)
        self.assertEqual(self.saved, {"column_width": "third"})

    def test_every_setting_is_in_one_group(self):
        groups = json.loads(self.run_cmd("get")[1])["groups"]
        self.assertEqual(sorted(k for keys in groups.values() for k in keys), sorted(self.mod.KEYS))

    def with_presets(self, presets):
        """Loads settings.py again with these presets: {name: preset.json text, or a dict}."""
        root = self.home / "presets"
        for name, about in presets.items():
            (root / name).mkdir(parents=True)
            (root / name / "preset.json").write_text(about if isinstance(about, str) else json.dumps(about))
        with mock.patch.dict(os.environ, {"HOME": str(self.home), "IRO_PRESETS_DIR": str(root)}):
            spec = importlib.util.spec_from_file_location("settings_mod", REPO / "settings/settings.py")
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
        mod.XKB_RULES, mod.UDEV_DATA = self.mod.XKB_RULES, self.mod.UDEV_DATA
        self.mod = mod
        return root

    TAB = {"name": "Tab", "about": "A tab on the left", "options": [
        {"key": "shape", "label": "Shape", "choices": [["short", "Short"], ["full", "Full height"]], "default": "short"},
        {"key": "capsules", "label": "Capsules", "switch": True, "default": False}]}

    def test_the_repo_has_the_frame_and_it_is_the_default(self):
        presets = json.loads(self.run_cmd("get")[1])["presets"]
        self.assertEqual(presets[0]["id"], "frame")
        self.assertEqual(self.mod.DEFAULTS["preset"], "frame")
        for p in presets:
            self.assertTrue((REPO / "quickshell/.config/quickshell/presets" / p["id"] / "Preset.qml").is_file(), p["id"])

    def test_only_presets_that_exist_can_be_chosen(self):
        self.with_presets({"frame": {"name": "Frame"}, "tab": self.TAB})
        self.assertEqual(self.set("preset=tab")["preset"], "tab")
        self.assertEqual(self.saved, {"preset": "tab"})
        code, _, err = self.run_cmd("set", "preset=nothere")
        self.assertEqual((code, self.saved), (1, {"preset": "tab"}), err)

    def test_each_option_is_a_checked_setting_of_its_own(self):
        self.with_presets({"frame": {"name": "Frame"}, "tab": self.TAB})
        self.assertEqual((self.mod.DEFAULTS["preset_tab_shape"], self.mod.DEFAULTS["preset_tab_capsules"]), ("short", False))
        values = self.set("preset_tab_shape=full", "preset_tab_capsules=on")
        self.assertEqual((values["preset_tab_shape"], values["preset_tab_capsules"]), ("full", True))
        for bad in ("preset_tab_shape=huge", "preset_tab_capsules=maybe", "preset_frame_shape=full"):
            self.assertEqual(self.run_cmd("set", bad)[0], 1, bad)
        self.assertEqual(self.saved, {"preset_tab_shape": "full", "preset_tab_capsules": True})

    def test_a_reset_of_a_preset_keeps_the_choice_and_the_other_presets(self):
        self.with_presets({"frame": {"name": "Frame"}, "tab": self.TAB,
                           "dock": {"name": "Dock", "options": [{"key": "side", "label": "Side", "choices": [["left", "Left"], ["right", "Right"]], "default": "left"}]}})
        got = json.loads(self.run_cmd("get")[1])
        self.assertEqual([p["id"] for p in got["presets"]], ["frame", "dock", "tab"], "the frame first")
        groups = got["groups"]
        self.assertEqual(groups["preset_tab"], ["preset_tab_shape", "preset_tab_capsules"])
        self.set("preset=tab", "preset_tab_shape=full", "preset_dock_side=right")
        self.assertEqual(self.run_cmd("reset", "preset_tab")[0], 0)
        self.assertEqual(self.saved, {"preset": "tab", "preset_dock_side": "right"})

    def test_presets_that_dont_describe_themselves_properly_are_left_out(self):
        root = self.with_presets({"frame": {"name": "Frame"}, "Bad Name": {"name": "x"}, "damaged": "{not json", "list": "[]",
                                  "odd": {"name": "Odd", "options": [
                                      {"key": "ok", "label": "OK", "switch": True, "default": True},
                                      {"key": "Bad Key", "switch": True, "default": True},
                                      {"key": "nodefault", "choices": [["a", "A"]], "default": "b"},
                                      {"key": "noswitchdefault", "switch": True, "default": "yes"},
                                      {"key": "nothing"}, "text"]}})
        presets = json.loads(self.run_cmd("get")[1])["presets"]
        self.assertEqual([p["id"] for p in presets], ["frame", "odd"])
        self.assertEqual([o["key"] for o in presets[1]["options"]], ["ok"])
        self.assertTrue((root / "damaged/preset.json").exists(), "a preset's own file is never moved aside")

    def test_switches_may_share_a_group_shown_together(self):
        self.with_presets({"frame": {"name": "Frame"}, "isle": {"name": "Isle", "options": [
            {"key": "volume", "label": "Volume", "switch": True, "default": True, "group": " Moments "},
            {"key": "track", "label": "Track", "switch": True, "default": False, "group": "Moments"},
            {"key": "shape", "label": "Shape", "choices": [["a", "A"]], "default": "a", "group": "Moments"},
            {"key": "loose", "label": "Loose", "switch": True, "default": True, "group": ""}]}})
        options = json.loads(self.run_cmd("get")[1])["presets"][1]["options"]
        self.assertEqual([o.get("group") for o in options], ["Moments", "Moments", None, None], "only switches, trimmed, never empty")
        values = self.set("preset_isle_track=on")
        self.assertEqual(values["preset_isle_track"], True, "a grouped switch is a setting of its own")

    def test_a_saved_preset_that_is_gone_counts_as_not_set(self):
        self.with_presets({"frame": {"name": "Frame"}, "tab": self.TAB})
        pathlib.Path(self.mod.STATE_DIR).mkdir(parents=True)
        pathlib.Path(self.mod.SETTINGS).write_text(json.dumps({"preset": "gone", "preset_tab_shape": "huge", "preset_gone_x": 1}))
        values = self.mod.read()
        self.assertEqual((values["preset"], values["preset_tab_shape"]), ("frame", "short"))
        self.assertNotIn("preset_gone_x", values)

    def test_windows(self):
        header = self.mod.niri_config(self.mod.DEFAULTS)
        self.set("center=on-overflow", "column_width=two-thirds")
        self.assertEqual(self.kdl, header + """layout {
    center-focused-column "on-overflow"
    default-column-width { proportion 0.66667; }
}
""")
        self.run_cmd("reset")
        for name, value in (("third", "0.33333"), ("wide", "0.8665"), ("full", "1.0")):
            self.set(f"column_width={name}")
            self.assertEqual(self.kdl, header + f"layout {{\n    default-column-width {{ proportion {value}; }}\n}}\n")
        self.run_cmd("reset")
        self.set("center_single=off")
        self.assertEqual(self.kdl, header + "layout {\n    always-center-single-column false\n}\n")

    def test_focus_and_pointer(self):
        header = self.mod.niri_config(self.mod.DEFAULTS)
        self.set("focus_follows=on")
        self.assertEqual(self.kdl, header + 'input {\n    focus-follows-mouse max-scroll-amount="0%"\n}\n')
        self.set("focus_follows=off", "pointer_follows=on")
        self.assertEqual(self.kdl, header + "input {\n    warp-mouse-to-focus\n}\n")

    def test_general_values_that_niri_does_not_need(self):
        header = self.mod.niri_config(self.mod.DEFAULTS)
        self.set("lock_minutes=10", "screen_off_minutes=15", "night_mode=scheduled", "night_start=1080", "night_end=360",
                 "night_temp=3500", "clock_24h=off", "week_start=sunday", "toast_seconds=8")
        self.assertEqual(self.kdl, header)
        self.assertEqual(self.saved, {"lock_minutes": 10, "screen_off_minutes": 15, "night_mode": "scheduled",
                                      "night_start": 1080, "night_end": 360, "night_temp": 3500, "clock_24h": False,
                                      "week_start": "sunday", "toast_seconds": 8})

    def test_nothing_locks_or_changes_color_by_default(self):
        d = self.mod.DEFAULTS
        self.assertEqual((d["lock_minutes"], d["screen_off_minutes"], d["night_mode"]), (0, 0, "off"))

    def test_bad_general_values(self):
        for bad in ("lock_minutes=1", "lock_minutes=7", "lock_minutes=-5", "lock_minutes=60", "screen_off_minutes=3",
                    "night_mode=on", "night_start=0", "night_start=1411", "night_end=239", "night_end=601",
                    "night_temp=2499", "night_temp=6500", "week_start=friday", "toast_seconds=0", "toast_seconds=21"):
            self.assertEqual(self.run_cmd("set", bad)[0], 1, bad)
        self.assertIsNone(self.saved)

    def test_screenshot_folder(self):
        # ~ is this process's home while the script runs, so use this test's.
        with mock.patch.dict(os.environ, {"HOME": str(self.home)}):
            header = self.mod.niri_config(self.mod.DEFAULTS)
            for typed, kept in (("~/Shots", "~/Shots"), (f"{self.home}/My Shots/a", "~/My Shots/a"),
                                ("  ~/Shots/ ", "~/Shots"), ("~/a/../b", "~/b"), ("~", "~")):
                self.set(f"screenshot_dir={typed}")
                self.assertEqual(self.saved, {"screenshot_dir": kept}, typed)
                self.assertEqual(self.kdl, header + f'screenshot-path "{kept}/Screenshot from %Y-%m-%d %H-%M-%S.png"\n')
            for default in ("", "  ", "~/Pictures/Screenshots", f"{self.home}/Pictures/Screenshots/"):
                self.set(f"screenshot_dir={default}")
                self.assertEqual(self.saved, {}, default)
                self.assertEqual(self.kdl, header)

    def test_folders_that_cannot_be_used(self):
        (self.home / "file").write_text("x")
        (self.home / "file").chmod(0o755)
        closed = self.home / "closed"
        closed.mkdir(mode=0o500)
        bad = ["Shots", "./Shots", "~nobody-here/Shots", '~/a"b', "~/a\\b", "~/100%", "~/a\nb", "~/a\x7fb",
               f"{self.home}/file", f"{self.home}/file/x"]
        if os.getuid() != 0:    # root can write anywhere
            bad += [str(closed), f"{closed}/x"]
        with mock.patch.dict(os.environ, {"HOME": str(self.home)}):
            for typed in bad:
                code, _, err = self.run_cmd("set", f"screenshot_dir={typed}")
                self.assertEqual((code, err), (1, "Error: That folder can't be used\n"), typed)
        self.assertIsNone(self.kdl)

    def test_default_screenshot_folder_matches_config_kdl(self):
        config = (REPO / "niri/.config/niri/config.kdl").read_text()
        self.assertIn(f'\nscreenshot-path "{self.mod.SCREENSHOT_DIR}/Screenshot from %Y-%m-%d %H-%M-%S.png"\n', config)

    def test_input_and_windows_together(self):
        self.set("mouse_speed=0.4", "pointer_follows=on", "center=always")
        self.assertEqual(self.block("mouse"), ['accel-profile "adaptive"', "accel-speed 0.40"])
        self.assertEqual([line for line in self.kdl.splitlines() if line and line[0] not in " /}"], ["input {", "layout {"])
        for line in ("    warp-mouse-to-focus", '    center-focused-column "always"'):
            self.assertIn(f"\n{line}\n", self.kdl)

    def test_touchpad_detection(self):
        self.assertFalse(self.mod.has_touchpad())
        (self.udev / "c13:64").write_text("E:ID_INPUT_MOUSE=1\n")
        self.assertFalse(self.mod.has_touchpad())
        (self.udev / "c13:65").write_text("E:ID_INPUT_TOUCHPAD=1\n")
        self.assertTrue(self.mod.has_touchpad())

    def test_unknown_commands(self):
        for args in ((), ("set",), ("what",), ("get", "x"), ("reset", "nope"), ("reset", "input", "x")):
            self.assertEqual(self.run_cmd(*args)[0], 2, args)

    def test_defaults_match_config_kdl(self):
        config = (REPO / "niri/.config/niri/config.kdl").read_text()
        live = "\n".join(line for line in config.splitlines() if not line.strip().startswith("//"))

        def section(name):
            return re.search(rf"^    {name} \{{\n(.*?)^    \}}", live, re.M | re.S)[1].split("\n")
        mouse = [line.strip() for line in section("mouse") if line.strip()]
        touchpad = [line.strip() for line in section("touchpad") if line.strip()]
        d = self.mod.DEFAULTS
        self.assertEqual(mouse, ['accel-profile "adaptive"', f"accel-speed {d['mouse_speed']}"])
        self.assertEqual(touchpad, ["tap", "natural-scroll"])
        self.assertEqual((d["touchpad_tap"], d["touchpad_natural"], d["touchpad_dwt"], d["mouse_natural"]),
                         (True, True, False, False))
        self.assertIn("numlock", [line.strip() for line in section("keyboard")])
        lines = [line.strip() for line in live.splitlines()]
        self.assertIn(f'center-focused-column "{d["center"]}"', lines)
        self.assertEqual("always-center-single-column" in lines, d["center_single"])
        self.assertIn(f"default-column-width {{ proportion {self.mod.COLUMN_WIDTHS[d['column_width']]}; }}", lines)
        for flag, key in (("focus-follows-mouse", "focus_follows"), ("warp-mouse-to-focus", "pointer_follows")):
            self.assertEqual(any(line.startswith(flag) for line in lines), d[key])

    def test_config_includes_it_before_local_kdl(self):
        config = (REPO / "niri/.config/niri/config.kdl").read_text()
        ours = config.index('\ninclude optional=true "~/.config/dotfiles/niri.kdl"\n')
        self.assertLess(config.rindex("\ninput {"), ours)
        self.assertLess(ours, config.index('\ninclude "local.kdl"'))

    @unittest.skipUnless(REAL_NIRI, "niri not installed")
    def test_real_niri_accepts_every_choice(self):
        for args in (["mouse_speed=-1", "mouse_accel=off", "mouse_natural=on"], ["touchpad_speed=1", "touchpad_dwt=on"],
                     ["touchpad_tap=off", "touchpad_natural=off"], ["layout=br:nodeadkeys", "caps=ctrl"],
                     ["repeat_delay=150", "repeat_rate=80", "numlock=off"],
                     ["center=always", "column_width=third"], ["center=on-overflow", "column_width=full", "center_single=off"],
                     ["focus_follows=on", "pointer_follows=on", "mouse_speed=1"],
                     ["screenshot_dir=/tmp/My Shots é"]):
            self.run_cmd("reset")
            self.set(*args)
            res = subprocess.run([REAL_NIRI, "validate", "-c", self.mod.NIRI_KDL], capture_output=True, text=True)
            self.assertEqual(res.returncode, 0, f"{args}\n{self.kdl}\n{res.stderr}")


if __name__ == "__main__":
    unittest.main()
