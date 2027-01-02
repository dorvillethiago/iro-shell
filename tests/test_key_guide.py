"""The keyboard guide on the wallpaper names keys that niri really has, doing that."""

import pathlib
import re
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
GUIDE = REPO / "quickshell/.config/quickshell/components/KeyGuide.qml"
# The starter's shortcuts and Iro's own
CONFIGS = (REPO / "niri/.config/niri/config.kdl", REPO / "compositors/.config/iro/niri.kdl")
README = REPO / "README.md"

# What each line promises, as part of the binding of each of its keys
DOES = {
    "Apps": ['"launcher" "toggle"'],
    "Terminal": ["open terminal"],
    "Browser": ["open browser"],
    "Files": ["open files"],
    "Control center": ['"hub" "toggle"'],
    "Settings": ['"settings" "toggle"'],
    "Go to the next one": ["focus-column-left", "focus-column-right"],
    "Move it": ["move-column-left", "move-column-right"],
    "Wide or half": ["column-width.py"],
    "Full width": ["maximize-column"],
    "Let it float": ["toggle-window-floating"],
    "Close": ["close-window"],
    "Go to a workspace": ["focus-window-or-workspace-up", "focus-window-or-workspace-down"],
    "See everything": ["toggle-overview"],
    "Wallpapers": ['"wallpapers" "toggle"'],
    "Screenshot": ["{ screenshot; }"],
    "Lock": ["lock.sh"],
    "Every shortcut": ["show-hotkey-overlay"],
}
NAMES = {"Super": "Mod", "Enter": "Return", "/": "Slash", "←": "Left", "→": "Right", "↑": "Up", "↓": "Down"}


def binds():
    """{"Mod+Shift+S": what it does}; Super is written as Mod."""
    found = {}
    for config in CONFIGS:
        text = config.read_text(encoding="utf-8")
        for keys, rest in re.findall(r"^\s*((?:Mod|Super)\+\S+)\s+(.*)$", text[text.index("\nbinds {"):], re.M):
            keys = keys.replace("Super+", "Mod+")
            assert keys not in found, f"{keys} is bound twice"
            found[keys] = rest
    return found


def combos(keys):
    """"Super Ctrl ← →" is two shortcuts: one for each arrow."""
    parts = [NAMES.get(part, part) for part in keys.split()]
    arrows = [p for p in parts if p in ("Left", "Right", "Up", "Down")]
    rest = [p for p in parts if p not in arrows]
    return ["+".join([*rest, arrow]) for arrow in arrows] or ["+".join(rest)]


class KeyGuide(unittest.TestCase):
    def test_every_line_is_a_real_shortcut(self):
        rows = re.findall(r'\{ keys: "([^"]+)", text: "([^"]+)" \}', GUIDE.read_text(encoding="utf-8"))
        self.assertEqual(sorted(text for _, text in rows), sorted(DOES))
        bound = binds()
        for keys, text in rows:
            got = [bound.get(combo, "nothing") for combo in combos(keys)]
            self.assertEqual(len(got), len(DOES[text]), text)
            for does, wanted in zip(got, DOES[text], strict=True):
                self.assertIn(wanted, does, f"{keys}: {text}")

    def test_the_readme_opens_settings_with_the_same_keys(self):
        self.assertIn("| **`Super + Shift + S`** | Open Settings", README.read_text(encoding="utf-8"))
        self.assertIn('"settings" "toggle"', binds()["Mod+Shift+S"])


if __name__ == "__main__":
    unittest.main()
