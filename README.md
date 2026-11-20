# dorville's dotfiles

Personal dotfiles and rice configuration for **Fedora Linux**, powered by **Niri** (scrollable tiling Wayland compositor), **Alacritty**, and **Fuzzel**.

---

## 🖥️ System Overview

- **OS:** Fedora Linux
- **Compositor:** [Niri](https://github.com/YaLTeR/niri) (Scrollable tiling window manager)
- **Desktop Shell:** [QuickShell](https://github.com/quickshell-mirror/quickshell) (Custom hardware chassis & sidebar)
- **Terminal:** [Alacritty](https://github.com/alacritty/alacritty) (GPU-accelerated, borderless)
- **App Launcher:** [Fuzzel](https://codeberg.org/dnkl/fuzzel) (Wayland dmenu/rofi alternative)
- **Display Manager:** Ly (TUI DM)
- **Wallpaper:** `mpvpaper` live video wallpaper (`Tree.mp4`)
- **Display Setup:** Dual Monitor (4K TV mounted above 2560x1080 Ultrawide)

---

## 📁 Repository Structure

Managed with **GNU Stow**:

```text
~/dotfiles/
├── alacritty/
│   └── .config/alacritty/alacritty.toml
├── claude/                    # Claude Code: CLAUDE.md, settings, /commands, skills (stowed)
├── docs/                      # Comprehensive technical docs & agent guidelines
│   ├── README.md              # Documentation index
│   ├── agent-rules.md         # Operational rules & zero git-pollution guidelines
│   ├── theme-engine.md        # Central theme engine architecture
│   ├── quickshell.md          # Hardware chassis, layer-shell spacers & QML gotchas
│   ├── niri-compositor.md     # Multi-monitor setup & window management
│   ├── fonts-and-glyphs.md    # Typography, Nerd Fonts & Japanese CJK guide
│   ├── zsh.md                 # Shell setup, stow conflicts & nvm loading
│   ├── webapps.md             # `webapp` tool: Chromium app windows, registry, app-ids
│   └── claude.md              # Claude Code config: instructions, settings, commands, skills
├── fastfetch/
│   └── .config/fastfetch/config.jsonc
├── fuzzel/
│   └── .config/fuzzel/fuzzel.ini
├── gtk/
│   └── .config/
│       ├── gtk-3.0/settings.ini
│       └── gtk-4.0/settings.ini
├── niri/
│   └── .config/niri/config.kdl
├── quickshell/
│   └── .config/quickshell/shell.qml
├── theme/
│   ├── colors.json            # Central design tokens / Single Source of Truth
│   └── apply.py               # Generates ~/.cache/theme/ runtime colors
├── webapps/
│   ├── .config/webapps/defaults.json  # Default web apps (WhatsApp, Notion), read-only
│   └── .local/bin/webapp          # Web app manager CLI
├── zsh/
│   └── .zshrc                 # Minimal Zsh config with Starship & plugins
└── README.md
```

---

## 📚 Technical Documentation

Comprehensive architecture guides, tricky gotchas, and guidelines for maintainers and AI agents are located in [`docs/`](file:///home/dorville/dotfiles/docs/README.md):

- 🤖 **[Agent Rules & Git Hygiene](file:///home/dorville/dotfiles/docs/agent-rules.md):** Mandatory review workflow (never auto-commit) and zero-runtime-pollution standards.
- 🎨 **[Theme Engine](file:///home/dorville/dotfiles/docs/theme-engine.md):** Base variant catalog, dynamic accent calculation, and radius geometry modes.
- 🖥️ **[QuickShell Chassis](file:///home/dorville/dotfiles/docs/quickshell.md):** Optical cutout illusion, input mask click-through, and layer-shell spacers.
- 🪟 **[Niri Compositor](file:///home/dorville/dotfiles/docs/niri-compositor.md):** Dual-monitor scaling (4K TV above Ultrawide) and window layout rules.
- 🔤 **[Fonts & Glyphs](file:///home/dorville/dotfiles/docs/fonts-and-glyphs.md):** Fedora Nerd Font installation, CJK `.ttc` handling, and Japanese kanji rendering.
- 🐚 **[Zsh Shell](file:///home/dorville/dotfiles/docs/zsh.md):** Bash-login vs zsh-terminal split, stowing `.zshrc`, and loading nvm/Node.
- 🤖 **[Claude Code Config](file:///home/dorville/dotfiles/docs/claude.md):** global instructions, `/task` & `/manage-review`, `pr-description` skill, global settings.
- 🌐 **[Web Apps](file:///home/dorville/dotfiles/docs/webapps.md):** `webapp` CLI for WhatsApp Web & co. as Chromium app windows, Fuzzel launchers, Niri app-ids.

---

## ⚡ Deployment with GNU Stow

To link all configurations into `$HOME`:

```bash
cd ~/dotfiles
stow --target=$HOME niri alacritty fastfetch fuzzel gtk quickshell zsh
stow --no-folding --target=$HOME webapps   # see docs/webapps.md
stow --no-folding --target=$HOME claude    # see docs/claude.md
webapp sync   # generate launchers for the default web apps
```

If stow reports a conflict for `.zshrc`, a plain (non-symlinked) `~/.zshrc` already exists. See [Zsh Shell](file:///home/dorville/dotfiles/docs/zsh.md) for how to resolve it.

To unlink a package:
```bash
stow -D --target=$HOME <package-name>
```

---

## ⌨️ Important Keybindings

| Keybinding | Action |
| :--- | :--- |
| **`Super`** or **`Super + Space`** | Open App Launcher (**Fuzzel**) |
| **`Super + Enter`** | Open Terminal (**Alacritty**) |
| **`Super + B`** | Open Web Browser (**Zen Browser**) |
| **`Super + E`** | Open File Manager (**Nautilus**) |
| **`Super + Z`** | Open Code Editor (**Zed**) |
| **`Super + Shift + T`** | Open Appearance Studio (**Theme, Accent, Radius**) |
| **`Super + P`** | Take a Screenshot (**Interactive UI**) |
| **`Super + Q`** | Close current window |
| **`Super + O`** | Toggle Workspace Overview |
| **`Super + Shift + /`** | Show Niri Hotkey Cheat Sheet |
