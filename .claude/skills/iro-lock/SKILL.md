---
name: iro-lock
description: Safety rules, tests and recovery for anything in Iro Shell that locks, unlocks, idles, suspends, logs out or powers off (lock.qml, lock.sh, components/lock, SystemServices, PowerDialog, PAM). Use before touching any of them.
---

# Locking, idle and power

A mistake here locks the user out or leaves the desktop open. Read "Lock screen" in `docs/quickshell.md` first; its rules are the contract.

## How it works
- `scripts/lock.sh` returns once the screen is locked. It runs `lock.qml` as its own process, and swaylock takes over after any ending but status 42, which only a correct password may cause.
- Super+Alt+L and idle fade first. Only locking before sleep uses `--now`, because there is no time to fade.
- `LockSteps.qml` decides with timers (1.2 s at most), never by waiting for an animation or a window.
- `SystemServices.qml` runs `swayidle -w` with the times from Settings.

## Never
- Suspend, hibernate, log out, reboot or lock the user's real session to test something. A failed suspend can leave the graphics card slow until a reboot, which is why there is no Sleep button.
- `pkill qs` or anything else that matches `qs` by name: a lock screen is a `qs` too.
- Make unlocking depend on the shell, the network, a theme, a picture or an animation.
- Show what a stranger shouldn't see (notification texts) or let them click what does something (power actions).
- Run a dialog that has power commands with the real `PATH`.

## Before installing
1. Build in a copy (`iro-change`) and run `tests/check.sh` there, with `tests/break.py` on `case_lock`, `case_general` or `case_power`.
2. `tests/lock_e2e.sh "$PWD"` from the copy: a real compositor and password, crashes, wrong passwords, monitors, idle, sleep. All of it has to pass; add a scenario for new behaviour.
3. Tell the user how to get back in **before** asking them to try it.
4. `lock.qml` and `components/lock` are live from the next lock on, without a reload.

## Getting back in
Switch to a text console (Ctrl+Alt+F3) and log in.
- Iro's lock hangs: `pkill -9 -f lock.qml`. swaylock takes over, and the password works there.
- swaylock itself: `pkill -USR1 -x swaylock` unlocks it.
- `loginctl unlock-session` doesn't unlock either of them.

## What has gone wrong before
- It locked again after unlocking: a timer was still running. Every timer stops in `lockNow`.
- The password went nowhere: the cover window held the keyboard. With `--now` it is created only once the screen is locked.
- The fade out was missing on a real GPU, though not headless: it has to start when the cover has drawn a frame, with a limit.
- Idle cut hard while the shortcut faded: they used different flags. Anything that locks should take the same path.
