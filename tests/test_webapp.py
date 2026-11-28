"""Tests for webapps/.local/bin/webapp icon handling (no network)."""
import importlib.machinery, importlib.util, os, pathlib, tempfile, unittest
from unittest import mock

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "webapps/.local/bin/webapp"


def load(home):
    env = {"HOME": home, "XDG_CONFIG_HOME": f"{home}/.config", "XDG_DATA_HOME": f"{home}/.local/share"}
    with mock.patch.dict(os.environ, env):
        loader = importlib.machinery.SourceFileLoader("webapp_mod", str(SCRIPT))
        spec = importlib.util.spec_from_loader("webapp_mod", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
    return mod


PNG = b"\x89PNG" + b"0" * 200


class IconTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="user name ")
        self.mod = load(self.home)
        self.src = pathlib.Path(self.home, "i.png")
        self.src.write_bytes(PNG)
        self.old = pathlib.Path(self.mod.install_icon("demo", "https://a.example", str(self.src)))

    def test_failed_fetch_keeps_icon(self):
        with mock.patch.object(self.mod, "_fetch", side_effect=OSError("offline")):
            self.assertIsNone(self.mod.install_icon("demo", "https://a.example"))
        self.assertEqual(self.old.read_bytes(), PNG)

    def test_missing_source_file_keeps_icon(self):
        with self.assertRaises(SystemExit):
            self.mod.install_icon("demo", "https://a.example", f"{self.home}/nope.png")
        self.assertTrue(self.old.is_file())

    def test_new_format_replaces_old_icon(self):
        svg = pathlib.Path(self.home, "i.svg")
        svg.write_text("<svg/>")
        new = self.mod.install_icon("demo", "https://a.example", str(svg))
        self.assertEqual([str(p) for p in self.mod.ICONS_DIR.iterdir()], [new])

    def test_reinstalling_from_the_stored_icon(self):
        self.mod.install_icon("demo", "https://a.example", str(self.old))
        self.assertEqual(self.old.read_bytes(), PNG)


if __name__ == "__main__":
    unittest.main()
