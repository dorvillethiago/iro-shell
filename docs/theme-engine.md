# Curated Theme Engine Architecture

The theme engine provides a centralized, single-command system for theming the entire desktop environment—including a color grade for wallpapers—from **17 curated color palettes**, while strictly preserving a clean git working tree.

---

## 1. Core Architecture

```mermaid
flowchart TD
    subgraph RepoTier ["Git Repository (Read-Only Catalog)"]
        Catalog["theme/colors.json\n(17 curated themes, Chameleon, geometry defaults)"]
        ApplyPy["theme/apply.py\n(Theme compiler & generator)"]
        WallpaperPy["theme/wallpaper.py\n(swaybg + wallpaper grading, grade.py)"]
    end

    subgraph UserTier ["Runtime State (Machine-Local)"]
        StateJson["~/.cache/theme/state.json\n(Active theme, theme_wallpaper, effects, wallpaper)"]
    end

    subgraph GeneratedTier ["Generated Runtime Configs (~/.cache/theme/)"]
        Kitty["kitty.conf"]
        Niri["niri.kdl"]
        Gtk["gtk-4.css"]
        Starship["starship.toml"]
        QuickShell["theme.json"]
        Fastfetch["fastfetch.jsonc"]
        Btop["btop.theme"]
        Tmux["tmux.conf"]
        GradedWall["wallpapers/*.grade-*.jpg"]
    end

    Catalog --> ApplyPy
    Catalog --> WallpaperPy
    StateJson --> ApplyPy
    ApplyPy --> GeneratedTier
    WallpaperPy --> GradedWall
    GeneratedTier -->|import / include / FileView| Apps["Running Apps (kitty, Niri, QuickShell, GTK 4, Neovim, Starship, Fastfetch, btop, Yazi, tmux)"]
```

### The Three Tiers:
1. **Catalog Template (`~/dotfiles/theme/colors.json`)**:
   - Git-tracked single source of truth read by `theme/apply.py`, `theme/wallpaper.py`, and `ThemesPage.qml`.
   - Defines **17 curated themes** and **Chameleon**, made from the wallpaper (section 3b) (`catppuccin`, `cyberpunk`, `dracula`, `everforest`, `github-light`, `gruvbox`, `iro`, `night-owl`, `noir`, `nord`, `oceanic-next`, `onedark`, `shades-of-purple`, `solarized`, `sunset-aurant`, `synthwave-84`, `tokyo-dark`; `iro` is the default), each with surfaces, foregrounds, `accent`, `support`, `light` flag, and full 16-color `ansi` palette. Each dark theme keeps its own depth and tint: its background sits between 0.13 and 0.25 OKLab lightness, in the order of its original palette (`noir`, neutral and the darkest, and `iro`, neutral with one vivid accent for any wallpaper, were made here), so they don't all read as the same near-black on the shell's black frame. The shell itself (`theme.json`) and niri's window borders don't take that depth: `apply.py` keeps their background, surfaces and border no lighter than `SHELL_SURFACE_MAX` (OKLab 0.15 / 0.19 / 0.23 / 0.32), with the theme's tint, so cards and rims look alike on the black frame whatever the theme. Apps (terminal, GTK, Neovim, btop) keep the theme's own depth.
   - Themes taken out as near-copies of another (`material`, `tokyo-moon`, `tokyo-storm`, `arcdark`, `atomdark`, `sunset-saffron`, `sunset-tangerine`) are listed in `RETIRED_THEMES` in `theme/apply.py`: a saved choice of one moves to the theme that replaced it. `material-you` moves to `chameleon` the same way.
   - **Never mutated at runtime.**
2. **Runtime State (`~/.cache/theme/state.json`)**:
   - Stores active overrides (`theme`, `theme_wallpaper`, `theme_wallpaper_strength`, `folder_icons`, `border_radius`, `frame_shadow`, `window_shadow`, `focus_border`, `border_width`, `blur`, `grain`, `window_opacity`, `anim_style`, `wallpaper`).
   - Serialized under a lock (`state.json.lock`, see `lib/fileio.py`).
3. **Generated Config Cache (`~/.cache/theme/*`)**:
   - Ephemeral configuration snippets consumed by desktop apps via includes, imports, or file watchers.

---

## 2. CLI Usage (`apply.py`)

```bash
# View active settings and all 17 curated themes and Chameleon
python3 ~/dotfiles/theme/apply.py --list

# Switch curated theme (default: iro; includes github-light)
python3 ~/dotfiles/theme/apply.py --theme catppuccin

# Toggle wallpaper tinting (default: off)
python3 ~/dotfiles/theme/apply.py --theme-wallpaper on
python3 ~/dotfiles/theme/apply.py --theme-wallpaper off

# Adjust corner radius, shadows, blur, grain, borders, folder icons, and animations
python3 ~/dotfiles/theme/apply.py --radius 16
python3 ~/dotfiles/theme/apply.py --folder-icons muted
python3 ~/dotfiles/theme/apply.py --anim-style slide
python3 ~/dotfiles/theme/apply.py --frame-shadow soft --window-shadow faint
python3 ~/dotfiles/theme/apply.py --blur 70 --grain 20 --window-opacity 0.85
python3 ~/dotfiles/theme/apply.py --focus-border spread --border-width 2

# Reset all runtime overrides back to colors.json defaults
python3 ~/dotfiles/theme/apply.py --reset
```

---

## 3. Wallpaper Tinting (a color grade)

When `theme_wallpaper` is enabled (opt-in; off by default), `theme/wallpaper.py` color-grades the active displayable wallpaper toward the theme. `theme/grade.py` makes a 3D lookup table (`.cube`, 33 points a side) from the theme, which `ffmpeg` applies with its `lut3d` filter:

- Each color keeps its OKLab lightness, so the picture keeps its shape, and turns toward the theme's own hues (its background's tint, accent and support color), pulled by each the closer it is, with a small pull to stay. Shadows lean to the background's tint, highlights to the accent.
- `theme_wallpaper_strength` (10–100%, default `50%`, Settings → Themes → **Tint strength** or `--theme-wallpaper-strength`) is how far hues turn: never a cross-fade of two pictures, so a middle strength doesn't go muddy or grey.
- A theme whose own colors are muted takes color out with it (Noir toward grey). A theme marked `"neutral": true` in `colors.json` (Iro) leaves pictures exactly as they are, and gets no tinted copy at all.
- The user's original file in `~/Wallpapers` is never modified; `state.json` always stores the raw source path.
- Lookup tables are kept in `~/.cache/theme/wallpapers/grades/<theme>.<sig>.<strength>.cube` and tinted pictures in `~/.cache/theme/wallpapers/<basename>.<hash>.<theme>.<sig>.grade-<strength>.jpg`; `<sig>` follows the theme's colors and the grade's version, so a changed theme is never served an old picture.
- `wallpaper_blur.jpg` (overview backdrop) is generated from the active themed wallpaper (or raw wallpaper when `theme_wallpaper` is off).
- If grading fails, `wallpaper.py` falls back cleanly to the raw wallpaper.

---

## 3b. Chameleon (from the wallpaper)

`chameleon` in `colors.json` is marked `"dynamic": true`: `apply.py` makes its colors from the current wallpaper with `theme/chameleon.py` and [matugen](https://github.com/InioX/matugen) (a dnf package, COPR `lionheartp/Hyprland`, the one Quickshell comes from). It was called Material You before; Iro now picks the hue with more care.

- **The hue is Iro's pick**, from the picture scaled to 64×36 in OKLab: the leading one. Each area counts by its color strength squared, so vivid areas lead, and less the darker it is, so amber trees win over the nearly black forest around them. A hue covering under 0.5% of the picture is a speck and doesn't count.
- **Orange, not red:** a leading hue within 30° of red gives way to a clear orange when 4% of the picture's color is orange. A light beam from red to orange averages to red, and red made as light as an accent is a salmon that looks like an error. A picture that is only red keeps its red.
- **The palette is matugen's** (`matugen color hex <seed> -t scheme-tonal-spot -m dark`). Its support color is the accent's own hue, paler and as light (`secondary`), so the two look like one set on every wallpaper and no color appears that the accent doesn't have. Material's `tertiary`, about 60° further round, was used before: it put purple beside every blue picture. Taking support from the picture's second hue was tried: the pairs landed anywhere from the same hue to opposite ones, and competed.
- **Black and white:** when the leading color itself is almost grey (strength under 0.02), Material would invent a blue, so Iro makes the theme: accent near white, support grey, terminal colors about half as strong.
- Material's dark roles become the theme: `surface` the background, `surface_container`/`_high` the surfaces, `outline_variant` the border, all held to a nearly grey tint (`TINT`: a tinted window looks like a mistake next to apps that don't follow the theme), `on_surface`/`on_surface_variant` the text, `secondary_container` the selection, `primary` the accent, `secondary` the support color. Terminal colors are the usual hues, each turned up to 15° toward the accent, but red steps away from a warm one.
- It is `"neutral"`: the wallpaper is never tinted toward a theme made from it.
- The result is kept in `~/.cache/theme/chameleon.json`, per picture. When the picture can't be read, or matugen is missing or fails, the entry's own colors (Iro's) stay, and nothing is remembered. After changing the rules, raise `VERSION`. Setting a wallpaper (`wallpaper.py --set`) with Chameleon active applies the theme again (`apply.py`, which sets the wallpaper itself, doesn't ask). The Themes page and the island's themes show its card in the colors last made.

## 4. Application Integration Matrix

| Application | Config Location | How Theme is Injected | Live Reload Mechanism |
| :--- | :--- | :--- | :--- |
| **QuickShell** | `quickshell/.config/quickshell/shell.qml` | `FileView` on `~/.cache/theme/theme.json` (the outer shell in `theme.background`, with theme-tinted cards, borders, and accents; `accent_text` adapts automatically) | `qs ipc call theme reload` |
| **Niri** | `compositors/.config/iro/niri.kdl` | `include "~/.cache/theme/niri.kdl"` (cursor theme light/dark, focus border, border width, shadows, blur/grain, window animations) | `niri msg action load-config-file` |
| **kitty** | `kitty/.config/kitty/kitty.conf` | `include ~/.cache/theme/kitty.conf` (opacity, curated primary + 16 ANSI colors + indexed 88–95 banner gradient, 96–98 surfaces, tabs and splits) | `pkill -USR1 kitty` (kitty watches `kitty.conf` itself, but not what it includes). On a laptop's battery the shell also writes `kitty-cursor.conf` there: a solid cursor instead of the fade (`components/KittyCursor.qml`) |
| **GTK 3/4 / libadwaita** | `gtk/.config/gtk-4.0/gtk.css` | `@import` of `~/.cache/theme/gtk-4.css`; switches `color-scheme` (`prefer-light` / `prefer-dark`), `gtk-theme` (`adw-gtk3` / `adw-gtk3-dark`), and `cursor-theme` (light/dark) | `reload_gtk()` via `gsettings` |
| **Folder icons** | `theme/folder_icons.py` | Recolored copies of Papirus-Dark folder SVGs in `~/.local/share/icons/Papirus-Dark/.iro-folders` | Directory mtime touch |
| **Neovim** | `nvim/.local/share/nvim/site/lua/iro/` | Reads curated UI + ANSI palette and `light` flag directly from `theme.json`, setting `vim.o.background` (`light`/`dark`) | `uv.new_fs_event` watcher on `~/.cache/theme` |
| **gh-dash** | `gh-dash/.local/bin/ghd` | `ghd` runs `gh dash` with stand-in colors and swaps them, on their way to the screen, for terminal slots (accent 88, support 95). It also writes fixed colors to `~/.config/gh-dash/iro.yml` for plain `gh dash` | kitty reload; `iro.yml` the next time `ghd` starts |
| **Starship** | `zsh/.zshrc` | `export STARSHIP_CONFIG="$HOME/.cache/theme/starship.toml"` | Next prompt |
| **Fastfetch** | `zsh/.zshrc` | Shell wrapper passes `-c ~/.cache/theme/fastfetch.jsonc` (`accent` → `support` gradient via ANSI 88–95) | Instant ANSI re-indexing |
| **Terminal greeting** | `zsh/.zshrc` | Reads `~/.cache/theme/color-name`: the accent's traditional Japanese name, from `theme/color_names.py` | `tell_greetings()` writes to the pipe of each terminal still showing it |
| **btop** | `~/.config/btop/themes/iro.theme` | Symlink to `~/.cache/theme/btop.theme` (CPU/temp/proc in `accent`, memory/network in `support`) | `pkill -USR2 btop` |
| **Yazi** | `yazi/.config/yazi/theme.toml` | Uses terminal colors only: ANSI names, and the kitty slots that hold the theme's accent (88), background (96), raised surface (97) and border (98) | kitty reload |
| **tmux** | the user's own `tmux.conf` | `~/.cache/theme/tmux.conf` sets `@accent` to 88, the kitty color that holds the accent; a `tmux.conf` loads it and uses `colour#{@accent}` | kitty reload |
