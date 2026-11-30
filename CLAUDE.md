# Iro Shell

A Niri + QuickShell + Alacritty desktop for Fedora, deployed with GNU Stow. The repo is public.

## Before anything else
- **This folder is the running desktop.** `~/.config/quickshell` links here, so saving a file can change the desktop at once. Work here and let the owner look early; lock, idle, sleep and power, and scripts with effects outside the repo, are built in a copy (skill `iro-change`).
- There is no `development` branch: work on `main`, with a clean tree. If it isn't clean, stop and say so.
- Never commit, push or open a PR without asking first. Show the exact command and wait for a yes, every time; "looks good" isn't one. No AI attribution anywhere.
- Nothing personal in tracked files, or in requests to outside services: no names, addresses, home paths or screenshots. Facts about one machine don't belong here either.

## Skills
- `iro-change`: any change to the shell, its scripts, settings or tests.
- `iro-verify-live`: before saying that something is live, fixed or working.
- `iro-lock`: anything that locks, unlocks, idles, sleeps, logs out or powers off.

## Commands
```bash
tests/check.sh [DIR]        # everything CI checks but the container install; 3-5 minutes
tests/break.py CASE FILE OLD NEW    # proves a QML test notices a bug
tests/live.py [--reload]    # is the running shell running these files?
tests/lock_e2e.sh [DIR]     # the lock on a real compositor with a real password
python3 -B tests/qml/run.py quickshell/.config/quickshell case_lock    # one QML suite
```

## Where to read
- `docs/agent-rules.md`: rules for the tree, stow and processes.
- `docs/quickshell.md`: the shell. Read the section on what you change (colors, fonts, settings pages, lock, motion, notifications).
- `docs/theme-engine.md`, `docs/niri-compositor.md`, `docs/webapps.md`, `docs/installer.md` (also tests and CI), `docs/fonts-and-glyphs.md`, `docs/zsh.md`.

## How the owner likes to work
- Short turns: report early and cap experiments. After two attempts that teach nothing new, stop and say where you are.
- Do what was asked. Other findings are offered at the end, not built.
- Say what was checked and what wasn't. Headless tests show neither smoothness nor blur, so those are for the owner to look at.
- When something failed or was claimed wrongly, say it first.

## Taste
- Calm and quiet: nothing shown twice, no decoration that says nothing, no heavy weights (Geist; emphasis is `Type.strong`).
- Things animate in and out, through `Motion`, never with hard cuts.
- Use the space there is, and line things up with the desktop's own frame and side bar.
- For a question of taste, show renders of a few options before building one.
- Interface text says what happens in plain words.
