# Zsh Shell Setup

How the shell is wired on this machine, and the traps that come with it.

---

## 🐚 Two Shells: Bash Login, Zsh Terminal

| Context | Shell | Config read |
| :--- | :--- | :--- |
| Login shell (`/etc/passwd`, `$SHELL`) | **bash** | `~/.bash_profile` → `~/.bashrc` |
| Every kitty window | **zsh** | `~/.zshrc` (stowed from `zsh/.zshrc`) |

kitty starts zsh explicitly via `kitty/.config/kitty/kitty.conf`:

```conf
shell /bin/zsh
```

The login shell was intentionally left as bash. Changing it isn't required for anything here.

> [!WARNING]
> **Installers only patch the login shell's rc file.** Tools such as nvm, pyenv, rustup or sdkman look at `$SHELL` (bash) and append their setup to `~/.bashrc`, not `~/.zshrc`. The tool then works in `bash` but is "command not found" in every kitty window.
>
> **Fix:** copy the installer's lines into `zsh/.zshrc` in this repo. Most snippets work unchanged in zsh. Guard them with an existence check so the config stays portable to machines without the tool.

---

## 📦 Node.js via nvm

nvm lives in `~/.nvm` (not tracked here). `zsh/.zshrc` loads it with the same snippet the installer added to `~/.bashrc`:

```zsh
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
```

The `[ -s … ]` guards make this a no-op if nvm isn't installed.

Projects pin their Node version in `.nvmrc`. nvm does **not** switch automatically on `cd`. Inside a project, run:

```bash
nvm install   # installs the .nvmrc version if missing, then switches to it
nvm use       # switches to the .nvmrc version for this shell
```

The default for new shells is `nvm alias default` (currently `lts/*`).

---

## 🔑 sudo asks in the desktop's prompt

In a Wayland session, `zsh/.zshrc` sets `SUDO_ASKPASS` to QuickShell's `scripts/askpass.py` and wraps `sudo` in a function that adds `-A`, so sudo asks for the password in the island's prompt instead of the terminal. How it works is in `docs/quickshell.md`, "Asking for the password".

- When the shell isn't running, the helper asks in the terminal, as sudo would.
- Calls that already choose (`-S`, `--stdin`, `-A`) run unchanged. Over SSH there's no `WAYLAND_DISPLAY`, so nothing changes there.
- Only `sudo` typed in zsh goes through it. Scripts and other shells that call sudo still ask in the terminal.

---

## 🎨 A new terminal names the color

A new kitty window shows the traditional Japanese name of the theme's accent at the right end of its first prompt. It goes on Enter and leaves nothing in the scrollback.

- `theme/apply.py` picks the nearest name in `theme/color_names.py` and writes it to `~/.cache/theme/color-name`; the terminal only reads that file. Without the file, nothing shows.
- The bar uses terminal color 88 (the accent), so kitty recolors it by itself. For the name, each waiting terminal has a pipe, `$XDG_RUNTIME_DIR/iro-greeting/PID`, and the engine writes a byte to it after a theme change. The pipe is removed with the greeting; the engine removes the pipe of a terminal that was killed.
- Only where `$TERM` is `xterm-kitty`: other terminals don't have the theme's color 88, and tmux would repeat it in every pane.
- `fastfetch` still shows the full card when asked.

---

## 🔗 Stowing `.zshrc`

`zsh` is a regular stow package, like the others, and `~/.zshrc` should be a symlink into this repo:

```bash
ls -l ~/.zshrc   # expect: .zshrc -> dotfiles/zsh/.zshrc
```

**History:** `zsh` was originally missing from the README's stow command, so `~/.zshrc` existed as a plain copy and edits silently drifted from the repo. It was stowed properly on 2026-11-20.

**Resolving a stow conflict** ("cannot stow … over existing target .zshrc"):

```bash
cd ~/dotfiles
diff ~/.zshrc zsh/.zshrc                       # 1. merge any differences into zsh/.zshrc first
mv ~/.zshrc ~/.zshrc.bak                       # 2. move the plain copy aside
stow --target=$HOME --simulate zsh             # 3. dry run, expect no conflicts
stow --target=$HOME zsh                        # 4. create the symlink
```

> [!NOTE]
> Because `~/.zshrc` is a symlink, anything a tool appends to it lands directly in the repo and shows up in `git -C ~/dotfiles diff`. Review those changes before committing, and keep only what belongs in the shared config.
