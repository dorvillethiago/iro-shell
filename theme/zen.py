#!/usr/bin/env python3
"""Zen Browser in the theme's colors and on the same glass as the terminal.

The CSS goes to CACHE, and for each profile in Zen's profiles.ini (~/.config/zen, or the
older ~/.zen) three files get a block between Iro's marks; whatever else is in them stays:

- chrome/userChrome.css: the window clear and painted with the base at the terminal's
  opacity (on <body>, where Firefox paints its backdrop), so niri's blur shows as in
  Files; Zen's colors (bars, tabs, the floating search bar, menus) set to the theme's.
- chrome/userContent.css: Zen's own pages (New Tab, blank tabs) clear too. Websites
  keep their own backgrounds.
- user.js: the settings that let the window be see-through and read userChrome.css.
  Zen copies user.js over its settings at every start, so these stay on; the user's
  other settings, here or in Zen's own settings, aren't touched.

With the live theme in Zen's folder (iro-zen.cfg, theme/firefox/iro.cfg) Zen loads the CSS
from CACHE and swaps it within a second of a change; the profiles' CSS files then lose
Iro's block, as Zen would load it after the live CSS and it would win. Without it, Zen
reads the profiles' files when it starts: an open Zen takes a new theme when it opens again.
Zen Mods' chrome/zen-themes.css is Zen's and is never touched. Zen 1.25 sets some of its
colors on the element that uses them (the search bar, each tab), so those rules name
that element; a later Zen may rename them.

    zen.py --remove     what `iros uninstall` runs: takes the blocks out again
"""
import configparser
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "lib"))
from fileio import atomic_write_text  # noqa: E402

ROOTS = ("~/.config/zen", "~/.zen")
CACHE = os.path.expanduser("~/.cache/theme/zen")
# Zen's folder (the zen-browser package's), where the installer puts the live theme
ZEN_LIBS = tuple(p for p in os.environ.get("IRO_ZEN_LIBS", "/opt/zen").split(":") if p)
BEGIN, END = "Iro Shell theme: begin", "Iro Shell theme: end"
PREFS = {
    "toolkit.legacyUserProfileCustomizations.stylesheets": True,
    "browser.tabs.allow_transparent_browser": True,
    "zen.widget.linux.transparency": True,
    "widget.transparent-windows": True,
    "mozilla.widget.use-argb-visuals": True,
}


def profiles() -> list[str]:
    """The folders of Zen's profiles that exist."""
    found = []
    for root in map(os.path.expanduser, ROOTS):
        ini = configparser.ConfigParser(interpolation=None)
        try:
            ini.read(os.path.join(root, "profiles.ini"), encoding="utf-8")
        except configparser.Error:
            continue
        for section in ini.sections():
            path = ini.get(section, "Path", fallback="")
            if not section.startswith("Profile") or not path:
                continue
            folder = os.path.join(root, path) if ini.get(section, "IsRelative", fallback="1") == "1" else path
            if os.path.isdir(folder) and folder not in found:
                found.append(folder)
    return found


def rgba(hex_code: str, alpha: float) -> str:
    h = hex_code.lstrip("#")
    return f"rgba({int(h[0:2], 16)}, {int(h[2:4], 16)}, {int(h[4:6], 16)}, {round(alpha, 3)})"


def chrome_css(base: dict, accent: str, opacity: float) -> str:
    fg, surface, border = base["foreground"], base["surface"], base["border"]
    tokens = {
        "--zen-primary-color": accent,
        "--zen-main-browser-background": "transparent",
        "--zen-main-browser-background-toolbar": "transparent",
        "--zen-themed-toolbar-bg-transparent": "transparent",
        "--zen-browser-content-background": "transparent",
        "--zen-colors-primary": base["surface_variant"],
        "--zen-colors-secondary": surface,
        "--zen-colors-tertiary": surface,
        "--zen-colors-border": border,
        "--zen-toolbar-element-bg": rgba(fg, 0.05),
        "--zen-toolbar-element-bg-hover": rgba(fg, 0.08),
        "--zen-color-contrast-10": rgba(fg, 0.10),
        "--zen-dialog-background": surface,
        "--zen-dialog-border-color": border,
        "--zen-panel-translucent-background": surface,
        "--toolbar-bgcolor": "transparent",
        "--toolbarbutton-hover-background": rgba(fg, 0.06),
        "--toolbarbutton-active-background": rgba(fg, 0.10),
        "--toolbox-textcolor": fg,
        "--toolbar-field-background-color": rgba(fg, 0.06),
        "--toolbar-field-focus-background-color": surface,
        "--toolbar-field-color": fg,
        "--arrowpanel-background": surface,
        "--arrowpanel-color": fg,
        "--arrowpanel-border-color": border,
        "--focus-outline-color": accent,
    }
    lines = "".join(f"  {k}: {v} !important;\n" for k, v in tokens.items())
    return (
        f":root, #main-window {{\n{lines}  color: {fg} !important;\n}}\n"
        "#main-window, #browser, #navigator-toolbox, #zen-main-app-wrapper, #zen-browser-background, .zen-browser-background,\n"
        "#tabbrowser-tabpanels, .browserContainer, .browserStack, .browserSidebarContainer, browser[type=\"content\"] {\n"
        "  background: transparent !important; }\n"
        "#zen-browser-background::before, #zen-browser-background::after,\n"
        ".zen-browser-background::before, .zen-browser-background::after { display: none !important; }\n"
        f"body {{ background: {rgba(base['background'], opacity)} !important; }}\n"
        f".tabbrowser-tab {{ --tab-background-color-selected: {rgba(fg, 0.08)} !important; }}\n"
        ".tabbrowser-tab:is([selected], [visuallyselected]) .tab-background {\n"
        f"  background: {rgba(fg, 0.08)} !important; box-shadow: none !important; }}\n"
        f".urlbar-background {{ --zen-urlbar-background-base: {surface} !important;\n"
        f"  --zen-urlbar-background-transparent: {surface} !important; --zen-urlbar-floating-outline-color: {border} !important; }}\n"
    )


def content_css(base: dict) -> str:
    return (
        '@-moz-document url-prefix("about:newtab"), url-prefix("about:home"), url-prefix("about:blank"),\n'
        '  url-prefix("about:privatebrowsing"), url-prefix("chrome://browser/content/blanktab") {\n'
        "  :root, body { background: transparent !important; --newtab-background-color: transparent !important;\n"
        f"    --newtab-background-color-secondary: {base['surface']} !important; color: {base['foreground']} !important; }}\n"
        "}\n"
    )


def prefs_js() -> str:
    return "".join(f'user_pref("{k}", {"true" if v else "false"});\n' for k, v in PREFS.items())


def _block(comment: str, body: str) -> str:
    return f"{comment.format(BEGIN)}\n{body}{comment.format(END)}\n"


def _without_block(text: str, comment: str) -> str:
    begin, end = (re.escape(comment.format(m)) for m in (BEGIN, END))
    return re.sub(rf"\n?{begin}\n.*?{end}\n?", "\n", text, flags=re.S).strip("\n")


def _put(path: str, comment: str, body: str | None) -> None:
    """Puts Iro's block at the end of the file (or takes it out, with None); the rest stays."""
    try:
        with open(path, encoding="utf-8") as f:
            old = f.read()
    except FileNotFoundError:
        old = None
    if old is None and body is None:
        return
    rest = _without_block(old or "", comment)
    new = (rest + "\n\n" if rest else "") + _block(comment, body) if body is not None else (rest + "\n" if rest else "")
    if new != old:
        atomic_write_text(path, new)


CSS, JS = "/* {} */", "// {}"


def live() -> bool:
    """Is the live theme in Zen's folder?"""
    return any(os.path.isfile(os.path.join(lib, "iro-zen.cfg")) and os.path.isfile(os.path.join(lib, "defaults/pref/iro-zen.js"))
               for lib in ZEN_LIBS)


def apply(base: dict, accent: str, opacity: float) -> None:
    found = profiles()
    if not found:
        return
    chrome, content = chrome_css(base, accent, opacity), content_css(base)
    os.makedirs(CACHE, exist_ok=True)
    atomic_write_text(os.path.join(CACHE, "userChrome.css"), chrome)
    atomic_write_text(os.path.join(CACHE, "userContent.css"), content)
    in_profiles = not live()
    for profile in found:
        os.makedirs(os.path.join(profile, "chrome"), exist_ok=True)
        _put(os.path.join(profile, "chrome", "userChrome.css"), CSS, chrome if in_profiles else None)
        _put(os.path.join(profile, "chrome", "userContent.css"), CSS, content if in_profiles else None)
        _put(os.path.join(profile, "user.js"), JS, prefs_js())


def remove() -> None:
    """Takes Iro's blocks out. The settings Zen already copied from user.js stay as they are."""
    for profile in profiles():
        for path, comment in ((os.path.join(profile, "chrome", "userChrome.css"), CSS),
                              (os.path.join(profile, "chrome", "userContent.css"), CSS),
                              (os.path.join(profile, "user.js"), JS)):
            _put(path, comment, None)
    for name in ("userChrome.css", "userContent.css"):
        try:
            os.remove(os.path.join(CACHE, name))
        except FileNotFoundError:
            pass


if __name__ == "__main__":
    if sys.argv[1:] == ["--remove"]:
        remove()
    else:
        sys.exit("usage: zen.py --remove   (the theme engine writes the theme)")
