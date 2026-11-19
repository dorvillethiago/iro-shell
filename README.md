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
├── zsh/
│   └── .zshrc                 # Minimal Zsh config with Starship & plugins
└── README.md
```

---

## ⚡ Deployment with GNU Stow

To link all configurations into `$HOME`:

```bash
cd ~/dotfiles
stow --target=$HOME niri alacritty fastfetch fuzzel gtk quickshell
```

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
| **`Super + P`** | Take a Screenshot (**Interactive UI**) |
| **`Super + Q`** | Close current window |
| **`Super + O`** | Toggle Workspace Overview |
| **`Super + Shift + /`** | Show Niri Hotkey Cheat Sheet |
