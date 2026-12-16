# Dynamic Theme Engine Architecture

The theme engine provides a centralized, single-command system for theming the entire desktop environment. It decouples the aesthetic design tokens from application-specific configuration formats while strictly preserving a clean git working tree.

---

## 1. Core Architecture

The theme engine operates on a three-tier model:

```mermaid
flowchart TD
    subgraph RepoTier ["Git Repository (Read-Only Templates)"]
        Catalog["theme/colors.json\n(Bases catalog, default accent, ANSI, geometry)"]
        ApplyPy["theme/apply.py\n(Theme compiler & generator)"]
        PalettePy["theme/palette.py\n(Color steps, in HCT)"]
    end

    subgraph UserTier ["Runtime State (Machine-Local)"]
        StateJson["~/.cache/theme/state.json\n(Active base, custom accent, radius mode)"]
    end

    subgraph GeneratedTier ["Generated Runtime Configs (~/.cache/theme/)"]
        Alacritty["alacritty.toml"]
        Niri["niri.kdl"]
        Gtk["gtk-4.css"]
        Starship["starship.toml"]
        QuickShell["theme.json"]
        Fastfetch["fastfetch.jsonc"]
        Btop["btop.theme"]
    end

    Catalog --> ApplyPy
    PalettePy --> ApplyPy
    StateJson --> ApplyPy
    ApplyPy -->|Generates without git pollution| GeneratedTier

    GeneratedTier -->|import / include / FileView| Apps["Running Apps (Alacritty, Niri, QuickShell, Starship, Fastfetch, btop, Yazi through Alacritty)"]
```

### The Three Tiers:
1. **Catalog Template (`~/dotfiles/theme/colors.json`)**:
   - Git-tracked single source of truth.
   - Defines the available dark base palettes (`oled`, `minimal`, `grayish`), standard ANSI colors, default accent, and fallback geometry values.
   - **Never mutated at runtime.**
2. **Runtime State (`~/.cache/theme/state.json`)**:
   - Created on the fly by `apply.py`.
   - Stores current active overrides (e.g. `base: "minimal"`, `accent: "#90d5ff"`, `border_radius: 16`, `radius_mode: "shared"`).
   - Ignored by git because it lives outside the repository under `~/.cache/`.
   - `apply.py` and `wallpaper.py` hold a lock (`state.json.lock`, see `lib/fileio.py`) while changing it, so concurrent commands wait for each other. Anything new that rewrites the state, or `wallpapers.json` (which records the active wallpaper), must do the same.
3. **Generated Config Cache (`~/.cache/theme/*`)**:
   - Ephemeral configuration snippets consumed directly by desktop components via includes, imports, or file watchers.

---

## 2. CLI Usage (`apply.py`)

The engine is controlled via `~/dotfiles/theme/apply.py`:

```bash
# View active settings and available base variants
python3 ~/dotfiles/theme/apply.py --list

# Switch dark base variant (oled | minimal | grayish)
python3 ~/dotfiles/theme/apply.py --base oled

# Change dynamic accent color (any valid 3- or 6-digit hex)
python3 ~/dotfiles/theme/apply.py --accent "#90d5ff"

# How much of the accent's color the desktop takes on (Settings > Colors, the Look grid):
# accent (the default: grays and the accent), soft or rich (the base takes on the accent's hue; rich also makes a faint accent as colorful as Material's)
python3 ~/dotfiles/theme/apply.py --color soft

# The support color beside the accent, for the media player (Settings > Colors > Support color):
# off (the accent again, the default), neighbor, quiet or wallpaper
python3 ~/dotfiles/theme/apply.py --support quiet

# Toggle or set wallpaper-driven auto accent mode
python3 ~/dotfiles/theme/apply.py --auto-accent on      # Automatically derive accent on wallpaper switch
python3 ~/dotfiles/theme/apply.py --auto-accent off     # Manual accent color selection
python3 ~/dotfiles/theme/apply.py --auto-accent toggle  # Flip state between on and off
python3 ~/dotfiles/theme/apply.py --auto-look on        # The wallpaper picks the base and --color (--base or --color turns it off)

# Extract dominant accent color from any image or video wallpaper
python3 ~/dotfiles/theme/apply.py --extract-accent ~/Wallpapers/Tree-Still.png

# Adjust corner radius across the system
python3 ~/dotfiles/theme/apply.py --radius 16

# Change border radius calculation mode
python3 ~/dotfiles/theme/apply.py --radius-mode shared     # 1:1 window vs container radius
python3 ~/dotfiles/theme/apply.py --radius-mode concentric # Outer radius = inner radius + padding

# Folder icons in Files and other GTK apps (neutral | muted | accent | original, which turns it off)
python3 ~/dotfiles/theme/apply.py --folder-icons neutral

# How niri opens, closes and moves windows (grow | slide | ink | bounce; see theme/niri_animations.py)
# and how fast (0 turns animations off, whatever the style)
python3 ~/dotfiles/theme/apply.py --anim-style slide --anim-speed 0.6

# Soft shadows (off | faint | soft | deep), each set on its own: the frame's on the wallpaper,
# drawn by QuickShell, and the windows', drawn by niri (WINDOW_SHADOWS in apply.py)
python3 ~/dotfiles/theme/apply.py --frame-shadow soft --window-shadow faint

# Background blur, 0 (off) to 100 (default 80; 50 is niri's own), for windows and the shell's frame alike:
# niri has one blur strength for everything (blur_params in apply.py). And the background
# opacity of the terminal and the Files window, 0.5 to 1.0 (default 0.95). It isn't in Settings:
# a light wallpaper needs it high for the text, a dark one low for the blur to show, so a window
# is as see-through as its text allows (glass.py): the brightest tenth of the glass inside the
# frame may come through at most 22/255 above the window's color, never more solid than this
# value nor more than 0.2 under it; vivid colors count as bright as they look. theme.json keeps
# this value and `window_opacity_shown`, and a new wallpaper re-themes when that changes
python3 ~/dotfiles/theme/apply.py --blur 70 --window-opacity 0.85

# The focused window's border: lit (muted accent at the top fading down), accent, soft
# (the muted accent all around), neutral (the base's muted gray), spread (one gradient over the
# whole screen, each window showing its part) or plain (default; no focus mark: the focused window keeps the same gray border as the others). The width, 0 to 3 px, is every window's; 0 turns the borders off
python3 ~/dotfiles/theme/apply.py --focus-border spread --border-width 2

# Grain over the blur, 0 (none) to 100, niri's blur noise from 0 to 0.1 (default 50, 0.05):
# fine noise that also hides the blur's banding. Kept while the blur is off
python3 ~/dotfiles/theme/apply.py --grain 20

# Reset all runtime overrides back to colors.json template defaults
python3 ~/dotfiles/theme/apply.py --reset
```

---

## 3. Application Integration Matrix

Each application hooks into `~/.cache/theme/` through its native extension or inclusion mechanism:

| Application | Config Location | How Theme is Injected | Live Reload Mechanism |
| :--- | :--- | :--- | :--- |
| **QuickShell** | `quickshell/.config/quickshell/shell.qml` | `FileView { path: ".../theme.json"; onFileChanged: Quickshell.reload() }` | Reactive hot reload on file touch |
| **Niri** | `niri/.config/niri/config.kdl` | `include "~/.cache/theme/niri.kdl"`. The focused window's border follows `--focus-border` (`border_block`); by default it is lit from the top: a muted accent (`focus_light`, half accent and half gray) fading down to the base's border color. The other windows keep the base's border color all around. niri gradients have only two stops and can't be animated | Automatic Niri config reload |
| **Alacritty** | `alacritty/.config/alacritty/alacritty.toml` | `import = ["~/.cache/theme/alacritty.toml"]` | Inotify touch & IPC (`alacritty msg config -r`) |
| **Files and other GTK 4 apps** | `gtk/.config/gtk-4.0/gtk.css` | `@import` of `~/.cache/theme/gtk-4.css`; only the Files window is see-through | High contrast is flipped and put back (`reload_gtk`): GTK 4 reads the file again only when that or dark mode changes |
| **Zen Browser** | `theme/zen.py` | Writes the CSS to `~/.cache/theme/zen/`. With the live theme in Zen's folder (`iro-zen.cfg`, from `theme/firefox/iro.cfg`, put there by the installer), Zen loads it from there and swaps it within a second of a change, and the profiles' CSS files carry none of it (Zen would load theirs after it, and it would win). Without it, for each profile in Zen's `profiles.ini` (`~/.config/zen`, or `~/.zen`), adds a block between Iro's marks to `chrome/userChrome.css` (the window clear and painted with the base at the terminal's opacity; Zen's bars, tabs, floating search bar and menus in the theme's colors), `chrome/userContent.css` (New Tab and blank pages on the glass; websites keep their own) and `user.js` (see-through window, userChrome read). The rest of each file stays, and Zen Mods' `zen-themes.css` is never touched. Nothing is made without a profile. `iros uninstall` takes the blocks and the live theme out | Within a second (live); else when Zen opens again |
| **Web apps (Firefox)** | `theme/webapps.py` | Writes `userChrome.css` (the window: no toolbars, the base at the terminal's opacity) and `userContent.css` (WhatsApp and Notion cleared to that glass, with the theme's surfaces and a sent-message color leaning to the accent) to `~/.cache/theme/webapps/`; Firefox loads them through Iro's script in its folder, or each web app's profile links them (see `docs/webapps.md`) | Within a second (live); else when the app opens again |
| **Discord (Vesktop)** | `theme/vesktop.py` | Writes `iro.css` into Vesktop's `themes` folder (the Flathub app's, `~/.var/app/dev.vencord.Vesktop/config/vesktop`, and a native install's, `~/.config/vesktop`), when that folder exists or Vesktop is installed (its Flatpak in `~/.local/share/flatpak` or `/var/lib/flatpak`, or `vesktop` on `PATH`), so a Vesktop never started has the theme on its first start. The file, not a link: Vesktop watches the folder, not where a link points. It sets Discord's own color variables, on the classes Discord sets them on (dialogs carry `.theme-darker`), and finds its few elements by the start of their class, since Discord's class names end in a hash that changes. The window is clear and painted with the base at the same opacity as the terminal; dialogs such as Settings are solid, like Files'. `transparent` and `iro.css` in `enabledThemes` are added to Vencord's `settings/settings.json` only while Vesktop is closed (no `SingletonLock`): it keeps its settings in memory and writes them back. `iros uninstall` takes out the file and the entry and leaves `transparent` | Vesktop reloads a changed theme at once; `transparent` is read when it starts |
| **Folder icons** | `theme/folder_icons.py` | The icon theme is Papirus-Dark, whose folders link each size's names to Papirus's blue drawings. One recolored copy of each drawing is kept in `~/.local/share/icons/Papirus-Dark/.iro-folders`, and each size's names there are linked to it; GTK looks there before the system's theme. Copies are marked and links point into that folder; the user's own files are left alone. The 8 to 18 px folders are one color, the text's, and stay. Marked copies from before Papirus, in `icons/Adwaita`, are removed | GTK looks for changed icons at most every 5 seconds, when it has to load one |
| **Shadows** | `components/FrameShadow.qml` | Drawn by the chassis's own window, just under the frame, so it never moves apart from it (niri shrinks the lower layers in the overview and slides them with each workspace) and falls on windows near the frame too; it follows the opening as the hub's bar widens it, and the lock screen draws it under its own frame, already shown on its first frame. The graphics card blurs a dark band where the frame is (`MultiEffect`) and keeps what falls inside the opening. Not `Canvas`: its `shadowBlur` runs on the processor and froze the shell for minutes on a wide screen | Each strength cross-fades into the next, and nothing is drawn once the last has faded |
| **Card shadows** | `components/CardShadow.qml`, `components/Shadow.qml` | The popovers, the hub's card, the launcher, Settings, Power and the toasts cast a shadow at the frame's strength (`Shadow.chosen`, set by `shell.qml` from `frame_shadow`): a `RectangularShadow` beside each card, as it clips what is inside it, falling a little down like the windows'. Off fades them out. The toasts' window has room around them for it, and its mask keeps that room from taking clicks. |
| **Starship** | `zsh/.zshrc` | `export STARSHIP_CONFIG="$HOME/.cache/theme/starship.toml"` | Next shell prompt / new terminal |
| **Fastfetch** | `~/.local/bin/fastfetch` | Wrapper script forces `-c ~/.cache/theme/fastfetch.jsonc` | Real-time ANSI palette re-indexing (instant GPU morphing) |
| **Yazi** | `yazi/.config/yazi/theme.toml` (linked) | Not generated: it uses only terminal color names, which Alacritty's generated colors fill in (`cyan` is the accent, `darkgray` the muted gray, `black` the raised surface). Its icons are Yazi's own without their fixed colors: folders in the accent, the rest the color of their name. `tests/test_hygiene.sh` refuses a hex color there | Alacritty's own reload |
| **Neovim** | `nvim/.local/share/nvim/site` (linked file by file; Neovim isn't installed by Iro) | Not generated: the `iro` color scheme reads `accent` and `background` from `theme.json` and works out every color from the accent (`lua/iro/palette.lua`, in OKLCH; tested by `tests/nvim_palette.lua`). Nobody's config is touched: `:colorscheme iro` picks it, and plain Neovim with no color scheme chosen starts with it (`plugin/iro.lua`). lazy.nvim skips that file, so LazyVim users pick it themselves. Keep those two keys in `theme.json`: without them Neovim quietly keeps its own colors | Watches `~/.cache/theme` while `iro` is the color scheme. `:IroAccent #rrggbb` tries an accent in one window |
| **btop** | `~/.config/btop/btop.conf` (seeded by the installer, not linked: btop rewrites it) | `color_theme = "iro"`; `apply.py` links `~/.config/btop/themes/iro.theme` to `~/.cache/theme/btop.theme`, and leaves a file or link of the user's own there alone. Every graph ramps from a dim accent through the accent to near-white (no yellow or red for heat: it clashed with cold accents). The CPU, temperature and process ramps start three quarters of the way to the accent, since the process list paints idle processes with that start; `proc_gradient` still fades the list to the muted gray towards the bottom | `pkill -USR2 -x btop`: btop reads its config and theme again |

---

## 4. Mathematical Algorithms

### 4.1 Relative Luminance & Contrast Text
When applying an accent color to interactive elements (such as Alacritty cursor text or QuickShell active pills), text on top of that accent must remain readable regardless of whether the user chose a light cyan or a deep purple.

`apply.py` calculates relative luminance:
$$\text{Luminance} = \frac{0.299 \times R + 0.587 \times G + 0.114 \times B}{255}$$
- If $\text{Luminance} > 0.5$: Foreground text is set to `#111111` (dark text for high contrast on bright accents).
- If $\text{Luminance} \le 0.5$: Foreground text is set to `#ffffff` (light text on dark accents).

### 4.2 Border Radius Geometry Modes
The engine supports two distinct aesthetic relationships between tiled windows and the outer container:

1. **Shared Mode (`--radius-mode shared`)**:
   $$R_{\text{container}} = R_{\text{window}}$$
   - Outer container corners and inner window corners share identical curvature.
   - When a window is maximized to container edges, its curve mirrors the surrounding chassis 1:1 with no visual disjunction.
2. **Concentric Mode (`--radius-mode concentric`)**:
   $$R_{\text{container}} = R_{\text{window}} + \text{Padding}$$
   - Outer container curve is mathematically concentric to the inner window curve.
   - Ideal when windows maintain a consistent outer gap from the chassis, creating a nested concentric frame.

### 4.3 Color Steps (`theme/palette.py`)
`--color` decides how much of the accent's color reaches the rest of the desktop. `palette.apply()` turns the base and the chosen accent into the base and accent every generated file uses, so nothing else needs to know about the steps.

- Colors are measured in **HCT**, Material's color space: hue and chroma (colorfulness) from CAM16, tone from L*. A tone looks equally light in any hue, which HSL can't promise, so a base can take on a hue and keep its lightness, and so its contrast.
- **soft** and **rich** move each color of the base toward the accent's hue at its own tone: the surfaces by 3 or 6 of chroma, the text by 1.5 or 3, muted text and borders by 4 or 8. The chroma is *added* to the color's own: grays already have a little (white is hue 209, chroma 2.9), and a small chroma set in its place could turn a color away from the hue. A slate base such as Grayish keeps some of its own cast.
- **rich** also gives the accent a chroma of at least 36 at tone 80, Material's dark primary, so a faint accent becomes as colorful as the rest.
- There is no step for no color: the gray accent (`#e0e0e0`, the first swatch) has no hue, so it tints nothing. A step `none` saved before this was the case is read as the gray accent with `accent`. `theme.json` keeps the accent as chosen in `chosen_accent`, since rich shows a faint one more colorful.
- An accent with almost no chroma (below 4) has no hue to spread, so soft and rich change nothing then.

`components/ThemePalette.qml` repeats this for the previews in Settings; `tests/test_apply.py` and `tests/qml/case_colors.qml` expect the same colors of both.

### 4.3.1 Support Color (`palette.support()`)
A second color beside the accent (`support_color` in `theme.json`; `support` is the mode). Amounts and counts take it, the accent keeps what is chosen or active: the media player, the volume and brightness levels, the notification count and unread marks, btop's memory and network graphs (CPU, temperatures and processes keep the accent), the prompt's git branch (gray when off), the fastfetch banner as a gradient from the accent to it (`palette.gradient()` in HCT, written into the terminal's colors 88-95 in `alacritty.toml`, which `ff-banner --indexes 88-95` paints with, so open terminals recolor it with the theme; all eight are the accent when off), and the previews in Settings and over each wallpaper. Measured in HCT from the accent as shown:

- **off**: the accent again.
- **neighbor**: the accent's hue turned 40°, as colorful and as light.
- **quiet**: the accent's own hue at 45% of its chroma, tone 75 (as Material makes its secondary).
- **wallpaper**: the wallpaper's strongest hue at least 60° from the accent (from `look.measure()`'s slices, at least 0.3 of chroma over the picture), with chroma at least 40 and tone at least 75 so it isn't muddy; quiet when the picture has none. `wallpaper.py --set` re-themes for a new wallpaper in this mode.

A gray accent gives gray in every mode. `ThemePalette.support()` repeats this for the choices in Settings, which show the color each mode gives (for a wallpaper not in the gallery, such as one being tried, Settings asks `wallpaper.py --look PATH`, which measures it once and keeps it); `test_look.py` and `case_colors.qml` expect the same colors of both.

### 4.4 Look From the Wallpaper (`theme/look.py`)
With `auto_look` on (Settings > Colors > Look > Match wallpaper), the base and the color step follow the wallpaper: when it is turned on, when the wallpaper changes, and when its accent is extracted again. Choosing `--base` or `--color` turns it off. `look.suggest()` measures a 96x40 sample:

- **Darkness** is the median tone of the outer 3 pixels, where the desktop's frame meets the picture: below 12 OLED, below 30 Charcoal, else Gray. Gray has a faint cool cast, so with an accent more than 90° of hue away from it a light edge gets Charcoal instead.
- **Color step**: *strength* is the chroma of pixels within 30° of the accent's hue, summed and divided by **all** pixels, so a few colored lights on a black picture count for little; *concentration* is how far the colored pixels' hues agree (the length of their chroma-weighted mean direction, 1 for one hue), so a picture of every hue, which a tinted frame would clash with, isn't tinted. Rich needs concentration 0.8 and strength 6, soft 0.5 and 2.5; otherwise accent, as it is for a gray accent.

The thresholds were tuned by eye on 78 wallpapers; `tests/test_look.py` holds the cases they must keep.

`look.measure()` keeps what doesn't depend on the accent (the edge, the concentration, and the chroma in each 10° slice of hue), and `look.choose()` gives the look for any accent from it. The gallery uses this to show each wallpaper's look before it is picked: `wallpaper.py --prepare` measures each downloaded picture once, in the background, keeps it in `~/.cache/theme/wallpaper-looks.json` (by size and modification time) and adds it to `wallpapers.json` as `look`. Find shows no look for a picture not downloaded. `ThemePalette.choose()` repeats `look.choose()` for Settings; `test_look.py` and `case_wallpaper.qml` expect the same picks of both.

### 4.5 Dominant Wallpaper Accent Extraction Algorithm
When `auto_accent` is active, changing wallpapers triggers automatic palette extraction implemented in [theme/wallpaper.py](../theme/wallpaper.py):

1. **Dependency-Free Raw Pixel Sampling**:
   Instead of pulling heavy Python dependencies (`numpy`, `PIL`, `cv2`), `wallpaper.py` samples a $48 \times 48$ RGB frame directly from video or still wallpapers via `ffmpeg`:
   ```bash
   ffmpeg -y -i <file> -vframes 1 -vf scale=48:48 -f rawvideo -pix_fmt rgb24 pipe:1
   ```
   Cached thumbnails are used when there are any; only a video without one is sampled at one second (`-ss 00:00:01`).

   This takes $<50\text{ms}$ and works identically on `.mp4`, `.webm`, `.png`, and `.webp`.

   Images with almost no color stop here and get the neutral accent `#e0e0e0`: grey has no hue, so the steps below would invent one. An image counts as colorless when the 99th percentile of its pixels' color strength (highest minus lowest RGB channel) is below 24.

2. **Perceptual Hue Clustering & Scoring**:
   - Each pixel is converted from RGB to HSL.
   - Near-black pixels (HSV value below $0.12$) and washed-out whites ($L > 0.95$ with $S < 0.12$) are discarded.
   - Pixels are grouped into 36 hue bins ($10^\circ$ slices).
   - Candidate bins are scored by balancing saturation and log-frequency with a luminance suitability curve that peaks at $L = 0.65$:
     $$\text{Score} = (S_{\text{avg}}^{1.3}) \times \ln(N + 1) \times \max(0.1,\ 1.0 - 1.4 \times |L_{\text{avg}} - 0.65|)$$

3. **Dark-Theme Accent Calibration**:
   Raw dominant colors are often too dark to serve as interactive UI accents on `#111111` or `#1a1b1e` chassis backgrounds. The extracted color is adjusted:
   - Lightness is mapped to the optimal dark-theme UI range: $0.38$ is added when $L_{\text{avg}} < 0.50$, then the result is limited to $[0.62, 0.78]$.
   - Saturation is boosted to ensure punchiness: $0.35$ is added when $S_{\text{avg}} < 0.30$, then the result is limited to $[0.55, 0.95]$.
   - The calibrated HSL is converted back to hex and applied system-wide.

---

## 5. Adding New Applications to the Theme Engine

To wire a new application into the theme engine:
1. Edit [apply.py](../theme/apply.py).
2. Generate the app's configuration file inside `~/.cache/theme/<app>.<ext>`.
3. Configure the app's main dotfile in `~/dotfiles/<app>/...` to import or source the generated cache file.
4. Ensure the git-tracked file remains completely static and never hardcodes runtime-generated values.
