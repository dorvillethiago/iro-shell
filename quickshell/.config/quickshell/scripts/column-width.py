#!/usr/bin/env python3
"""Super+R: a wide column becomes half the screen, and any other becomes wide.

niri has one list of preset widths for every key, and Super+Shift+R goes through all of it.
"""
import json
import subprocess
import sys

HALF, WIDE = "50%", "86.65%"    # both are in config.kdl's preset-column-widths


def ask(what):
    res = subprocess.run(["niri", "msg", "--json", what], capture_output=True, text=True, timeout=2, check=True)
    return json.loads(res.stdout)


def next_width(column, screen):
    """Gaps make a wide column a little less than 86.65% of the screen; two thirds and full are well outside."""
    return HALF if 0.75 < column / screen < 0.92 else WIDE


def main():
    window, output = ask("focused-window"), ask("focused-output")
    if not window or not output:
        return
    width = next_width(window["layout"]["tile_size"][0], output["logical"]["width"])
    subprocess.run(["niri", "msg", "action", "set-column-width", width], timeout=2, check=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError) as e:
        sys.exit(f"Couldn't change the column's width: {e}")
