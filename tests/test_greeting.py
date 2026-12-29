"""The color's name in a new terminal: a real zsh on a pty, and the theme engine's notice to it."""
import contextlib
import fcntl
import os
import pathlib
import pty
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time
import unittest
from unittest import mock

REPO = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "theme"))
import apply as engine  # noqa: E402
import color_names  # noqa: E402


class ColorNameTests(unittest.TestCase):
    def test_colors_get_the_name_that_looks_like_them(self):
        for value, name in {"#73b8e2": "sora", "#75b9e0": "sora", "#ee7a02": "daidai", "#7d7d7d": "nezumi",
                            "#000000": "sumi", "#ffffff": "gofun", "#b9c3ff": "fuji", "#f2f2f2": "unohana"}.items():
            self.assertEqual(color_names.nearest(value)[0], name, value)


@unittest.skipUnless(shutil.which("zsh") and shutil.which("tic"), "needs zsh and tic")
class GreetingTests(unittest.TestCase):
    def setUp(self):
        self.home = pathlib.Path(tempfile.mkdtemp(prefix="greeting "))
        self.addCleanup(shutil.rmtree, self.home, ignore_errors=True)
        self.runtime = self.home / "run"
        self.pipes = self.runtime / "iro-greeting"
        self.cache = self.home / ".cache/theme"
        self.runtime.mkdir()
        self.cache.mkdir(parents=True)
        shutil.copy(REPO / "zsh/.zshrc", self.home / ".zshrc")
        # kitty's own terminal description may not be installed
        info = subprocess.run(["infocmp", "xterm-256color"], capture_output=True, text=True, check=True).stdout
        (self.home / "kitty.info").write_text(re.sub(r"(?m)^xterm-256color\|", "xterm-kitty|", info))
        subprocess.run(["tic", "-x", "-o", self.home / ".terminfo", self.home / "kitty.info"], check=True, capture_output=True)
        self.name("sora", "the sky")

    def name(self, *lines):
        (self.cache / "color-name").write_text("\n".join(lines) + "\n")

    def tell(self):
        with mock.patch.dict(os.environ, XDG_RUNTIME_DIR=str(self.runtime)):
            engine.tell_greetings()

    def open(self, term="xterm-kitty"):
        env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin", "TERM": term, "LANG": "C.UTF-8",
               "XDG_RUNTIME_DIR": str(self.runtime)}
        pid, fd = pty.fork()
        if not pid:
            fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 100, 0, 0))
            os.chdir(self.home)
            os.execvpe("zsh", ["zsh", "-i"], env)
        self.addCleanup(self.close, pid, fd)
        return pid, fd

    def close(self, pid, fd):
        with contextlib.suppress(OSError):
            os.kill(pid, signal.SIGKILL)
        with contextlib.suppress(OSError):
            os.waitpid(pid, 0)
        os.close(fd)

    def until(self, fd, text, timeout=15):
        seen, end = b"", time.monotonic() + timeout
        while time.monotonic() < end:
            if select.select([fd], [], [], 0.05)[0]:
                seen += os.read(fd, 65536)
                if text in re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", seen.decode(errors="replace")):
                    return seen.decode(errors="replace")
        self.fail(f"{text!r} never came: {seen!r}")

    def gone(self, timeout=10):
        end = time.monotonic() + timeout
        while time.monotonic() < end and list(self.pipes.iterdir()):
            time.sleep(0.02)
        return not list(self.pipes.iterdir())

    def test_it_shows_follows_the_theme_and_goes_on_enter(self):
        _, fd = self.open()
        self.assertIn("\x1b[38;5;88m━━━━━━━━━", self.until(fd, "sora, the color of the sky"))
        self.name("momo", "peach")
        self.tell()
        self.until(fd, "momo, the color of peach")
        os.write(fd, b"print -r -- done-$((40+2))\r")
        # Enter clears the line's end, where the greeting was, before the command's output
        self.assertRegex(self.until(fd, "done-42"), r"\x1b\[K[\r\n]+done-42")
        self.assertTrue(self.gone())
        os.write(fd, b'print -r -- "again-$((40+3)) [$RPROMPT] [$options[transientrprompt]]"\r')
        self.assertNotIn("the color of", self.until(fd, "again-43 [] [off]"))

    def test_a_killed_terminals_pipe_is_removed_and_nothing_waits_for_it(self):
        pid, fd = self.open()
        self.until(fd, "the color of the sky")
        os.kill(pid, signal.SIGKILL)
        os.waitpid(pid, 0)
        self.assertEqual(len(list(self.pipes.iterdir())), 1)
        self.tell()
        self.assertEqual(list(self.pipes.iterdir()), [])

    def test_other_terminals_and_a_missing_name_show_nothing(self):
        for term, missing in (("xterm-256color", False), ("xterm-kitty", True)):
            if missing:
                (self.cache / "color-name").unlink()
            _, fd = self.open(term)
            os.write(fd, b"print -r -- ready-$((40+2))\r")
            self.assertNotIn("the color of", self.until(fd, "ready-42"))
            self.assertFalse(self.pipes.exists())

    def test_telling_without_a_folder_is_quiet(self):
        self.tell()
        with mock.patch.dict(os.environ):
            os.environ.pop("XDG_RUNTIME_DIR", None)
            engine.tell_greetings()


if __name__ == "__main__":
    unittest.main()
