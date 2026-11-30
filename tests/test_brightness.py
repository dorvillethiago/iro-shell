"""brightness.py, with stand-ins for brightnessctl and ddcutil."""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "quickshell/.config/quickshell/scripts/brightness.py"
DETECT = """Nothing to read from /sys/class
Display 1
   I2C bus:          /dev/i2c-4
   DRM connector:    card0-HDMI-A-1
   drm_connector_id: 94
   Monitor:          ABC:Wide One:123

Invalid display
   I2C bus:          /dev/i2c-5
   DRM connector:    card0-DP-2
   Monitor:          XYZ:TV:

Display 2
   I2C bus:          /dev/i2c-6
   DRM connector:    card0-DP-3
   Monitor:          ABC:Silent:
"""


class Brightness(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        (self.dir / "detect").write_text(DETECT)

    def stub(self, name, body):
        f = self.dir / name
        f.write_text(f'#!/bin/sh\necho "{name} $*" >>"{self.dir}/log"\n{body}\n')
        f.chmod(0o755)

    def both(self):
        self.stub("ddcutil", f'case "$*" in detect*) cat "{self.dir}/detect" ;;\n'
                             '*"--bus 5"|*"--bus 4") echo "VCP 10 C 40 80" ;; *) exit 1 ;; esac')
        self.stub("brightnessctl", 'echo "intel_backlight,backlight,300,30%,1000"')

    def call(self, *args, path=None):
        return subprocess.run([sys.executable, "-B", str(SCRIPT), *args], capture_output=True, text=True,
                              env={**os.environ, "PATH": path or f"{self.dir}:/usr/bin:/bin"})

    def log(self):
        return (self.dir / "log").read_text().splitlines()

    def test_lists_only_screens_that_answer(self):
        self.both()
        self.assertEqual(json.loads(self.call("list").stdout), [
            {"id": "panel:intel_backlight", "output": "", "value": 30},
            {"id": "ddc:4:80", "output": "HDMI-A-1", "value": 50}])

    def test_blocks_need_no_blank_lines(self):
        (self.dir / "detect").write_text(DETECT.replace("\n\n", "\n"))
        self.both()
        self.assertEqual([s["id"] for s in json.loads(self.call("list").stdout)], ["panel:intel_backlight", "ddc:4:80"])

    def test_odd_answers_are_left_out(self):
        for answer in ("VCP 10 ERR", "VCP 10 C 0 0", "", "VCP 12 C 40 80", "VCP 10 SNC x01"):
            self.both()
            self.stub("ddcutil", f'case "$*" in detect*) cat "{self.dir}/detect" ;; *) echo "{answer}" ;; esac')
            self.assertEqual([s["id"] for s in json.loads(self.call("list").stdout)], ["panel:intel_backlight"], answer)

    def test_two_drivers_for_one_panel(self):
        self.both()
        self.stub("brightnessctl", 'printf "acpi_video0,backlight,5,50%%,10\\nintel_backlight,backlight,300,30%%,1000\\nbad,line\\n"')
        self.assertEqual([s["id"] for s in json.loads(self.call("list").stdout)], ["panel:acpi_video0", "ddc:4:80"])

    def test_bad_arguments_run_nothing(self):
        self.both()
        for args in (["set"], ["set", "ddc:4:80", "-5"], ["set", "ddc:4:80", "5.5"], ["set", "ddc:4;x:80", "50"], ["set", "panel:../x", "50"], []):
            self.assertNotEqual(self.call(*args).returncode, 0, args)
        self.assertFalse((self.dir / "log").exists())

    def test_nothing_installed(self):
        self.assertEqual(json.loads(self.call("list", path=str(self.dir)).stdout), [])

    def test_set_scales_to_the_monitors_maximum(self):
        self.both()
        self.stub("ddcutil", "")
        self.assertEqual(self.call("set", "ddc:4:80", "50").returncode, 0)
        self.assertEqual(self.log(), ["ddcutil setvcp 10 40 --noverify --bus 4"])

    def test_a_panel_never_goes_black(self):
        self.both()
        self.call("set", "panel:intel_backlight", "0")
        self.assertEqual(self.log(), ["brightnessctl -q -c backlight -d intel_backlight set 5%"])

    def test_failure_is_reported(self):
        self.stub("ddcutil", "echo 'DDC failed' >&2; exit 1")
        r = self.call("set", "ddc:4:80", "50")
        self.assertEqual((r.returncode, r.stderr.strip()), (1, "Error: DDC failed"))
        self.assertEqual(self.call("set", "nope", "50").returncode, 1)


if __name__ == "__main__":
    unittest.main()
