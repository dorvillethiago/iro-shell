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
  1. The git-tracked config should `include` or `import` the file from `~/.cache/theme/` (e.g., Alacritty, Fuzzel, Niri, Starship).
  2. Or use an IPC/FileView watcher that reloads on cache change (e.g., QuickShell).
  3. Or use a wrapper script that passes the cache file via CLI flags (e.g., `~/.local/bin/fastfetch`).

> [!NOTE]
> **Accepted exception:** `claude/.claude/settings.json` is stowed as a symlink into `~/.claude/`, and Claude Code may write to it (e.g. `/model`). Diffs there are expected; the user reviews and commits or discards them. Don't "fix" this with a merge script or generated file. See [claude.md](file:///home/dorville/dotfiles/docs/claude.md).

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

- Each top-level folder (e.g., `alacritty/`, `niri/`, `quickshell/`, `fuzzel/`, `gtk/`, `fastfetch/`, `zsh/`) mirrors the user's `$HOME` structure (usually starting with `.config/` or dotfiles).
- **Never** add un-namespaced files directly inside package folders if they are not meant to be linked into `$HOME`.
- If a package symlink fails or is missing, check with simulation first:
  ```bash
  stow --dir=$HOME/dotfiles --target=$HOME --simulate <package-name>
  ```

---

## 4. Verification Without a Visual Display

AI agents operating in sandbox environments lack a Wayland display server (`$WAYLAND_DISPLAY` or access to `/run/user/1000/wayland-0`). Commands that render windows or query live Wayland protocols will fail.

### How to Verify Safely:
1. **QML Syntax & Brace Balance:**
   ```bash
   python3 -c "
   s = open('/home/dorville/dotfiles/quickshell/.config/quickshell/shell.qml').read()
   o, c = s.count('{'), s.count('}')
   print(f'Open: {o}, Close: {c}, Balanced: {o == c}')
   assert o == c
   "
   ```
2. **KDL Syntax Check:**
   Ensure braces and node properties in `config.kdl` match KDL v1/v2 schema conventions.
3. **Python Theme Engine Check:**
   ```bash
   python3 ~/dotfiles/theme/apply.py --list
   ```
4. **Git Cleanliness Check:**
   ```bash
   git -C ~/dotfiles status
   ```

---

## 5. Wayland & QuickShell Process Management

- **Do NOT** spawn background polling loops or persistent monitoring daemons that duplicate compositor functionality.
- QuickShell reloads automatically when `Quickshell.watchFiles = true` is set and `~/.cache/theme/theme.json` changes.
- If manual reload is required in user shell:
  ```bash
  qs msg reload
  ```
  or:
  ```bash
  pkill qs && qs &
  ```
- Do not attempt `qs msg reload` inside a sandbox without access to `/run/user/1000/quickshell`. Prompt the user to run it if necessary.
