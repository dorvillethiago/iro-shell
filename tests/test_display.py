"""Tests for niri/.local/bin/display (generic outputs, persists to local.kdl)."""
import importlib.machinery, importlib.util, os, pathlib, tempfile, unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "niri/.local/bin/display"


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
        with mock.patch.object(self.mod, "run_niri_cmd", return_value=""), \
             mock.patch.object(self.mod, "list_outputs", return_value=[dict(A)]):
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
        calls = []
        with mock.patch.object(self.mod, "run_niri_cmd", side_effect=lambda a: calls.append(a) or ""), \
             mock.patch.object(self.mod, "list_outputs", return_value=[dict(A), dict(B)]):
            self.mod.apply_config(scales=[{"name": "A", "scale": 1.5}])
            self.assertIn(["output", "B", "position", "set", "0", "1440"], calls)
            calls.clear()
            self.mod.apply_config(scales=[{"name": "A", "scale": 1.5}],
                                  positions=[{"name": "B", "x": 10, "y": 20}])
            self.assertNotIn(["output", "B", "position", "set", "0", "1440"], calls)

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
        with mock.patch.object(self.mod, "run_niri_cmd", return_value=""), \
             mock.patch.object(self.mod, "list_outputs", return_value=[dict(A)]):
            res = self.mod.set_position("A", 1, 2)
            self.assertEqual((res["name"], res["x"], res["y"]), ("A", 1, 2))
            self.assertIn("failed to persist", res["warning"])
            self.assertIn("warning", self.mod.set_scale("A", 1.5))


if __name__ == "__main__":
    unittest.main()
