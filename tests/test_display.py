"""Tests for niri/.local/bin/display (generic outputs, persists to local.kdl)."""
import importlib.machinery
import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "niri/.local/bin/display"
# Loading the script must not leave __pycache__ inside a stow package.
sys.dont_write_bytecode = True


def load(home):
    with mock.patch.dict(os.environ, {"HOME": home}):
        loader = importlib.machinery.SourceFileLoader("display_mod", str(SCRIPT))
        spec = importlib.util.spec_from_loader("display_mod", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
    return mod


A = {"name": "A", "x": 0, "y": 0, "width": 3840, "height": 2160,
     "logical_width": 2194, "logical_height": 1234, "scale": 1.75}
B = {"name": "B", "x": 0, "y": 1234, "width": 2560, "height": 1080,
     "logical_width": 2560, "logical_height": 1080, "scale": 1.0}


class DisplayTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)

    def fake_niri(self):
        """Puts a stand-in `niri` first on PATH. It logs its arguments, reports outputs
        named GONE as missing, fails for BROKEN, and rejects configs containing INVALID."""
        bindir = pathlib.Path(self.home, "bin")
        bindir.mkdir(exist_ok=True)
        self.calls = pathlib.Path(self.home, "niri.log")
        self.calls.write_text("")
        fake = bindir / "niri"
        fake.write_text(f"""#!/bin/sh
echo "$*" >>'{self.calls}'
case "$*" in
  "validate -c "*) if grep -q INVALID "$3"; then echo 'bad config' >&2; exit 1; fi ;;
  "msg -j output GONE "*) echo '"OutputWasMissing"' ;;
  "msg -j output BROKEN "*) echo 'error: no such luck' >&2; exit 2 ;;
  "msg -j output "*) echo '"Applied"' ;;
esac
""")
        fake.chmod(0o755)
        return mock.patch.dict(os.environ, {"PATH": f"{bindir}:/usr/bin:/bin"})

    def niri_calls(self):
        return self.calls.read_text().splitlines()

    def local_config(self):
        return pathlib.Path(self.home, ".config/niri/local.kdl")

    def apply(self, **changes):
        with self.fake_niri(), mock.patch.object(self.mod, "list_outputs", return_value=[]):
            return self.mod.apply_config(**changes)

    def test_refused_changes_are_reported_and_not_saved(self):
        for name, why in (("GONE", "not connected"), ("BROKEN", "no such luck")):
            res = self.apply(scales=[{"name": name, "scale": 1.5}],
                             positions=[{"name": name, "x": 1, "y": 2}])
            self.assertFalse(res["success"])
            self.assertEqual((res["scales"], res["positions"]), ([], []))
            self.assertIn(why, res["error"])
            self.assertFalse(self.local_config().exists())
            self.assertNotIn("msg action load-config-file", self.niri_calls())

    def test_only_accepted_changes_are_saved(self):
        res = self.apply(scales=[{"name": "A", "scale": 1.5}, {"name": "GONE", "scale": 2}])
        self.assertFalse(res["success"])
        self.assertEqual(res["scales"], [{"name": "A", "scale": 1.5}])
        saved = self.local_config().read_text()
        self.assertIn('output "A"', saved)
        self.assertNotIn("GONE", saved)

    def test_invalid_input_is_reported(self):
        for changes in ({"scales": [{"name": "A", "scale": 9}]}, {"scales": [{"name": "A", "scale": "x"}]},
                        {"scales": [{"name": "A", "scale": float("nan")}]}, {"scales": [{"scale": 1}]},
                        {"positions": [{"name": "A", "x": float("inf"), "y": 0}]}):
            res = self.apply(**changes)
            self.assertFalse(res["success"], changes)
            self.assertTrue(res["error"], changes)
            self.assertEqual(self.niri_calls(), [], changes)

    def test_negative_position_is_not_read_as_a_flag(self):
        self.assertTrue(self.apply(positions=[{"name": "A", "x": -10, "y": -20}])["success"])
        self.assertIn("msg -j output A position set -- -10 -20", self.niri_calls())

    def test_config_rejected_by_niri_is_not_saved(self):
        self.local_config().parent.mkdir(parents=True)
        self.local_config().write_text("// INVALID\n")
        res = self.apply(scales=[{"name": "A", "scale": 1.5}])
        self.assertIn("left unchanged", res["warning"])
        self.assertEqual(self.local_config().read_text(), "// INVALID\n")
        self.assertEqual(os.listdir(self.local_config().parent), ["local.kdl"])
        self.assertNotIn("msg action load-config-file", self.niri_calls())

    def test_cli_exit_status_follows_success(self):
        for payload, status in (('{"scales":[{"name":"A","scale":1.5}]}', 0),
                                ('{"scales":[{"name":"GONE","scale":1.5}]}', 1),
                                ('[]', 1), ('{"scales":[1]}', 1)):
            with self.fake_niri():
                res = subprocess.run(["python3", "-B", str(SCRIPT), "apply", payload],
                                     env=dict(os.environ, HOME=self.home), capture_output=True, text=True)
            self.assertEqual(res.returncode, status, (payload, res.stderr))
            self.assertEqual(json.loads(res.stdout)["success"], status == 0, payload)

    MODES = [{"mode": "3840x2160@60.000", "width": 3840, "height": 2160, "refresh_rate": 60.0},
             {"mode": "1920x1080@120.000", "width": 1920, "height": 1080, "refresh_rate": 120.0}]

    def try_mode(self, mode="1920x1080@120.000", confirm=None, **changes):
        outputs = [dict(A, mode="3840x2160@60.000", modes=self.MODES), dict(B, mode="", modes=[])]
        with self.fake_niri(), mock.patch.object(self.mod, "list_outputs", return_value=outputs):
            return self.mod.apply_config(modes=[{"name": "A", "mode": mode}], confirm=confirm, **changes)

    def test_kept_mode_is_saved_and_moves_the_output_below(self):
        res = self.try_mode(confirm=lambda: True)
        self.assertTrue(res["success"], res)
        self.assertIn("msg -j output A mode 1920x1080@120.000", self.niri_calls())
        self.assertIn("msg -j output B position set -- 0 617", self.niri_calls())
        self.assertIn('mode "1920x1080@120.000"', self.local_config().read_text())

    def test_mode_not_kept_puts_everything_back(self):
        res = self.try_mode(confirm=lambda: False, scales=[{"name": "A", "scale": 1.0}])
        self.assertTrue(res["reverted"])
        self.assertFalse(self.local_config().exists())
        calls = self.niri_calls()
        self.assertEqual(calls[-4:], ["msg -j output A mode 3840x2160@60.000", "msg -j output A scale 1.75",
                                      "msg -j output A position set -- 0 0", "msg -j output B position set -- 0 1234"])

    def test_mode_the_monitor_lacks_is_refused(self):
        res = self.try_mode("800x600@60.000")
        self.assertFalse(res["success"])
        self.assertEqual(self.niri_calls(), [])

    def test_modes_are_listed_once_largest_and_fastest_first(self):
        raw = [{"width": 800, "height": 600, "refresh_rate": 60000}, {"width": 1920, "height": 1080, "refresh_rate": 59940},
               {"width": 1920, "height": 1080, "refresh_rate": 119879}, {"width": 800, "height": 600, "refresh_rate": 60000}]
        self.assertEqual([m["mode"] for m in self.mod.list_modes(raw)],
                         ["1920x1080@119.879", "1920x1080@59.940", "800x600@60.000"])

    def test_only_keep_in_time_keeps(self):
        code = ("import importlib.machinery, importlib.util, sys; "
                f"loader = importlib.machinery.SourceFileLoader('d', {str(SCRIPT)!r}); "
                "m = importlib.util.module_from_spec(importlib.util.spec_from_loader('d', loader)); loader.exec_module(m); "
                "m.CONFIRM_SECONDS = float(sys.argv[1]); print(m.ask_to_keep()())")

        def run(limit, send):
            p = subprocess.Popen([sys.executable, "-B", "-c", code, limit], stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            self.assertIn("confirm", p.stdout.readline())
            send(p)
            out = p.stdout.read().strip()
            p.wait(10)
            p.stdout.close()
            p.stdin.close()
            return out

        def say(text):
            def send(p):
                p.stdin.write(text)
                p.stdin.close()
            return send
        self.assertEqual(run("10", say("keep\n")), "True")
        self.assertEqual(run("10", say("revert\n")), "False")
        self.assertEqual(run("10", say("")), "False")
        self.assertEqual(run("10", lambda p: p.terminate()), "False")
        self.assertEqual(run("0.3", lambda p: None), "False")

    def test_no_hardcoded_outputs(self):
        src = SCRIPT.read_text()
        for needle in ("DP-2", "HDMI-A-1", "~/dotfiles"):
            self.assertNotIn(needle, src)

    def test_ensure_local_config_creates_file(self):
        path = self.mod.ensure_local_config()
        self.assertEqual(path, os.path.join(self.home, ".config/niri/local.kdl"))
        self.assertTrue(os.path.isfile(path))

    def test_ensure_local_config_keeps_content(self):
        path = self.mod.ensure_local_config()
        pathlib.Path(path).write_text("keep\n")
        self.mod.ensure_local_config()
        self.assertEqual(pathlib.Path(path).read_text(), "keep\n")

    def test_persist_writes_local_only(self):
        cfg = pathlib.Path(self.home, ".config/niri/config.kdl")
        cfg.parent.mkdir(parents=True)
        cfg.write_text("sentinel\n")
        with self.fake_niri(), mock.patch.object(self.mod, "list_outputs", return_value=[dict(A)]):
            self.mod.apply_config(scales=[{"name": "A", "scale": 1.5}])
        self.assertEqual(cfg.read_text(), "sentinel\n")
        local = pathlib.Path(self.home, ".config/niri/local.kdl").read_text()
        self.assertIn('output "A"', local)
        self.assertIn("scale 1.5", local)

    def test_restack_below_moves_flush_output(self):
        self.assertEqual(self.mod.restack_below([dict(A), dict(B)], "A", 1.5), [("B", 0, 1440)])

    def test_restack_below_ignores_non_adjacent(self):
        far = dict(B, y=2000)
        self.assertEqual(self.mod.restack_below([dict(A), far], "A", 1.5), [])

    def test_restack_below_ignores_non_overlapping_x(self):
        side = dict(B, x=5000)
        self.assertEqual(self.mod.restack_below([dict(A), side], "A", 1.5), [])

    def test_apply_restacks_unless_positioned_explicitly(self):
        moved = "msg -j output B position set -- 0 1440"
        with self.fake_niri(), mock.patch.object(self.mod, "list_outputs", return_value=[dict(A), dict(B)]):
            self.mod.apply_config(scales=[{"name": "A", "scale": 1.5}])
            self.assertIn(moved, self.niri_calls())
            self.calls.write_text("")
            self.mod.apply_config(scales=[{"name": "A", "scale": 1.5}],
                                  positions=[{"name": "B", "x": 10, "y": 20}])
            self.assertNotIn(moved, self.niri_calls())

    def test_update_scale_adds_block_when_missing(self):
        out = self.mod.update_kdl_output_scale("", "X", 1.25)
        self.assertIn('output "X" {\n    scale 1.25\n}', out)

    def test_update_scale_replaces_existing(self):
        out = self.mod.update_kdl_output_scale('output "X" {\n    scale 2.0\n}\n', "X", 1.5)
        self.assertIn("scale 1.5", out)
        self.assertNotIn("scale 2.0", out)


    def test_scale_skips_commented_blocks(self):
        for dead in ('// output "X" {\n//     scale 1.0\n// }\n',
                     '/* output "X" {\n    scale 1.0\n} */\n',
                     '/-output "X" {\n    scale 1.0\n}\n'):
            out = self.mod.update_kdl_output_scale(dead, "X", 1.5)
            self.assertEqual(out, dead + '\noutput "X" {\n    scale 1.50\n}\n')

    def test_position_added_to_live_block_only(self):
        dead = '// output "X" {\n//     scale 1.0\n// }\n'
        live = 'output "X" {\n    scale 1.0\n}\n'
        out = self.mod.update_kdl_output_position(dead + live, "X", 10, 20)
        self.assertEqual(out, dead + 'output "X" {\n    position x=10 y=20\n    scale 1.0\n}\n')

    def test_replaces_live_node_and_keeps_comments(self):
        cfg = ('output "X" {\n    // scale 3.0 {\n    /-scale 2.5\n    mode "1x1@1.0" // }\n'
               '    scale 2.0 // mine\n    position y=5 x=1\n}\n')
        out = self.mod.update_kdl_output_scale(cfg, "X", 1.5)
        out = self.mod.update_kdl_output_position(out, "X", 7, 8)
        self.assertEqual(out, cfg.replace("scale 2.0 //", "scale 1.50 //")
                                 .replace("position y=5 x=1", "position x=7 y=8"))

    def test_adds_node_to_one_line_block(self):
        out = self.mod.update_kdl_output_scale('output "X" { mode "1x1@1.0"; }\n', "X", 1.5)
        self.assertEqual(out, 'output "X" {\n    scale 1.50\n    mode "1x1@1.0"; }\n')

    def test_adds_nodes_to_empty_block(self):
        out = self.mod.update_kdl_output_scale('output "X" {}\n', "X", 1.5)
        self.assertEqual(out, 'output "X" {\n    scale 1.50\n}\n')

    def test_list_handles_disabled_output(self):
        raw = ('{"B":{"make":"m","model":"x","modes":[{"width":1,"height":1,"refresh_rate":1}],'
               '"current_mode":null,"logical":null}}')
        with mock.patch.object(self.mod, "run_niri_cmd", side_effect=lambda a: raw if "outputs" in a else ""):
            (out,) = self.mod.list_outputs()
        self.assertEqual((out["name"], out["width"], out["scale"]), ("B", 0, 1.0))

    def test_persist_failure_returns_warning(self):
        os.makedirs(os.path.join(self.home, ".config/niri/local.kdl"))  # unwritable as a file
        with self.fake_niri(), mock.patch.object(self.mod, "list_outputs", return_value=[dict(A)]):
            res = self.mod.set_position("A", 1, 2)
            self.assertEqual((res["name"], res["x"], res["y"]), ("A", 1, 2))
            self.assertIn("failed to persist", res["warning"])
            self.assertIn("warning", self.mod.set_scale("A", 1.5))


if __name__ == "__main__":
    unittest.main()
