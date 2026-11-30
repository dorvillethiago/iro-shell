---
name: iro-change
description: How to make and test a change to Iro Shell (QML, scripts, settings, tests), whether in place or in a copy, and what to test and when. Use for any code change in this repo, before editing the first file.
---

# Changing Iro Shell

## 1. Start
Run `git status`. Not clean: stop and say so. Read the section of `docs/quickshell.md` on what you change.

## 2. Edit in place, look early
Edit here, reload (`iro-verify-live`), take a screenshot and let the user look **before** long tests: a failed check or a change of taste then costs little. If the desktop breaks, put your own edits back, nothing else.

Build in a copy instead when a mistake can't be undone by undoing the edit:
- lock, idle, sleep, power, PAM (`iro-lock`): a new lock runs what is on disk;
- scripts and settings that change things outside the repo.

A big change across many files can use a copy too, to spare the user half-done reloads. Keep temp files out of `/tmp` either way, which has a small quota:
```bash
W="$HOME/.cache/iro-work"; mkdir -p "$W/tmp" "$W/NAME"; export TMPDIR="$W/tmp" TMPPREFIX="$W/tmp/zsh"
git archive HEAD | tar x -C "$W/NAME" && cd "$W/NAME"    # only for a copy
```
- The agent's shell is zsh and keeps no variables between calls: set these each time, and quote globs.
- For edits made by a script, assert that each old text occurs exactly once.
- A new QML type has to be listed in its folder's `qmldir`. Files with delegates need `pragma ComponentBehavior: Bound`.

## 3. Test, in proportion
Only removing or restyling something needs no new test, unless something can really go wrong; run the affected suite. Don't test what you didn't change.
1. **If a suite is red**, run it on a clean copy: was it red before your change?
2. New behaviour gets a test. Test what is right, not what the code happens to do.
3. **Break it on purpose**, once per new behaviour:
   ```bash
   CONFIG_DIR="$PWD/quickshell/.config/quickshell" tests/break.py case_shell components/X.qml 'OLD' 'NEW'
   ```
   `CAUGHT` is the goal. `MISSED` means the test is too weak. `INVALID` means nothing was proved, usually because the pattern matched nothing.
4. `tests/check.sh` before asking to commit, in the background, while the user looks. For work in a copy: before installing.

What has gone wrong in tests before:
- **Time and place:** CI runs in UTC, and `run.py` drops `TZ`. A test once found the clock by its text and got the same number in the week display. Find items by type or place, not by text that can occur twice.
- **Counts:** suites count process starts, so a new case in the middle shifts later ones. Add cases at the end.
- **Motion:** animations are off or fast in tests; a test about motion sets `Motion.setSpeed(1.4)` and puts it back.
- **Killing:** never by name pattern (`pkill -f`), only PIDs the test started. Inside a container it is fine.
- **The desktop:** use `tests/isolate.sh`, and when a dialog could run commands give it stubs, or `PATH=/nonexistent`.
- A passing rerun doesn't make it a flake. Compare with the last green run, reproduce it, then say what it was.

## 4. Install (from a copy)
Copy new and shared files first, then the ones that use them, so no reload sees half of it. Check with `diff -r`. Then follow `iro-verify-live`.

## 5. Hand over
Report what changed, what was checked, what wasn't, and what to look at. Ask to commit with the exact command. After a push, watch CI to the end and report each job: a red job is the next thing to solve, also when it looks unrelated.

## Traps
- `Process.running` turns true late: keep your own busy flag.
- niri doesn't merge mouse and touchpad sections, and an empty xkb section means the system's layout. `niri validate` accepts layouts that don't exist.
- A running shell doesn't see newly installed fonts until it is restarted.
- A temporary option for trying something out stays in memory, is never saved, and goes before the commit.
