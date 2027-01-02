# Iro Shell
<img src="docs/iro.webp" width="100%" alt="Playing a song from the island, opening Neovim, a music player and Yazi, then changing Iro's theme and wallpaper" />

*Wallpapers take on the theme's colors when you turn that on in Settings → Themes.*

**Iro** (色, "color") is a polished desktop for **Fedora Linux** themed end-to-end—including a color grade for wallpapers—from curated color palettes. Built on **Niri** (scrollable tiling Wayland compositor), **QuickShell** and **kitty**.

---

## 🚀 Install

On a fresh **Fedora 44 or newer** (Workstation or any spin, not Atomic/Silverblue), as your normal user:

```bash
curl -fsSL https://raw.githubusercontent.com/dorvillethiago/iro-shell/main/bootstrap.sh | bash
```

It downloads this repo to `~/dotfiles`, shows exactly what it will change, and only starts after you confirm. Then log out and pick **Niri** at your login screen; without one, the installer tells you the command that starts it.

- **Preview first:** `... | bash -s -- --dry-run`
- **What it changes:** installs packages with dnf (Chromium too, for web apps), enables community COPR repos for QuickShell, and for Zen Browser if you pick it (asked first), asks which web browser you want (keep yours, Firefox, Zen Browser or none), installs JetBrainsMono Nerd Font, starship and yazi for your user, links the configs into `$HOME` (anything in the way is backed up to `~/.dotfiles-backup/`), and optionally makes zsh your login shell (asked). Your display manager and login screen are left alone.
- **Afterwards:** `iros update` to get the latest version, `iros doctor` to check the setup, `iros uninstall` to remove it and restore your backups.
- **AppImages:** `appimage install FILE` (or `appi FILE`) moves one to `~/Applications` and adds it to the launcher; `appimage list` and `appimage remove NAME` manage them. Settings → AppImages does the same, offers those in Downloads, and lets you choose one from anywhere.
- **Monitors:** none are hard-coded. Niri arranges your screens automatically; adjust them in Settings → Display. Those settings are saved in `~/.config/niri/local.kdl`, which stays on your machine.

Details: [docs/installer.md](docs/installer.md).

---

## 🖥️ System Overview

- **OS:** Fedora Linux
- **Compositor:** [Niri](https://github.com/YaLTeR/niri) (Scrollable tiling window manager)
- **Desktop Shell:** [QuickShell](https://github.com/quickshell-mirror/quickshell) (Dynamic island at the screen edge)
- **Terminal:** [kitty](https://github.com/kovidgoyal/kitty) (GPU-accelerated, borderless, with a cursor that glides)
- **App Launcher:** [QuickShell](https://github.com/quickshell-mirror/quickshell) (Custom modern application launcher)
- **Wallpaper:** `swaybg`, with a fade between wallpapers drawn by the shell; wallpapers live in `~/Wallpapers` (seven NASA pictures are provided)

---

## 📁 Repository Structure

Managed with **GNU Stow**:

```text
~/dotfiles/
├── kitty/
│   └── .config/kitty/kitty.conf
├── bootstrap.sh               # curl | bash entry point: clones to ~/dotfiles, runs install.sh
├── install.sh                 # guided installer (see docs/installer.md)
├── lib/                       # installer UI, steps, and fileio.py (safe writes for the Python scripts)
├── packages/fedora.txt        # dnf packages the installer installs
├── iros/                      # the `iros` command (update / doctor / uninstall) and `appimage`
├── tests/                     # installer test suite (tests/run.sh) + Fedora container test
├── docs/                      # Comprehensive technical docs & agent guidelines
│   ├── README.md              # Documentation index & rules for the tree
│   ├── theme-engine.md        # Central theme engine architecture
│   ├── quickshell.md          # Island architecture, layer-shell spacers & QML gotchas
│   ├── niri-compositor.md     # Multi-monitor setup & window management
│   ├── fonts-and-glyphs.md    # Typography, Nerd Fonts & Japanese CJK guide
│   ├── zsh.md                 # Shell setup, stow conflicts & nvm loading
│   ├── webapps.md             # `webapp` tool: Chromium app windows, registry, app-ids
│   └── installer.md           # installer, `iros` command, tests & CI
├── compositors/
│   └── .config/iro/niri.kdl   # What Iro adds to a niri config
├── fastfetch/
│   └── .config/fastfetch/config.jsonc
├── gtk/
│   └── .config/
│       ├── gtk-3.0/settings.ini
│       └── gtk-4.0/settings.ini
├── niri/
│   └── .config/niri/config.kdl    # A niri config to start from; the installer copies it
├── quickshell/
│   └── .config/quickshell/shell.qml
├── theme/
│   ├── colors.json            # Central design tokens / Single Source of Truth
│   └── apply.py               # Generates ~/.cache/theme/ runtime colors
├── webapps/
│   ├── .config/webapps/defaults.json  # Default web apps (none by default), read-only
│   └── .local/bin/webapp          # Web app manager CLI
├── zsh/
│   └── .zshrc                 # Minimal Zsh config with Starship & plugins
└── README.md
```

---

## 📚 Technical Documentation

Comprehensive architecture guides, tricky gotchas, and guidelines for maintainers and AI agents are located in [`docs/`](docs/README.md):

- 🎨 **[Theme Engine](docs/theme-engine.md):** Curated color palettes, Chameleon, OKLab wallpaper grading, and light/dark cursor sync.
- 🖥️ **[QuickShell Island](docs/quickshell.md):** Dynamic island, input mask click-through, and layer-shell spacers.
- 🪟 **[Niri Compositor](docs/niri-compositor.md):** Monitor settings, scaling and window layout rules.
- 🔤 **[Fonts & Glyphs](docs/fonts-and-glyphs.md):** Fedora Nerd Font installation, CJK `.ttc` handling, and Japanese kanji rendering.
- 🐚 **[Zsh Shell](docs/zsh.md):** Bash-login vs zsh-terminal split, stowing `.zshrc`, and loading nvm/Node.
- 🌐 **[Web Apps](docs/webapps.md):** `webapp` CLI for WhatsApp Web & co. as Chromium app windows, application launchers, Niri app-ids.

---

## 🖌️ Neovim, gh-dash and tmux

Iro brings colors for these three, not the programs or a setup for them. All follow the desktop's theme while they are open.

**Neovim** (0.10 or newer) uses Iro's colors unless your config chooses a color scheme, also with lazy.nvim. LazyVim chooses one itself, so there you ask for Iro, in `~/.config/nvim/lua/plugins/theme.lua`:

```lua
return { { "LazyVim/LazyVim", opts = { colorscheme = "iro" } } }
```

**[gh-dash](https://gh-dash.dev)**, a dashboard for GitHub: install it with `gh extension install dlvhdr/gh-dash`, then start it with `ghd`. It keeps your own sections and only changes the colors. Plain `gh dash` stays as it is; to give it Iro's colors too, as they were when `ghd` last started, add this to `~/.config/gh-dash/config.yml`:

```yaml
include:
  - iro.yml
```

**tmux** in kitty can use Iro's accent. Load it in your `tmux.conf`, then use `colour#{@accent}` where you want it:

```tmux
source-file -q ~/.cache/theme/tmux.conf
set -g pane-active-border-style "fg=colour#{@accent}"
```

---

## ⚡ Manual install with GNU Stow

The installer above does this for you. To link the configurations by hand instead (packages and fonts not included):

```bash
cd ~/dotfiles
stow --target="$HOME" niri fastfetch gtk quickshell zsh iros
stow --no-folding --target="$HOME" compositors # what Iro adds to niri: ~/.config/iro/niri.kdl
stow --no-folding --target="$HOME" kitty       # terminal
stow --no-folding --target="$HOME" yazi        # file manager colors (Yazi itself: see docs/installer.md)
# Your niri config, from the starter. To keep one you have, add this line to its end instead:
#   include optional=true "~/.config/iro/niri.kdl"
mkdir -p ~/.config/niri && sed 's|"~/dotfiles/compositors/|"~/|' niri/.config/niri/config.kdl > ~/.config/niri/config.kdl
python3 theme/apply.py                         # generate theme files niri/kitty/quickshell read
stow --no-folding --target="$HOME" cursors     # dark & light cursor themes
stow --no-folding --target="$HOME" apps        # default apps
stow --no-folding --target="$HOME" nvim        # Neovim color scheme; pick it with :colorscheme iro
stow --no-folding --target="$HOME" gh-dash     # ghd: gh-dash in Iro's colors
stow --no-folding --target="$HOME" webapps     # web apps (needs Chromium), see docs/webapps.md
```

If stow reports a conflict for `.zshrc`, a plain (non-symlinked) `~/.zshrc` already exists. See [Zsh Shell](docs/zsh.md) for how to resolve it.

To unlink a package:
```bash
stow -D --target="$HOME" <package-name>
```

---

## ⌨️ Important Keybindings

| Keybinding | Action |
| :--- | :--- |
| **`Super`** or **`Super + Space`** | Open App Launcher (**QuickShell**); `g/words` searches Google, `yt/words` YouTube |
| **`Super + V`** | Open what you copied: search it, `Enter` copies it again, `Ctrl + P` pins it, `Delete` removes it |
| **`Super + Enter`** | Open Terminal (**kitty**, or the one you chose) |
| **`Super + B`** | Open Web Browser (**your default browser**) |
| **`Super + E`** | Open File Manager (**your default file manager**) |
| **`Super + Shift + S`** | Open Settings (**QuickShell**) |
| **`Super + P`** | Take a Screenshot (**Interactive UI**) |
| **`Super + Q`** | Close current window |
| **`Super + O`** | Toggle Workspace Overview |
| **`Super + Shift + /`** | Show Niri Hotkey Cheat Sheet |

---

## 🔒 Privacy & Security

Iro Shell has no telemetry. What it may request online:

- **Web app icons:** adding a web app, refreshing its icon or running `webapp sync` (the installer runs it if you already have web apps) asks the site for an icon. If the site has none that works, its domain goes to Google's favicon service. `webapp add NAME URL --no-icon` skips this only until the next `webapp sync` without `--no-icons`, such as the one `iros update` may run; setting an icon file (`webapp icon NAME FILE`) avoids it for good.
- **Album art:** the island loads the cover address your media player gives it, which can be on the internet. The lock screen loads only local files.
- **Online wallpapers:** using Settings → Wallpaper → **Find** queries Wallhaven (`wallhaven.cc`) or Bing (`bing.com`) for thumbnails and downloads pictures you pick.
- **Wi-Fi sign-in pages:** signing in to a network from the island's Network page opens a Fedora test page.
- **Installing and updating:** Fedora, COPR and GitHub.

To report a security problem, see [SECURITY.md](SECURITY.md).

---

## 📄 License

[MIT](LICENSE), with these exceptions: [`niri/.config/niri/config.kdl`](niri/.config/niri/config.kdl) and [`compositors/.config/iro/niri.kdl`](compositors/.config/iro/niri.kdl) are adapted from [niri](https://github.com/niri-wm/niri)'s default configuration and stay under [GPL-3.0-or-later](LICENSES/GPL-3.0-or-later.txt). The cursors in [`cursors/`](cursors/.local/share/icons/Windows-11-Cursors-Concept-Dark/README.txt) are Windows 11 Cursors Concept by [JepriCreations](https://www.deviantart.com/jepricreations), shared under the author's terms (free, credited, not renamed). The wallpapers in [`theme/wallpapers/`](theme/wallpapers/README.md) are NASA pictures with their own credits.
