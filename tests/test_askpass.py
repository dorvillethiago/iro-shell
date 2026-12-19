"""askpass.py, sudo's askpass, with a stand-in for `qs ipc call` that answers like the shell."""
import importlib.util
import os
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "quickshell/.config/quickshell/scripts/askpass.py"

# Records what it was asked, then answers on the socket the way the shell does, from its own
# process (the shell answers later, not inside the IPC call). FAKE_ANSWER: a line to send,
# "close" to hang up without one; FAKE_QS_FAIL: no shell running.
FAKE_QS = textwrap.dedent("""\
    #!/usr/bin/env python3
    import os, socket, sys
    with open(os.environ["FAKE_LOG"], "a") as f:
        f.write(repr(sys.argv[1:]) + "\\n")
    if os.environ.get("FAKE_QS_FAIL"):
        sys.exit(1)
    if os.fork() == 0:
        s = socket.socket(socket.AF_UNIX)
        s.connect(sys.argv[5])
        answer = os.environ["FAKE_ANSWER"]
        if answer != "close":
            s.sendall(answer.encode() + b"\\n")
        s.close()
        os._exit(0)
""")


def load_module():
    spec = importlib.util.spec_from_file_location("askpass", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Askpass(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.bin = root / "bin"
        self.bin.mkdir()
        qs = self.bin / "qs"
        qs.write_text(FAKE_QS)
        qs.chmod(0o755)
        self.runtime = root / "run"
        self.runtime.mkdir(mode=0o700)
        self.log = root / "log"

    def tearDown(self):
        self.tmp.cleanup()

    def run_askpass(self, answer="ok hunter2", typed="", **extra):
        env = {"PATH": f"{self.bin}:/usr/bin:/bin", "XDG_RUNTIME_DIR": str(self.runtime),
               "WAYLAND_DISPLAY": "wayland-test", "FAKE_LOG": str(self.log), "FAKE_ANSWER": answer, **extra}
        # its own session: no terminal, so a fallback reads what is typed from stdin
        return subprocess.run([sys.executable, str(SCRIPT), "[sudo] password for someone: "], input=typed,
                              capture_output=True, text=True, env=env, timeout=20, start_new_session=True)

    def asked(self):
        return [eval(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def test_the_shells_answer_is_what_sudo_reads(self):
        done = self.run_askpass("ok hunter2")
        self.assertEqual((done.returncode, done.stdout), (0, "hunter2\n"))
        (args,) = self.asked()
        self.assertEqual(args[:3], ["ipc", "call", "passwords"])
        self.assertEqual(args[3], "ask")
        self.assertRegex(args[4], r"/iro-askpass/\d+\.sock$")
        self.assertEqual(args[6], "0", "a first try isn't a retry")
        self.assertFalse(Path(args[4]).exists(), "the socket is gone afterwards")

    def test_the_password_is_never_on_a_command_line(self):
        self.run_askpass("ok hunter2")
        self.assertNotIn("hunter2", self.log.read_text())

    def test_spaces_in_a_password_are_kept(self):
        done = self.run_askpass("ok  two words ")
        self.assertEqual(done.stdout, " two words \n")

    def test_cancel_gives_sudo_nothing(self):
        done = self.run_askpass("cancel", typed="typed\n")
        self.assertEqual((done.returncode, done.stdout), (1, ""), "and doesn't ask in the terminal")

    def test_the_same_sudo_asking_again_is_a_retry(self):
        self.run_askpass("ok wrong")
        self.run_askpass("ok right")
        self.assertEqual([a[6] for a in self.asked()], ["0", "1"])

    def test_no_shell_asks_in_the_terminal(self):
        done = self.run_askpass(typed="typed\n", FAKE_QS_FAIL="1")
        self.assertEqual((done.returncode, done.stdout), (0, "typed\n"))

    def test_a_shell_gone_before_answering_asks_in_the_terminal(self):
        done = self.run_askpass("close", typed="typed\n")
        self.assertEqual((done.returncode, done.stdout), (0, "typed\n"))

    def test_without_a_desktop_it_asks_in_the_terminal(self):
        done = self.run_askpass(typed="typed\n", WAYLAND_DISPLAY="")
        self.assertEqual(done.stdout, "typed\n")
        self.assertEqual(self.asked(), [])

    def test_a_folder_others_can_open_isnt_used(self):
        folder = self.runtime / "iro-askpass"
        folder.mkdir(mode=0o755)
        folder.chmod(0o755)
        done = self.run_askpass(typed="typed\n")
        self.assertEqual(done.stdout, "typed\n")
        self.assertEqual(self.asked(), [])

    def test_its_folder_and_socket_are_private(self):
        self.run_askpass("ok x")
        folder = self.runtime / "iro-askpass"
        self.assertEqual(stat.S_IMODE(folder.stat().st_mode), 0o700)

    def test_the_command_is_what_sudo_runs_without_its_options(self):
        module = load_module()
        with tempfile.TemporaryDirectory() as proc:
            os.mkdir(f"{proc}/7")
            for line, want in [([b"sudo", b"-A", b"dnf", b"install", b"x"], "dnf install x"),
                               ([b"/usr/bin/sudo", b"-A", b"--", b"rm", b"-r", b"/tmp/a b"], "rm -r /tmp/a b"),
                               ([b"sudo", b"-A", b"printf", b"a\nb"], "printf a b"),
                               ([b"bash", b"script"], "")]:
                Path(f"{proc}/7/cmdline").write_bytes(b"\0".join(line) + b"\0")
                self.assertEqual(module.sudo_command(7, proc), want)
            self.assertEqual(module.sudo_command(8, proc), "", "a parent that is gone")


if __name__ == "__main__":
    unittest.main()
