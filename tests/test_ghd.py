"""ghd: gh-dash in Iro's colors, with a stand-in for gh."""
import json
import os
import pathlib
import pty
import subprocess
import sys
import tempfile
import unittest

GHD = pathlib.Path(__file__).resolve().parent.parent / "gh-dash/.local/bin/ghd"
THEME = {
    "foreground": "#e0e0e0", "foreground_muted": "#c0c0c0", "background": "#101010", "surface_variant": "#202020",
    "border": "#303030", "accent": "#e0936a", "support_color": "#6a9be0", "warning": "#d0a000", "success": "#40c080",
    "urgent": "#e06070", "info": "#8090f0", "ansi": {"bright": {"black": "#909090"}},
}


class GhdTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = pathlib.Path(folder.name)
        self.config = self.home / ".config/gh-dash"
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.env = {"HOME": str(self.home), "PATH": str(self.bin), "TERM": "xterm-256color"}

    def install(self, script='echo "ran $*"', extension=True):
        gh = self.bin / "gh"
        gh.write_text(f"#!/bin/sh\n{script}\n", encoding="utf-8")
        gh.chmod(0o755)
        if extension:
            (self.home / ".local/share/gh/extensions/gh-dash").mkdir(parents=True)

    def theme(self):
        folder = self.home / ".cache/theme"
        folder.mkdir(parents=True)
        (folder / "theme.json").write_text(json.dumps(THEME), encoding="utf-8")

    def run_ghd(self, *args):
        return subprocess.run([sys.executable, str(GHD), *args], env=self.env, capture_output=True, text=True,
                              stdin=subprocess.DEVNULL, timeout=20)

    def run_in_kitty(self):
        """What reaches the screen, and the exit code."""
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(sys.executable, [sys.executable, str(GHD)], {**self.env, "KITTY_WINDOW_ID": "1"})
        out = b""
        while True:
            try:
                data = os.read(fd, 65536)
            except OSError:
                break
            if not data:
                break
            out += data
        os.close(fd)
        return out, os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])

    def test_says_what_is_missing(self):
        run = self.run_ghd()
        self.assertEqual((run.returncode, run.stdout), (1, ""))
        self.assertIn("dnf install gh", run.stderr)
        self.install(extension=False)
        run = self.run_ghd()
        self.assertEqual((run.returncode, run.stdout), (1, ""))
        self.assertIn("gh extension install dlvhdr/gh-dash", run.stderr)

    def test_first_run_without_a_config_folder(self):
        self.install()
        self.theme()
        run = self.run_ghd("--debug")
        self.assertEqual((run.returncode, run.stdout, run.stderr), (0, "ran dash --debug\n", ""))
        colors = json.loads((self.config / "iro.yml").read_text(encoding="utf-8"))["theme"]["colors"]
        self.assertEqual(colors["border"]["primary"], THEME["accent"])
        self.assertEqual(colors["text"]["faint"], THEME["ansi"]["bright"]["black"])
        self.assertEqual([p.name for p in self.config.iterdir()], ["iro.yml"])   # the user's own config isn't made or touched

    def test_works_without_the_desktops_theme(self):
        self.install()
        self.assertEqual(self.run_ghd().stdout, "ran dash\n")
        self.assertFalse((self.config / "iro.yml").exists())

    def test_in_kitty_colors_become_terminal_slots(self):
        # 126 stands in for the accent, as a number and as the color it is; 200 is nobody's
        self.install(r"""echo "ran $*"; printf '\033[1;38;5;126mA\033[48;2;175;0;135mB\033[38;5;200mC 5;126\033[0m'; exit 3""")
        self.theme()
        out, code = self.run_in_kitty()
        self.assertEqual(code, 3)
        self.assertIn(f"ran dash --config {self.config}/live.yml".encode(), out)
        self.assertIn(b"\x1b[1;38;5;88mA\x1b[48;5;88mB\x1b[38;5;200mC 5;126\x1b[0m", out)
        live = json.loads((self.config / "live.yml").read_text(encoding="utf-8"))
        self.assertEqual(live["include"], ["config.yml"])
        self.assertEqual(live["theme"]["colors"]["border"]["primary"], "126")

    def test_a_color_split_over_two_writes_is_still_swapped(self):
        self.install(r"""printf 'A\033[38;5;1'; /bin/sleep 0.3; printf '26mB'""")
        self.assertIn(b"A\x1b[38;5;88mB", self.run_in_kitty()[0])


if __name__ == "__main__":
    unittest.main()
