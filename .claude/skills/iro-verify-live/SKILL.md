---
name: iro-verify-live
description: How to confirm that the running Iro Shell really has a change, before telling the user it is live, fixed or working, and what to do when the user says they can't see it.
---

# Verifying the running shell

"The files are in place" isn't "the shell runs them". Once, a "Configuration Loaded" from twenty minutes before the install was taken as proof, and the user was told to look at something that wasn't there.

## 1. Is it loaded?
```bash
tests/live.py            # compares the last reload with the newest file
tests/live.py --reload   # if it is stale
```
- `components/launcher/` isn't watched by QuickShell, so changes there never reload by themselves. `live.py` lists what isn't watched.
- `touch` doesn't reload: the contents have to differ. `--reload` adds an empty line to `shell.qml` and puts the file back.
- A reload closes open dialogs and drops what is only in memory. Don't reload while the user is in the middle of something.
- The lock screen is a new process for every lock, so it always has the files on disk.

## 2. Look at it
Screenshots of the real desktop work, and are the only proof of what the user sees:
```bash
qs ipc show                              # what can be opened
qs ipc call launcher open; sleep 1.5
niri msg action screenshot-screen --path "$HOME/.cache/iro-work/now.png" --show-pointer false; sleep 1.5
qs ipc call launcher close
```
Read the picture, also for what you weren't looking for. Screenshots contain the user's own windows: they stay on this machine. niri also puts them on the clipboard and shows a notification.

## 3. Check processes by their command line
For settings that start a program (`swayidle`, `wlsunset`):
```bash
tr '\0' ' ' <"/proc/$(pgrep -x swayidle)/cmdline"
```
The user's own choices are in `~/.config/dotfiles/settings.json`. Compare before and after, and don't change them.

## 4. Report
- Say what was seen and at what time. Logs, tests and screenshots are three different claims; name the ones you have.
- Smoothness, blur and anything on the real GPU can't be judged from here. Ask the user to look, and say what to look for.
- **When the user doesn't see a change, believe them.** Run step 1 before any theory, and say so plainly if you were wrong.
