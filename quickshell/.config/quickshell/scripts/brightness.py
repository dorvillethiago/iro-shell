#!/usr/bin/env python3
"""The brightness of the screens whose hardware lets it be set.

  brightness.py list             those screens, as JSON
  brightness.py set ID PERCENT   ID is one that list printed

Built-in panels go through brightnessctl, monitors through ddcutil (DDC/CI). The others are
left out; the shell dims their picture instead.
"""
import json
import re
import subprocess
import sys

FLOOR = 5   # a panel at 0 can be black


def run(*command):
    """(exit code, stdout, stderr)"""
    try:
        r = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=20)
    except FileNotFoundError:
        return 127, "", f"{command[0]} is missing"
    except subprocess.TimeoutExpired:
        return 1, "", f"{command[0]} took too long"
    return r.returncode, r.stdout, r.stderr


def percent(value, most):
    return round(100 * value / most)


def panels():
    out = []
    for line in run("brightnessctl", "-m", "-l", "-c", "backlight")[1].splitlines():
        part = line.split(",")
        if len(part) == 5 and part[2].isdigit() and part[4].isdigit() and int(part[4]) > 0:
            out.append({"id": f"panel:{part[0]}", "output": "", "value": percent(int(part[2]), int(part[4]))})
    return out[:1]   # two drivers can list one panel


def monitors():
    out = []
    for block in re.split(r"^(?=\S)", run("ddcutil", "detect", "--terse")[1], flags=re.M):
        # There are also blocks for an "Invalid display" and a "Phantom display".
        bus = re.search(r"I2C bus:\s*/dev/i2c-(\d+)", block)
        connector = re.search(r"DRM[ _]connector:\s*card\d+-(\S+)", block)
        if not re.match(r"Display \d", block) or not bus or not connector:
            continue
        answer = re.search(r"^VCP 10 C (\d+) (\d+)", run("ddcutil", "getvcp", "10", "--terse", "--bus", bus[1])[1], re.M)
        if answer and int(answer[2]) > 0:
            out.append({"id": f"ddc:{bus[1]}:{answer[2]}", "output": connector[1],
                        "value": percent(int(answer[1]), int(answer[2]))})
    return out


def set_value(ident, value):
    value = max(FLOOR, min(100, value))
    if m := re.fullmatch(r"panel:([^/]+)", ident):
        return run("brightnessctl", "-q", "-c", "backlight", "-d", m[1], "set", f"{value}%")
    if m := re.fullmatch(r"ddc:(\d+):(\d+)", ident):
        return run("ddcutil", "setvcp", "10", str(round(value * int(m[2]) / 100)), "--noverify", "--bus", m[1])
    return 2, "", f"unknown screen {ident}"


def main(args):
    if args == ["list"]:
        print(json.dumps(panels() + monitors()))
        return 0
    if len(args) == 3 and args[0] == "set" and args[2].isdecimal():
        code, out, err = set_value(args[1], int(args[2]))
        if code:
            print("Error: " + ((err.strip() or out.strip()).split("\n")[-1] or "the screen didn't answer"), file=sys.stderr)
        return 1 if code else 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
