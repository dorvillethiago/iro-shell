# Zsh Shell Setup

How the shell is wired on this machine, and the traps that come with it.

---

## 🐚 Two Shells: Bash Login, Zsh Terminal

| Context | Shell | Config read |
| :--- | :--- | :--- |
| Login shell (`/etc/passwd`, `$SHELL`) | **bash** | `~/.bash_profile` → `~/.bashrc` |
| Every Alacritty window | **zsh** | `~/.zshrc` (stowed from `zsh/.zshrc`) |

Alacritty starts zsh explicitly via `alacritty/.config/alacritty/alacritty.toml`:

```toml
[terminal.shell]
program = "/bin/zsh"
```

The login shell was intentionally left as bash. Changing it isn't required for anything here.

> [!WARNING]
> **Installers only patch the login shell's rc file.** Tools such as nvm, pyenv, rustup or sdkman look at `$SHELL` (bash) and append their setup to `~/.bashrc`, not `~/.zshrc`. The tool then works in `bash` but is "command not found" in every Alacritty window.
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

In a Wayland session, `zsh/.zshrc` sets `SUDO_ASKPASS` to QuickShell's `scripts/askpass.py` and wraps `sudo` in a function that adds `-A`, so sudo asks for the password in the shell's own prompt (the island, or the dialog over the desktop) instead of the terminal. How it works is in `docs/quickshell.md`, "Asking for the password".

- When the shell isn't running, the helper asks in the terminal, as sudo would.
- Calls that already choose (`-S`, `--stdin`, `-A`) run unchanged. Over SSH there's no `WAYLAND_DISPLAY`, so nothing changes there.
- Only `sudo` typed in zsh goes through it. Scripts and other shells that call sudo still ask in the terminal.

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
