"""lib/compositor.py: what the scripts ask of the compositor, and that they do without one."""

import json
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "lib"))
import compositor  # noqa: E402

NIRI = '''#!/bin/sh
echo "$*" >> "$HOME/calls"
[ -e "$HOME/broken" ] && exit 1
case "$*" in
  "msg --json outputs") cat "$HOME/outputs" ;;
  "msg --json windows") echo '[{"id": 4, "app_id": "kitty"}]' ;;
esac
'''


class Case(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp())
        (self.home / "bin").mkdir()
        self.env({})

    def env(self, more):
        patch = mock.patch.dict(os.environ, {"HOME": str(self.home), "PATH": f"{self.home}/bin:/usr/bin:/bin", **more}, clear=True)
        patch.start()
        self.addCleanup(patch.stop)

    def program(self, name, text):
        f = self.home / "bin" / name
        f.write_text(text)
        f.chmod(0o755)

    def calls(self):
        log = self.home / "calls"
        return log.read_text().splitlines() if log.exists() else []


class Without(Case):
    def test_nothing_is_known_and_nothing_fails(self):
        self.program("niri", NIRI)    # installed, but not what is running
        here = compositor.current()
        self.assertEqual((here.screens(), here.windows(), here.spawn(["x"])), ([], [], False))
        here.focus(1)
        here.reload()
        self.assertEqual(self.calls(), [])


class InNiri(Case):
    def setUp(self):
        super().setUp()
        self.program("niri", NIRI)
        self.env({"NIRI_SOCKET": "x"})
        self.here = compositor.current()

    def test_screens_as_they_are_turned(self):
        mode = {"width": 2560, "height": 1440}
        (self.home / "outputs").write_text(json.dumps({
            "A": {"modes": [{"width": 1, "height": 1}, mode], "current_mode": 1, "logical": {"transform": "Normal"}},
            "B": {"modes": [mode], "current_mode": 0, "logical": {"transform": "90"}},
            "off": {"modes": [mode], "current_mode": None, "logical": None}}))
        self.assertEqual(self.here.screens(), [(2560, 1440), (1440, 2560)])

    def test_windows_and_what_it_is_told(self):
        self.assertEqual(self.here.windows(), [{"id": 4, "app_id": "kitty"}])
        self.here.focus(4)
        self.assertTrue(self.here.spawn(["sh", "-c", "x"]))
        self.here.reload()
        self.assertEqual(self.calls()[1:], ["msg action focus-window --id 4", "msg action spawn -- sh -c x", "msg action load-config-file"])

    def test_a_niri_that_fails(self):
        (self.home / "broken").touch()
        self.assertEqual((self.here.screens(), self.here.windows(), self.here.spawn(["x"])), ([], [], False))


if __name__ == "__main__":
    unittest.main()
