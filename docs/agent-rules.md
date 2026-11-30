# Agent Rules & Working Guidelines

This document outlines the strict operational rules and conventions for AI agents (and human contributors) working on this repository. Every agent working in this codebase **must** adhere to these constraints.

---

## 1. The Cardinal Rule: NEVER Auto-Commit

> [!CAUTION]
> **Do NOT run `git commit` automatically at the end of a task.**
> The repository owner explicitly requires reviewing all diffs before any commit is made.

### What to do:
- Make all edits cleanly to the target files in the working tree.
- Run tests, syntax checks, or linters to verify correctness.
- Display or summarize the pending changes with `git status` or `git diff`.
- Remind the user to inspect changes with:
  ```bash
  git -C ~/dotfiles diff
  ```
- **Only** commit if the user explicitly instructs you in the prompt (e.g., *"commit these changes with message '...'"*).

---

## 2. Zero Runtime Git Pollution (Git Working Tree Hygiene)

> [!IMPORTANT]
> The git working tree must remain **100% clean** after normal runtime operations (such as theme switching, terminal launches, or shell startups).

### The Architecture Rule:
- All git-tracked files under `~/dotfiles/` are **templates, base definitions, or source code**.
- **NEVER** write runtime overrides or state directly into tracked files (such as `theme/colors.json` or `fastfetch/.config/fastfetch/config.jsonc`).
- All dynamic, generated, or cache files belong in:
  ```text
  ~/.cache/theme/
  ```
- If an application needs dynamic configuration:
  1. The git-tracked config should `include` or `import` the file from `~/.cache/theme/` (e.g., Alacritty, Niri, Starship).
  2. Or use an IPC/FileView watcher that reloads on cache change (e.g., QuickShell).
  3. Or use a wrapper script that passes the cache file via CLI flags (e.g., `~/.local/bin/fastfetch`).

### What Broke in the Past (The Anti-Patterns):
| Past Bug | Why It Failed | Correct Solution |
| :--- | :--- | :--- |
| `apply.py` writing runtime state back into `colors.json` | Polluted `git diff` with active user overrides | Runtime overrides stored in `~/.cache/theme/state.json`; `colors.json` is read-only template |
| `apply.py` creating a symlink `fastfetch/config.jsonc -> ~/.cache/theme/fastfetch.jsonc` | Turned tracked regular file into a symlink (`typechange` in git status) | Created wrapper `~/.local/bin/fastfetch` that passes `-c ~/.cache/theme/fastfetch.jsonc` directly |

---

## 3. GNU Stow Compatibility

The repository uses **GNU Stow** to manage symlinks into `$HOME`:
```bash
cd ~/dotfiles
stow --target=$HOME <package-name>
```

- Each top-level folder (e.g., `alacritty/`, `niri/`, `quickshell/`, `gtk/`, `fastfetch/`, `zsh/`) mirrors the user's `$HOME` structure (usually starting with `.config/` or dotfiles).
- **Never** add un-namespaced files directly inside package folders if they are not meant to be linked into `$HOME`.
- If a package symlink fails or is missing, check with simulation first:
  ```bash
  stow --dir=$HOME/dotfiles --target=$HOME --simulate <package-name>
  ```

---

## 4. Verification

- `tests/check.sh [DIR]` runs what CI runs, except the container install. `DIR` can be a copy of the repo. Most changes are made here, in the running desktop; what can lock out, sleep or change things outside the repo is built in a copy.
- `tests/break.py` proves that a QML test notices a bug, and `tests/lock_e2e.sh` tries the lock screen on a real compositor.
- `tests/live.py` tells whether the running shell has the files on disk. `niri msg action screenshot-screen --path FILE` shows what it looks like.
- In a sandbox without a Wayland display, the last two don't work. Say so instead of assuming.

The steps are in `CLAUDE.md` and `.claude/skills/`.

---

## 5. Wayland & QuickShell Process Management

- **Do NOT** spawn background polling loops or persistent monitoring daemons that duplicate compositor functionality.
- QuickShell reloads when a file it watches changes its contents. It doesn't watch every file (`components/launcher/` for one); `tests/live.py --reload` reloads in any case.
- **Never** `pkill qs`: the lock screen is a `qs` process too. To restart the shell, end the PID that `qs list` shows.
