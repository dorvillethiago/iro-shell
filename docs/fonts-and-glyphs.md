# Typography, Fonts & Glyphs Guide

This document captures the font stack, glyph handling, and tricky pitfalls encountered when dealing with terminal icons, Nerd Font codepoints, and Japanese CJK characters on Fedora Linux.

---

## 1. Font Stack Overview

| Component | Font Family | Source | Purpose |
| :--- | :--- | :--- | :--- |
| **Terminal (Alacritty)** | `JetBrainsMono Nerd Font` | Manual GitHub release | Code editing, CLI icons, terminal glyphs |
| **Desktop Shell (QuickShell)** | `Noto Sans CJK JP` | `google-noto-sans-cjk-vf-fonts` | Kanji logo (**道**), Japanese typography |
| **System Interface** | `Noto Sans` / `Cantarell` | Fedora base system | General desktop UI labels |
| **App Launcher (QuickShell)** | `JetBrainsMono Nerd Font` | User fonts | Application search palette |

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

## 3. Japanese Kanji & CJK Rendering in QuickShell

### 3.1 Why Vector Drawing (SVG Paths) Was Dropped
In early iterations, the top sidebar icon was rendered using raw SVG paths extracted from KanjiVG (4 stroked `ShapePath` elements inside a QML `Shape`). While vector paths are technically font-independent:
1. QuickShell's Qt Quick Shapes implementation does not support `strokeLineCap` or `strokeLineJoin`, causing lines to terminate with harsh rectangular butts.
2. True font rendering provides native hinting, subpixel antialiasing, optical stroke weight balancing, and kerning that raw SVG strokes cannot match.

### 3.2 Proper CJK Installation on Fedora
To render Japanese kanji natively:
```bash
sudo dnf install -y google-noto-sans-cjk-vf-fonts
```
This installs `NotoSansCJK-VF.ttc` (Variable TrueType Collection) into `/usr/share/fonts/google-noto-sans-cjk-vf-fonts/`.

### 3.3 Loading Variable TTC Fonts in QML
Because `NotoSansCJK-VF.ttc` contains multiple language sub-fonts (SC, TC, JP, KR, HK) inside a single `.ttc` container, standard QML `font.family: "Noto Sans CJK JP"` can fail to resolve depending on Qt fontconfig matching.

**The Reliable Solution:** Load the file explicitly via `FontLoader`:
```qml
FontLoader {
    id: cjkFont
    source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
}

Text {
    anchors.centerIn: parent
    text: "道"
    color: root.themeData.accent ?? "#e0e0e0"
    font.family: cjkFont.name
    font.pixelSize: 22
    font.weight: 600 // Maximizes visual presence in dark mode
}
```

- Setting `font.weight: 600` ensures the kanji character (**道** - *The Way / Path*) has sufficient optical mass to balance against the workspace pills and clock numbers below it.
