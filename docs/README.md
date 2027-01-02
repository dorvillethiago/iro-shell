# Dotfiles Technical Documentation & Architecture Index

Welcome to the internal engineering documentation for **Iro Shell**. This documentation serves as the primary technical reference for both human maintainers and AI agents navigating, modifying, and debugging this repository.

---

## 📑 Documentation Index

| Guide | Description | Key Topics |
| :--- | :--- | :--- |
| **[product.md](product.md)** | **What Iro Is** | Principles, judging a new idea, what was decided and why |
| **[theme-engine.md](theme-engine.md)** | **Central Dynamic Theme System** | Three-tier architecture, curated palettes, Chameleon, OKLab wallpaper grading, light/dark sync |
| **[quickshell.md](quickshell.md)** | **Desktop Island & Wayland Layer-Shell** | Dynamic island, Region masking, Layer-shell spacers, QML gotchas, Settings, lock & Niri state singleton |
| **[niri-compositor.md](niri-compositor.md)** | **Niri Compositor & Multi-Monitor Setup** | Where monitor settings live, scaling stacked monitors, window rules, IPC |
| **[fonts-and-glyphs.md](fonts-and-glyphs.md)** | **Typography, Fonts & Glyphs Guide** | Fedora Nerd Font trap, CJK font installation, variable `.ttc` handling in QML, Japanese kanji rendering |
| **[zsh.md](zsh.md)** | **Zsh Shell Setup** | Bash login shell vs kitty zsh, stowing `.zshrc`, installers that only patch `.bashrc`, nvm/Node loading |
| **[webapps.md](webapps.md)** | **Web App Manager (`webapp`)** | Chromium `--app` windows, two-layer registry, Wayland app-id derivation, icon fetching, QuickShell JSON interface |
| **[decisions-uncouple.md](decisions-uncouple.md)** | **Uncoupling Iro from niri** | What was decided on the way, and why |
| **[installer.md](installer.md)** | **Installer & `iros` command** | bootstrap → install.sh step contract, flags & exit codes, saved answers, backups/MANIFEST, machine-local files, tests & CI |

---

## 📐 Rules for the Tree

### Runtime state stays out of the repo
Tracked files are templates and source. Theme switches, terminal launches and shell starts leave `git status` clean.
- Generated and runtime files go in `~/.cache/theme/` (or the tool's own state folder), never into tracked files.
- A tracked config that needs runtime values `include`s or `import`s them from the cache (kitty, Niri, Starship), watches them (QuickShell `FileView`), or gets them on the command line from a wrapper (`fastfetch()` in `zsh/.zshrc`).
- Don't turn a tracked file into a symlink: git sees a typechange.

| Past bug | Fix |
| :--- | :--- |
| `apply.py` wrote the active theme back into `colors.json` | Runtime choices live in `~/.cache/theme/state.json`; `colors.json` is read-only |
| `apply.py` replaced `fastfetch/config.jsonc` with a symlink into the cache | The `fastfetch()` wrapper passes `-c ~/.cache/theme/fastfetch.jsonc` |

### Stow packages
Each top-level package folder mirrors `$HOME` (usually from `.config/`). Files in it that aren't meant to be linked don't belong there. Check a package with `stow --dir="$HOME/dotfiles" --target="$HOME" --simulate NAME`.

### No polling
Follow events (Niri's event stream, `FileView` watchers) instead of polling loops or extra daemons.

---

## 🖥️ System Architecture Overview

```mermaid
flowchart TD
    subgraph CompositorTier ["Compositor & Display Layer"]
        Niri["Niri (Scrollable Tiling Compositor)\nOutputs from ~/.config/niri/local.kdl"]
        LiveWallpaper["swaybg (WlrLayer.Background)\nOne still picture per screen; the shell fades between them"]
    end

    subgraph ShellTier ["Desktop Shell Layer"]
        Island["QuickShell Island (WlrLayer.Top)\nOne bubble at the top or bottom edge per screen"]
        Spacers["QuickShell Spacers (WlrLayer.Bottom)\nTransparent exclusiveZone panels"]
        Mask["Region Input Mask\nPasses clicks through outside the island"]
    end

    subgraph AppTier ["User Applications"]
        Term["kitty (GPU Terminal)"]
        Launch["QuickShell App Launcher"]
        Prompt["Starship (Prompt)"]
    end

    subgraph ThemeTier ["Central Theme Engine"]
        ColorsJson["theme/colors.json (Git-tracked Catalog)"]
        ApplyPy["theme/apply.py (Compiler)"]
        Cache["~/.cache/theme/ (Runtime Generated Artifacts)"]
    end

    ColorsJson --> ApplyPy
    ApplyPy --> Cache
    Cache --> Niri
    Cache --> Island
    Cache --> Term
    Cache --> Launch
    Cache --> Prompt

    Spacers -->|wlr-layer-shell exclusive zones| Niri
    Island --> Mask
    Mask -.-> Term
    Mask -.-> LiveWallpaper
```

---

## ⚡ Quick Reference Commands

### Theme & Aesthetics:
```bash
# List curated themes and active settings
python3 ~/dotfiles/theme/apply.py --list

# Switch curated theme (default: iro)
python3 ~/dotfiles/theme/apply.py --theme catppuccin
python3 ~/dotfiles/theme/apply.py --theme github-light

# Adjust corner radius
python3 ~/dotfiles/theme/apply.py --radius 16
```

### QuickShell Management:
```bash
# Is the running shell up to date? --reload makes it reload
tests/live.py
tests/live.py --reload

# The running instance and its PID (never `pkill qs`: the lock screen is one too)
qs list
```

### Stow Deployment:
```bash
# Link all modules to home directory
cd ~/dotfiles
stow --target="$HOME" fastfetch gtk niri quickshell zsh iros
stow --no-folding --target="$HOME" kitty       # terminal
stow --no-folding --target="$HOME" yazi        # file manager colors
stow --no-folding --target="$HOME" cursors     # dark & light cursor themes
stow --no-folding --target="$HOME" apps        # default apps
stow --no-folding --target="$HOME" nvim        # Neovim color scheme; pick it with :colorscheme iro
stow --no-folding --target="$HOME" gh-dash     # ghd: gh-dash in Iro's colors
stow --no-folding --target="$HOME" webapps   # see docs/webapps.md
```

### Web Apps:
```bash
webapp add NAME URL     # register a site as an app (shows in app launcher)
webapp open NAME        # focus or launch
webapp list --json      # for QuickShell
```

### Git Inspection:
```bash
# Review pending diffs
git -C ~/dotfiles diff
git -C ~/dotfiles status
```
