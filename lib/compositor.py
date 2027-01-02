"""The compositor Iro runs in, for the scripts: nothing else in theme/ and webapps/ knows which one it is."""

import json
import os
import shutil
import subprocess


class Plain:
    """No compositor, or one Iro has no helper for: nothing is known, and nothing is done."""

    def screens(self) -> list:
        """The (width, height) in pixels of each screen, as it is turned."""
        return []

    def windows(self) -> list:
        """Each window's {"id", "app_id"}."""
        return []

    def focus(self, window) -> None:
        """Brings the window with this id to the front."""

    def spawn(self, command: list) -> bool:
        """Starts a program as the compositor's own, so that it outlives the one that asked. Whether it did."""
        return False

    def reload(self) -> None:
        """Has the compositor read its configuration again."""


class Niri(Plain):
    def _msg(self, *args, timeout=3):
        return subprocess.run(["niri", "msg", *args], capture_output=True, text=True, timeout=timeout)

    def _ask(self, what):
        try:
            res = self._msg("--json", what)
            return json.loads(res.stdout) if res.returncode == 0 else None
        except (OSError, subprocess.SubprocessError, ValueError):
            return None

    def screens(self):
        outputs, found = self._ask("outputs"), []
        for o in outputs.values() if isinstance(outputs, dict) else []:
            try:
                mode = o["modes"][o["current_mode"]]
                size = int(mode["width"]), int(mode["height"])
            except (KeyError, IndexError, TypeError, ValueError):
                continue
            turned = str((o.get("logical") or {}).get("transform", ""))
            found.append(size[::-1] if "90" in turned or "270" in turned else size)
        return found

    def windows(self):
        return self._ask("windows") or []

    def focus(self, window):
        self._msg("action", "focus-window", "--id", str(window))

    def spawn(self, command):
        try:
            return self._msg("action", "spawn", "--", *command, timeout=5).returncode == 0
        except (OSError, subprocess.SubprocessError):
            return False

    def reload(self):
        try:
            self._msg("action", "load-config-file", timeout=2)
        except (OSError, subprocess.SubprocessError):
            pass


def current() -> Plain:
    if os.environ.get("NIRI_SOCKET") and shutil.which("niri"):
        return Niri()
    return Plain()
