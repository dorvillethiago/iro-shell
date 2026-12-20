# Typography, Fonts & Glyphs Guide

This document captures the font stack, glyph handling, and tricky pitfalls encountered when dealing with terminal icons and Nerd Font codepoints on Fedora Linux.

---

## 1. Font Stack Overview

| Component | Font Family | Source | Purpose |
| :--- | :--- | :--- | :--- |
| **Terminal (Alacritty)** | `JetBrainsMono Nerd Font` | Manual GitHub release | Code editing, CLI icons, terminal glyphs |
| **Desktop Shell UI (QuickShell)** | `Geist` | Variable font (`Type.sans`) | Labels, titles, notifications, Settings |
| **Desktop Shell Mono & Icons (QuickShell)** | `JetBrainsMono Nerd Font` | User fonts (`Type.mono`, `Type.glyphs`) | Clock, values, Nerd Font icons |
| **System Interface** | `Noto Sans` / `Cantarell` | Fedora base system | General desktop UI labels |

---

## 2. The Fedora Nerd Font Trap

> [!WARNING]
> **Do not assume `dnf install jetbrains-mono-fonts` provides Nerd Font icons.**

### The Problem:
1. Fedora's official package `jetbrains-mono-fonts` only packages the **upstream, unpatched** JetBrains Mono typeface. It does **not** include the thousands of developer icons from FontAwesome, Octicons, Devicons, or Material Design.
2. In Wayland terminals and status bars, missing Nerd Font symbols (e.g. `\uf30a` Fedora logo, `\uf08db` Arch glyph, or `󰣛`) fall back to empty rectangular boxes / tofu (`▯`).
3. Running `fc-match` for a Private Use Area (PUA) codepoint like `fc-match :charset=f30a` can misleadingly report `NotoSans-Regular.ttf` even when the font has no glyph for that codepoint, masking the underlying issue.

### The Correct Installation Procedure:
Patched Nerd Fonts must be installed into the user's font directory:
```bash
# 1. Create font directory
mkdir -p ~/.local/share/fonts/JetBrainsMonoNF

# 2. Download official release from ryanoasis/nerd-fonts
curl -Lo /tmp/JetBrainsMono.zip "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip"

# 3. Unzip and rebuild font cache
unzip -o /tmp/JetBrainsMono.zip -d ~/.local/share/fonts/JetBrainsMonoNF/
rm -f /tmp/JetBrainsMono.zip
fc-cache -fv ~/.local/share/fonts/JetBrainsMonoNF/
```

### Exact Font Family String for Alacritty:
In `alacritty.toml`:
```toml
[font.normal]
family = "JetBrainsMono Nerd Font"
style = "Regular"
```
*(Avoid "JetBrainsMonoNL" if you want programming ligatures enabled).*

---

## 3. Japanese Kanji & CJK Rendering in QuickShell (Reference)

If rendering Japanese/CJK text in QML on Fedora, install `google-noto-sans-cjk-vf-fonts` (`NotoSansCJK-VF.ttc`) and load it explicitly with `FontLoader` (`source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"`), as plain `font.family: "Noto Sans CJK JP"` can fail to resolve inside variable `.ttc` collections.
