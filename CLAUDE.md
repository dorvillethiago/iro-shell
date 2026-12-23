# Iro Shell

A Niri + QuickShell + Alacritty desktop for Fedora, deployed with GNU Stow. The repo is public.

## Rules
- **This folder is the running desktop.** `~/.config/quickshell` links here, so saving a file can change the desktop at once. Work here and let the owner look early; what can't be undone by undoing the edit is built in a copy (skill `iro-change`).
- There is no `development` branch: work on `main`, with a clean tree. If it isn't clean, stop and say so.
- Never commit, push or open a PR without asking first. Show the exact command, with the files staged by name, and wait for a yes, every time; "looks good" isn't one. No AI attribution anywhere.
- Nothing personal in tracked files, or in requests to outside services: no names, addresses, home paths or screenshots. Facts about one machine don't belong here either.
- End processes only by a PID you started or have read the command line of, never by name (`pkill qs`, `pkill -f`): the lock screen is a `qs` too.

## Product judgment
Before adding or removing a feature, setting, dependency or surface, read `docs/product.md` and judge the idea against it. If it fits, say so in one line with its main cost, and build it. If it doesn't, don't build it yet: say why, with evidence, and offer something better that solves the same problem. The owner decides, once. Bug fixes and changes of taste skip this.

## Skills
- `iro-change`: any change to the shell, its scripts, settings or tests.
- `iro-verify-live`: before saying that something is live, fixed or working.
- `iro-lock`: anything that locks, unlocks, idles, sleeps, logs out or powers off.

## Commands
```bash
tests/check.sh [DIR]        # everything CI checks but the container install; 3-5 minutes
tests/break.py CASE FILE OLD NEW    # proves a QML test notices a bug
tests/live.py [--reload]    # is the running shell running these files, and did it load without errors?
tests/lock_e2e.sh [DIR]     # the lock on a real compositor with a real password
python3 -B tests/qml/run.py quickshell/.config/quickshell case_lock    # one QML suite
```

## Where to read
- `docs/product.md`: what Iro is, how to judge an idea, and what was decided.
- `docs/README.md`: the index, and the rules for the tree (runtime state, stow, no polling).
- `docs/quickshell.md`: the shell. Read the section on what you change (colors, fonts, settings pages, lock, motion, notifications).
- `docs/theme-engine.md`, `docs/niri-compositor.md`, `docs/webapps.md`, `docs/installer.md` (also tests and CI), `docs/fonts-and-glyphs.md`, `docs/zsh.md`.

## How the owner likes to work
- Short turns: report early and cap experiments. After two attempts that teach nothing new, stop and say where you are.
- Once an idea is agreed on, do what was asked. Other findings are offered at the end, not built.
- Say what was checked and what wasn't.
- When something failed or was claimed wrongly, say it first.

## Taste
- Calm and quiet: nothing shown twice, no decoration that says nothing, no heavy weights (Geist; emphasis is `Type.strong`).
- Things animate in and out, through `Motion`, never with hard cuts.
- Use the space there is, and line things up with the desktop island and window gaps.
- For a question of taste, show renders of a few options before building one.
- Interface text says what happens in plain words.
