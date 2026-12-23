---
name: iro-change
description: How to make and test a change to Iro Shell (QML, scripts, settings, tests), whether in place or in a copy, and what to test and when. Use for any code change in this repo, before editing the first file.
---

# Changing Iro Shell

## 1. Start
`git status` (clean, or stop). If the change adds or removes a feature, setting, dependency or surface, judge it with `docs/product.md` first. Read the section of `docs/quickshell.md` on what you change.

## 2. Edit in place, look early
Edit here, reload (`iro-verify-live`), and let the user look **before** any long test: a change of taste then costs little. If the desktop breaks, put your own edits back, nothing else.

Build in a copy instead when a mistake can't be undone by undoing the edit:
- lock, idle, sleep, power, PAM (`iro-lock`): a new lock runs what is on disk;
- scripts and settings that change things outside the repo;
- optionally a big change across many files, to spare the user half-done reloads.

```bash
W="$HOME/.cache/iro-work/NAME"; mkdir -p "$W"; git archive HEAD | tar x -C "$W" && cd "$W"
```
Temp files go in the session's scratchpad, not `/tmp`. The shell keeps no variables between calls; quote globs.

- For edits made by a script, assert that each old text occurs exactly once.
- A new QML type has to be listed in its folder's `qmldir`. Files with delegates need `pragma ComponentBehavior: Bound`.

## 3. Test at the end, not per tweak
While the user is tweaking with you, each change gets only a reload and `tests/live.py`: it says whether the shell loaded and shows errors since. A preset that fails to load falls back to another layout without a word, so look at it too. Keep a list of what changed.

When the user says the tweaking is done, or before asking to commit:
1. Run the suites for what changed. Only removing or restyling needs no new test, unless something can really go wrong.
2. New behaviour gets a test. Test what is right, not what the code happens to do, and check an effect's real values, not only that it exists.
3. **Break it on purpose**, once per new behaviour:
   ```bash
   CONFIG_DIR="$PWD/quickshell/.config/quickshell" tests/break.py case_shell components/X.qml 'OLD' 'NEW'
   ```
   `CAUGHT` is the goal. `MISSED`: the test is too weak. `INVALID`: nothing was proved, usually the pattern matched nothing.
4. `tests/check.sh`, in the background. For work in a copy: before installing.

**If a suite is red**, run it alone and on a clean copy: was it red before? Full local `check.sh` runs have failed one untouched QML suite now and then (likely timing under load, unproven); one that passes alone and in CI isn't caused by your change, but say it's unproven. A passing rerun alone doesn't make a flake.

What has gone wrong in tests before:
- **CI has less:** no ffmpeg, matugen or swaybg. Stub them or mock the function; run a new Python test with `PATH` holding only `python3` before pushing.
- **Time and place:** CI runs in UTC, and `run.py` drops `TZ`. Find items by type or place, not by text that can occur twice (the clock matched the week display once).
- **Counts:** suites count process starts, so add new cases at the end.
- **Motion:** tests run with `IRO_MOTION_SPEED=0`; a test about motion sets `Motion.setSpeed(1.4)` and puts it back.
- **The desktop:** use `tests/isolate.sh`, and when a dialog could run commands give it stubs, or `PATH=/nonexistent`.
- **Size:** test windows are small. Anything that paints or blurs at screen size gets tried live at its largest setting.

## 4. Install (from a copy)
Copy new and shared files first, then the ones that use them, so no reload sees half of it. Check with `diff -r`. Then follow `iro-verify-live`.

## 5. Hand over
Report what changed, what was checked, what wasn't, and what to look at. If a new user would meet the change, say that it still needs a look on base Iro (`docs/product.md`), unless it had one. If the owner decided something about the product, add it to the table there. To commit: `git status --short` right before, stage your files by name (never `-u` or `-A`; another session may have left changes), and ask with the exact command. After a push, watch CI to the end and report each job: a red job is the next thing to solve, also when it looks unrelated.

## QML traps
- `Process.running` turns true late: keep your own busy flag.
- Never name an id `layer`: children then read their own `layer` property, and nothing draws, with no error.
- `Canvas` with a big `shadowBlur` blurs on the CPU, on the main thread, and froze the shell for minutes. Use `MultiEffect`.
- A blur region that becomes empty while its window stays mapped blurs the whole surface for a frame. Keep a 1×1 fallback in it.
- Never centre content in a container whose size animates: rounding makes it shake. Centre it in something fixed and clip.
- Offscreen `qs` doesn't draw `MultiEffect` layers: renders of effects need the real display.
- A running shell doesn't see newly installed fonts until it is restarted.
- A temporary option for trying something out stays in memory, is never saved, and goes before the commit.

## niri traps
- niri doesn't merge mouse and touchpad sections, and an empty xkb section means the system's layout. `niri validate` accepts layouts that don't exist.
- While the session is locked, `niri msg action spawn` does nothing: the shell can't be restarted then.
