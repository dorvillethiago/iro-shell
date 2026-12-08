# Dotfiles Technical Documentation & Architecture Index

Welcome to the internal engineering documentation for **Iro Shell**. This documentation serves as the primary technical reference for both human maintainers and AI agents navigating, modifying, and debugging this repository.

---

## 📑 Documentation Index

| Guide | Description | Key Topics |
| :--- | :--- | :--- |
| **[agent-rules.md](agent-rules.md)** | **Strict Operational Rules for AI Agents** | Never auto-commit rule, zero runtime git pollution, GNU Stow conventions, headless verification |
| **[theme-engine.md](theme-engine.md)** | **Central Dynamic Theme System** | Three-tier architecture, catalog vs runtime cache, contrast luminance, radius modes (shared vs concentric) |
| **[quickshell.md](quickshell.md)** | **Desktop Chassis & Wayland Layer-Shell** | Optical cutout illusion, Region masking, Layer-shell spacers vs struts, QML gotchas, dynamic workspace stream, focused-app widget & Niri state singleton |
| **[niri-compositor.md](niri-compositor.md)** | **Niri Compositor & Multi-Monitor Setup** | Where monitor settings live, scaling stacked monitors, window rules, IPC |
| **[fonts-and-glyphs.md](fonts-and-glyphs.md)** | **Typography, Fonts & Glyphs Guide** | Fedora Nerd Font trap, CJK font installation, variable `.ttc` handling in QML, Japanese kanji rendering |
| **[zsh.md](zsh.md)** | **Zsh Shell Setup** | Bash login shell vs Alacritty zsh, stowing `.zshrc`, installers that only patch `.bashrc`, nvm/Node loading |
| **[webapps.md](webapps.md)** | **Web App Manager (`webapp`)** | Chromium `--app` windows, two-layer registry, Wayland app-id derivation, icon fetching, QuickShell JSON interface |
| **[installer.md](installer.md)** | **Installer & `iros` command** | bootstrap → install.sh step contract, flags & exit codes, saved answers, backups/MANIFEST, machine-local files, tests & CI |

---

## 🖥️ System Architecture Overview

```mermaid
flowchart TD
    subgraph CompositorTier ["Compositor & Display Layer"]
        Niri["Niri (Scrollable Tiling Compositor)\nOutputs from ~/.config/niri/local.kdl"]
        LiveWallpaper["swaybg (WlrLayer.Background)\nOne still picture per screen; the shell fades between them"]
    end

    subgraph ShellTier ["Desktop Shell & Framing Layer"]
        Chassis["QuickShell Chassis (WlrLayer.Top)\n#111111 background + OddEvenFill transparent cutout"]
        Spacers["QuickShell Spacers (WlrLayer.Bottom)\n4 transparent exclusiveZone panels"]
        Mask["Region Input Mask\nAllows clicks through to windows & wallpaper"]
    end

    subgraph AppTier ["User Applications"]
        Term["Alacritty (GPU Terminal)"]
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
    Cache --> Chassis
    Cache --> Term
    Cache --> Launch
    Cache --> Prompt

    Spacers -->|wlr-layer-shell exclusive zones| Niri
    Chassis --> Mask
    Mask -.-> Term
    Mask -.-> LiveWallpaper
```

---

## ⚡ Quick Reference Commands

### Theme & Aesthetics:
```bash
# Switch base palette
python3 ~/dotfiles/theme/apply.py --base minimal   # Charcoal (#111111)
python3 ~/dotfiles/theme/apply.py --base oled      # Pure black (#000000)
python3 ~/dotfiles/theme/apply.py --base grayish   # Slate (#1e1e24)

# Change accent color
python3 ~/dotfiles/theme/apply.py --accent "#90d5ff"

# Adjust corner radius
python3 ~/dotfiles/theme/apply.py --radius 16 --radius-mode shared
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
stow --target="$HOME" alacritty fastfetch gtk niri quickshell zsh iros
stow --no-folding --target="$HOME" yazi        # file manager colors
stow --no-folding --target="$HOME" apps        # default apps
stow --no-folding --target="$HOME" nvim        # Neovim color scheme; pick it with :colorscheme iro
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
# Review pending diffs (Never auto-commit!)
git -C ~/dotfiles diff
git -C ~/dotfiles status
```
