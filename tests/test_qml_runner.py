"""tests/qml/run.py leaves no shell behind when it is ended in the middle of a test."""

import os
import pathlib
import signal
import subprocess
import sys
import tempfile
import time
import unittest

# Starts a stand-in for the shell, with a child of its own, as a test would
RUNNER = """
import os, sys, time
sys.path.insert(0, sys.argv[1])
import run
proc = run.start(["sh", "-c", "sleep 300 & echo ready; wait"], dict(os.environ), sys.argv[2])
proc.stdout.readline()
print(proc.pid, flush=True)
time.sleep(300)
"""


def alive(group):
    """Whether any of it still runs. In CI's container nothing collects the dead, so those don't count."""
    for stat in pathlib.Path("/proc").glob("[0-9]*/stat"):
        try:
            state, _, its_group = stat.read_text().rpartition(")")[2].split()[:3]
        except OSError:   # it ended meanwhile
            continue
        if int(its_group) == group and state not in "ZX":
            return True
    return False


class EndedEarly(unittest.TestCase):
    def ended_by(self, sig):
        with tempfile.TemporaryDirectory() as tmp:
            folder = pathlib.Path(tmp, "qml")
            (folder / "h").mkdir(parents=True)
            runner = subprocess.Popen([sys.executable, "-B", "-c", RUNNER, pathlib.Path(__file__).parent / "qml", folder],
                                      stdout=subprocess.PIPE, text=True)
            group = None
            try:
                group = int(runner.stdout.readline())
                time.sleep(0.3)
                self.assertTrue(alive(group), "it ended while the runner was there")
                self.assertTrue(folder.exists())
                runner.send_signal(sig)
                runner.wait()
                end = time.monotonic() + 10
                while (alive(group) or folder.exists()) and time.monotonic() < end:
                    time.sleep(0.05)
                self.assertFalse(alive(group), "the shell outlived the runner")
                self.assertFalse(folder.exists(), "its folder was left behind")
            finally:
                runner.kill()
                runner.wait()
                runner.stdout.close()
                if group and alive(group):
                    os.killpg(group, signal.SIGKILL)

    def test_terminated(self):
        self.ended_by(signal.SIGTERM)

    def test_killed(self):
        self.ended_by(signal.SIGKILL)


if __name__ == "__main__":
    unittest.main()
