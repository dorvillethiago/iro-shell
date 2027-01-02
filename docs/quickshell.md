# QuickShell Desktop Island

[QuickShell](https://github.com/quickshell-mirror/quickshell) is a lightweight, Qt Quick/QML-based desktop shell for Wayland. In Iro Shell, QuickShell renders a **single desktop island** at the top (or bottom) edge of each monitor that expands on demand into the control center, launcher, wallpapers, power menu, and password prompts.

---

## 1. High-Level Architecture

Each monitor gets one `IslandWindow` (`components/island/IslandWindow.qml`) on `WlrLayer.Top` with `exclusionMode: ExclusionMode.Ignore`:
- **At rest:** shows the time and short date beside a ring that maps the workspaces and says when something wants you, on a laptop the battery, and, while music plays, a reactive beat line between the ring and the time. Only the island's bubble receives pointer input (`Region` mask on `mainShape.body`), so clicks everywhere else pass through to Niri windows with zero latency.
- **Moments & hover:** incoming levels, notifications, tracks, or Caps Lock pop out briefly (`MomentView`); hovering shows `HoverCard` (time, coming days, and what plays or the app in front). Both grow over windows without moving them.
- **Opened views:** clicking opens the tabbed `ControlPanel` (themes, wallpapers, music, control center, inbox & tray); shortcuts open `LauncherView`, `PowerView`, or `PasswordView` inside the same morphing bubble, with full-screen input masking so a click beside it closes it.

---

## 2. The Spacers Discovery: Struts vs Layer-Shell Exclusive Zones

> [!IMPORTANT]
> **Why Niri struts were replaced with QuickShell Spacers.**

### The Problem with Niri Struts:
Previously, inner boundaries were reserved using Niri's `layout.struts` in `config.kdl`. This caused off-screen window columns to peek into view at the edge of the strut and conflicted with `maximize-column-to-edges`.

### The Solution: Transparent Layer-Shell Spacers
`components/Spacers.qml` creates transparent `PanelWindow` spacers on `WlrLayer.Bottom` (`frame-spacer`) for the top and bottom edges, reading each screen's `IslandWindow.insets` (`restReach` on the island's active edge, `0` on the opposite edge). The island window itself sets `exclusionMode: ExclusionMode.Ignore`.

**Result:**
- Niri respects standard `wlr-layer-shell` exclusive zones so tiled and maximized windows stay clear of the resting island.
- Moments, hover cards, and opened panels grow over windows without shifting them.

---

## 3. Critical QML Implementation Gotchas

### 3.1 Unsupported `ShapePath` Properties
QuickShell's bundled Qt Quick Shapes version does **not** expose `strokeLineJoin` or `strokeLineCap`. Assigning them crashes QuickShell with `Cannot assign to non-existent property`. Do not declare them in `ShapePath`.

### 3.2 Hot Reloading & `FileView`
- `themeFile` (`~/.cache/theme/theme.json`) and `stateFile` (`~/.cache/theme/state.json`) use `watchChanges: true` and `blockLoading: true`.
- `this.reload()` only reloads a `FileView` buffer; `Quickshell.reload()` triggers a complete shell reload.

### 3.3 Triggering External Commands via `Process`
Do not use `Qt.openUrlExternally()` for system actions. Use QuickShell's `Process` component (or `Quickshell.execDetached`).

### 3.4 Niri Workspace State
Components don't open their own event stream or call the compositor. They read `components/Compositor.qml`, and a file per compositor is behind it: `components/Niri.qml` reads `niri msg --json event-stream` once for the whole shell (see §5.1).

---

## 4. Modular Component Architecture

`shell.qml` wires IPC handlers, theme/state watchers, `SettingsApp`, and per-screen `Variants` (`Spacers`, `DimOverlay`, `Backdrop`, `IslandWindow`). Reusable QML components are registered via `components/qmldir`, `components/island/qmldir`, and `components/pages/qmldir`:

```text
quickshell/.config/quickshell/
├── shell.qml               # Top-level shell root, IPC handlers, per-screen Variants
├── settings.qml            # Standalone Settings process (started on demand by SettingsApp)
├── lock.qml                # Standalone lock screen process (started by scripts/lock.sh)
├── components/             # Shared UI & subsystem components
│   ├── qmldir              # QML module export definitions
│   ├── island/             # IslandWindow, IslandState, IslandShape, RestView, MomentView,
│   │                       #   HoverCard, ControlPanel, LauncherView, ClipboardView, PowerView, PasswordView,
│   │                       #   WallpaperStrip, ThemeStrip, FadeText, IslandDots, Stagger,
│   │                       #   HoverSide, DayStrip, MediaButtons
│   ├── pages/              # Panel detail & tab pages: SoundPage, BrightnessPage, NetworkPage,
│   │                       #   BluetoothPage, MediaCenter, InboxPage, TrayMenu; shared cards,
│   │                       #   rows, pills, LevelPill, RoundedPicture, KeyRing, SwapText, SwapFade,
│   │                       #   PassingCover, PageHost
│   ├── Spacers.qml         # Top/bottom transparent layer-shell exclusive zones
│   ├── Backdrop.qml        # Blurred wallpaper backdrop for Niri overview
│   ├── KeyGuide.qml        # The main shortcuts on the wallpaper, until turned off in General
│   ├── CardShadow.qml      # Floating card shadow
│   ├── Shadow.qml          # Singleton: shadow strength tokens
│   ├── KittyCursor.qml     # The terminal's cursor: solid on a laptop's battery
│   ├── Caret.qml           # A text field's cursor that fades instead of blinking (the launcher's)
│   ├── AppIconTile.qml     # Launcher icon tile (desaturated until selected)
│   ├── Clipboard.qml       # Singleton: what was copied, kept by scripts/clipboard.py
│   ├── LauncherModel.qml   # Apps, Settings entries, search, and launching
│   ├── Moments.qml         # Singleton: transient events (volume, brightness, notification, track, Caps Lock)
│   ├── MediaState.qml      # Singleton: active MPRIS player, track metadata, trackChanged
│   ├── AudioState.qml      # Singleton: default sink volume/mute, levelChanged, actions
│   ├── AudioSpectrum.qml   # Singleton: PipeWire audio analyzer (runs only while sound plays)
│   ├── Sounds.qml          # Singleton: plays Iro's sounds (sounds/), unless turned off; the lock uses it too
│   ├── SoundMoments.qml    # What Iro makes a sound for
│   ├── MicMonitor.qml      # Singleton: plays the microphone on the current output
│   ├── BatteryState.qml    # Singleton: UPower laptop battery state
│   ├── BluetoothState.qml  # Singleton: adapter, devices, and pairing helper
│   ├── NetworkState.qml    # Singleton: wired devices, Wi-Fi, and networks
│   ├── BrightnessState.qml # Singleton: every screen's hardware brightness / dim level
│   ├── DimOverlay.qml      # Darkens a screen without hardware brightness
│   ├── Notifications.qml   # Singleton: D-Bus NotificationServer daemon & state
│   ├── Passwords.qml       # Singleton: PolkitAgent + sudo askpass queue, one prompt at a time
│   ├── Niri.qml            # Singleton: niri's workspaces and windows' apps (one event stream)
│   ├── UserSettings.qml    # Singleton: choices kept by settings/settings.py
│   ├── SystemServices.qml  # Singleton: swayidle and wlsunset, run by Service.qml
│   ├── WallpaperLibrary.qml # Downloaded wallpapers, active wallpaper, and switching
│   ├── WallpaperCollections.qml # The collections and which one rotates
│   ├── WallpaperRotation.qml # Changes the wallpaper by itself
│   ├── WallpaperSharing.qml # Asks for the copying between computers
│   ├── WallpaperFade.qml   # Singleton: fade between wallpapers over swaybg
│   ├── SettingsApp.qml     # In the shell: manages standby/on-demand settings.qml process
│   ├── SettingsDialog.qml  # Floating 600x500 card Settings dialog
│   ├── SettingsTabs.qml    # Singleton: Settings pages metadata for sidebar and launcher
│   ├── settings/           # SettingsSidebar, SettingsHeader, Label, Slider, Toggle, ScrollPill, ScrollFade, ...
│   ├── ThemesPage.qml      # Settings > Themes (17 curated palettes and Chameleon, wallpaper tint toggle, folder icons)
│   ├── AppearancePage.qml  # Settings > Appearance
│   ├── IslandPage.qml      # Settings > Island (edge, shape, moments)
│   ├── WallpaperPage.qml   # Settings > Wallpaper (+ components/wallpaper/)
│   ├── WebAppsPage.qml     # Settings > Web Apps (+ CreateWebAppDialog, components/webapps/)
│   ├── AppImagesPage.qml   # Settings > AppImages, over the appimage command (+ components/appimages/)
│   ├── DisplayPage.qml     # Settings > Display (+ components/display/)
│   ├── InputPage.qml       # Settings > Input (+ components/input/)
│   ├── WindowsPage.qml     # Settings > Windows (+ components/windows/)
│   ├── DefaultAppsPage.qml # Settings > Default Apps
│   ├── GeneralPage.qml     # Settings > General (+ components/general/)
│   ├── lock/               # Lock screen components (LockIsland, LockScene, LockCover, PasswordField, ...)
│   ├── Motion.qml          # Singleton: centralized motion tokens & animation physics
│   ├── Type.qml            # Singleton: typography families, weights, and scale
│   └── Defaults.qml        # Singleton: hard-coded fallback and fixed colors (see 4.0)
├── sounds/                 # Iro's sounds, one file each
└── scripts/
    ├── default-apps.py     # Which app opens what: Settings > Default Apps and shortcuts
    ├── pick-file.py        # The desktop's file picker (portal), for Settings > AppImages; Settings closes meanwhile
    ├── askpass.py          # sudo's askpass: asks for the password in the island's prompt
    ├── bluetooth-agent.py  # Answers BlueZ's pairing questions for BluetoothPage
    ├── clipboard.py        # The clipboard's history: keeps, lists, copies again, pins, removes
    ├── brightness.py       # Hardware brightness via brightnessctl / ddcutil
    ├── lock.sh             # Launches lock.qml with swaylock fallback
    └── audio-spectrum.py   # Low-overhead PipeWire monitor GStreamer pipeline
```

### 4.0 Colors
Don't write hex colors in components. Live theme colors come from `themeData` (`~/.cache/theme/theme.json`), with fallbacks from the `Defaults` singleton; fixed colors are named there too:
```qml
color: themeData.accent ?? Defaults.accent   // themed
color: themeData.accent_text ?? Defaults.accentText   // readable ink on accent fill
```
`ThemesPage.qml` reads the 17 curated themes and Chameleon (its colors as last made, from `~/.cache/theme/chameleon.json`) directly from `theme/colors.json` (single source of truth; no duplicated palette table in QML). `appearance/FolderPreview.qml` repeats the folder icon blend recipe from `theme/folder_icons.py` for live previews.

### Fonts
`Type` names three families: `sans` for words (titles, labels, names, messages), `mono` for values, keys, counts, the clock and technical text, and `glyphs` for icons, which has to be a Nerd Font. `sans` is Geist (from the variable-font package; the static one renders too heavy), the others JetBrainsMono Nerd Font; changing one there changes it everywhere. Emphasis in `sans` text is `font.weight: Type.strong`, not `font.bold`, which is too heavy in Geist. A running `qs` doesn't see a newly installed font, so restart it after installing one. Text uses `font.family: Type.sans` and so on; Settings parts take `face: "mono"` instead. Never mix an icon and words in one `Text`. `tests/qml_fonts.py`, run by `tests/test_hygiene.sh`, rejects any other family, a text without one, and full bold in `sans` text.

### Settings pages
Text in Settings uses the roles in the `Type` singleton (`title`, `heading`, `body`, `caption`, `badge`) through `settings/Label.qml`. Build pages from `SettingsSection`, `OptionButton`, `SettingsButton`, `ChoiceSection`, `Toggle`, `Field`, `Slider`, `Unfold`, `ResetFooter`, and `Badge`. `tests/test_hygiene.sh` rejects raw font sizes in settings files. Only things such as a monitor or an app get a card; sections are separated by space. Pages leave a 12px gutter on the right; `ScrollPill` goes there, never over content. A destructive action asks first, in place, with Cancel where the pointer already is. Each tab's `about` text is the line under the title, replaced by the page's status or error.

### Scroll markers
Every list that scrolls in Settings shows `settings/ScrollPill.qml` beside it in the right gutter. (The pages in `components/pages` only fade their edges.) It shows only while the list can scroll, widens under the pointer, and can be dragged to the same ends as the wheel (`topMargin` and `bottomMargin` included). A list inside an `Unfold` needs `clipOpen: false`, or the marker beside it is cut off.
The same lists fade their edges with `settings/ScrollFade.qml`, enabled only while the list can scroll (`layer.enabled: visibleArea.heightRatio < 1.0`). `MultiEffect` gives a soft mask only with `maskThresholdMin: 0.5` and `maskSpreadAtMin: 1.0`. Every file with a `ScrollPill` needs a `ScrollFade` too (`tests/test_hygiene.sh`).

### Input, Windows, Island and General settings
`InputPage.qml`, `WindowsPage.qml`, `IslandPage.qml` and `GeneralPage.qml` apply every change at once through `UserSettings`, which runs `settings/settings.py`. The script keeps the choices that differ from the defaults in `~/.config/dotfiles/settings.json` and generates `~/.config/dotfiles/niri.kdl` from them, which `config.kdl` includes just before `local.kdl`, so anything written by hand in `local.kdl` wins. Nothing is saved unless `niri validate` accepts it. Three things to know before changing it:
- niri replaces `mouse` and `touchpad` sections instead of merging them, so each is written whole or not at all.
- niri uses the system's keyboard layout only while its `xkb` section is empty. Anything written there has to come with the layout, or the keyboard becomes a US one.
- `niri validate` accepts layouts that don't exist, so the script checks them against xkb's own list.

The defaults in the script repeat what `config.kdl` sets; `tests/test_settings.py` fails if they differ.

General also turns on two programs, which `SystemServices.qml` runs while they are wanted: `swayidle` locks the screen and turns it off, `wlsunset` is the night light. By default the screen locks after 5 minutes and turns off after 10, and the night light is off. `Service.qml` starts a program again when its arguments change or when it ends by itself, and `setpriv --pdeathsig` ends it with the shell. The lock isn't ended that way: a shell that crashes must not unlock the screen.

### Display modes
The Display page offers the modes the monitor reports. A new one goes through `display try`, which applies it live, prints `{"confirm": 15}` and saves only when it reads `keep`. Anything else puts mode, scale and positions back. `display apply` doesn't ask.

### Default apps
`DefaultAppsPage.qml` shows what `scripts/default-apps.py list` reports and runs `set` for a choice; nothing is stored by the shell. The script asks GLib, writes `~/.config/mimeapps.list`, and handles `xdg-terminals.list` for terminals. Super+B, Super+E and Super+Return run `default-apps.py open` (Super+Return falls back to kitty whenever the script fails).

### Lock screen
`scripts/lock.sh` (Super+Alt+L and auto-lock) locks the screen and returns once it is locked. It runs `lock.qml` as a process of its own, which uses the compositor's session lock and checks the password with PAM through swaylock's PAM file. Rules to keep:
- Only a correct password may make it end with status 42. After any other ending, `lock.sh` starts swaylock; the compositor shows nothing of the desktop in between.
- Anyone can see and click it: notifications show as app names and counts, nothing is fetched from the network, and there are no power actions.
- It is the island (`LockIsland.qml`) over the wallpaper as the desktop shows it. The desktop's island goes with the windows, and the lock's comes in whole from the same edge, holding the time over the hover card's `DayStrip`, what plays and who sent notifications (`LockFace.qml`), or the password (`LockTyping.qml`). Unlocked, it leaves as it is into its edge, and the desktop comes back with its own. The two never turn into each other: going home to rest first was tried, and felt like a step too many.
- The wallpaper is `~/.cache/theme/shown-wallpaper`, a link `wallpaper.py` keeps to the picture on the desktop, tinted or not; `theme.json` names only the original, which is used when the link can't be read.
- `LockCover.qml` fades in before locking and out after unlocking; `LockSteps.qml` decides when to lock with timers, never by waiting for an animation. Auto-lock fades too; only locking before sleep uses `lock.sh --now`.
- It doesn't reload while locked, and doesn't depend on the running shell.
- Try every change against a real compositor with a real password before using it.

If it ever hangs, `pkill -9 -f lock.qml` from a text console (Ctrl+Alt+F3) hands over to swaylock.

### Asking for the password (polkit and sudo)
Every password the session asks for goes through `Passwords.qml`, one at a time: polkit's (through QuickShell's `PolkitAgent`, owned directly by `Passwords.qml`) and sudo's (`scripts/askpass.py`). polkit's come first; sudo's wait their turn. The island opens onto `PasswordView` on the screen where it is asked, using the shared typing object (`Passwords.typing`) and the lock screen's `PasswordField`.
- polkit queues requests and shows one at a time. A wrong password starts a new attempt and the field shakes and says so.
- The password is sent once and dropped at once; typing goes to a hidden `TextInput` with `NoEcho`.
- Tests turn the system bus off, so the agent never registers there; `case_polkit` hands `Passwords` a stand-in `flow`.
- `pkexec` refuses to run when `$SHELL` isn't listed in `/etc/shells`.
- sudo asks through `scripts/askpass.py` over a socket in `$XDG_RUNTIME_DIR/iro-askpass` and `qs ipc call passwords ask SOCKET COMMAND RETRY`. The password never goes through a command line or a file. When the shell isn't running or doesn't connect within 5 seconds, the helper falls back to asking in the terminal.

### List delegates
Every file with a delegate (`Repeater`, `delegate:`, `Variants`) starts with `pragma ComponentBehavior: Bound`; without it `qmllint` doesn't check references to outer ids inside the delegate. Under that pragma a delegate only gets list data it declares (`required property var modelData`, `required property int index`). `tests/test_hygiene.sh` checks the pragma is there.

### Splitting a page into sections
`DisplayPage.qml`, `WallpaperPage.qml`, `CreateWebAppDialog.qml` and `SettingsDialog.qml` keep the state and actions; each file in `components/display/`, `components/wallpaper/`, `components/webappdialog/` and `components/settings/` is the layout of one section and gets its owner as a typed property. Refer to it as `section.page.…` so `qmllint` checks member names.

### Listening to the microphone
"Listen" on the island's sound page (`SoundPage`) runs `pw-loopback`, with its own volume that folds in and out with it. It is always off when the shell starts, and nothing about it is saved. `MicMonitor.qml` starts it under `setpriv --pdeathsig` and passes the first volume (30%) as a stream property.

### Sound effects
`SoundMoments.qml` decides what makes a sound, `Sounds.qml` plays it (`sounds/NAME.flac`, with `pw-play`), and General turns them all off (`sound_effects`). A sound is for what you might miss or can't see well: notifications, the volume, a low battery, the charger, unlocking. What you do all day (menus, the launcher, typing, workspaces) stays silent. Rules to keep:
- Notifications are silent with Do Not Disturb, when their app marks them unimportant or makes its own sound (`suppress-sound`), and when a reload brings them back. Several at once sound once.
- The volume ticks only while nothing else plays; a held key or a drag ticks at its start and its end.
- The battery's values arrive one by one and are unknown for a moment after sleep: they are read once settled.
- Its stream is called `iro-sound`, which `AudioSpectrum.heard` leaves out, or the visualizer would start for it.
- The lock plays its own from `lock.qml`, only once the screen is unlocked, and doesn't wait for it. `Sounds.qml` is loaded there too, so it must not touch the shell's services.

### Volume above 100%
"Allow above 100%" on `SoundPage` raises the slider limit to 150% (`UserSettings.boostLimit`), with a mark at 100%, saved as `volume_boost`. Turning it off brings a louder volume back to 100%.

### Bluetooth
`BluetoothPage` shows connected devices first, with their battery. `BluetoothState.qml` holds all state on top of `Quickshell.Bluetooth`. It looks for new devices only after "Add a device", for a minute at most, and stops when closed. `scripts/bluetooth-agent.py` registers as BlueZ's default agent while open with Bluetooth on (JSON lines, `setpriv --pdeathsig`). Device names come from strangers: show them as `Text.PlainText`. On a computer without an adapter, `BluetoothState` checks `/sys/class/bluetooth/hci*` first.

### Internet
`NetworkPage` has a card for Wi-Fi and one for the cable, each only on a computer with that hardware. `NetworkState.qml` holds all state on top of `Quickshell.Networking`. Wi-Fi is scanned only while open. A new network's profile is forgotten on failed first attempt; a previously saved network never is. Network names are shown as `Text.PlainText`.

### Brightness
`scripts/brightness.py` handles built-in panels (`brightnessctl`) and monitors (`ddcutil`). Other screens get `DimOverlay` and their slider says "Dims the picture". `BrightnessState.qml` sends one DDC change at a time and keeps only the latest per screen. Lowest value is 5% (20% when dimming).

### Battery
`BatteryState.qml` reads `UPower.displayDevice` (only `isLaptopBattery`), bound from startup so it initializes immediately. On a laptop, the island's resting ring shows the battery instead of the hour's minutes (plain on battery, urgent at 15% and under, breathing accent on the charger), and `HoverCard` shows `BatteryState.glyph` and percentage.

### Settings in the launcher & Launcher icons
Settings and its pages are launcher results while something is typed (`SettingsTabs.qml`). The icon theme is Papirus-Dark (`QT_QPA_PLATFORMTHEME=gnome`). `components/AppIconTile.qml` draws each icon desaturated in gray until selected, when it fades to color and its tile takes the accent. A web app's file icon yields to a matching theme icon if one exists.

### The Island (`components/island/`)
One island at the top or bottom edge of each screen, configured under **Settings > Island** (`IslandPage.qml`, keys `island_edge`, `island_shape`, `island_moment_*`):
- `IslandState.qml` decides what it shows (`view`: `rest`, `moment`, `hover`, `panel`, `launcher`, `clipboard`, `power`, `password`).
- `IslandShape.qml` draws the morphing bubble (a notch flush with the edge, or floating; moments and opened views always float). Coming home to rest has one motion of its own (`goHome`, `Motion.curveHome`): what it held fades first, then the bubble shrinks and joins the edge together, a few pixels too far, and settles as the time comes in. Opening, and taking another tab's size, is `goOpen` (`Motion.curveOpen`): at once, the same few pixels too far. Each view centres itself in a full-width holder so content never jitters sideways while the card morphs.
- `RestView`: at rest, the time (Geist strong) and short date, always, after the ring (`IslandMap`); on a laptop its battery at the end (`BatteryIcon`). While music plays, the ring and the time make room for its beat line between them (`Canvas` stroked with a gradient over a 0.7 s history driven by `AudioSpectrum` bass/mids/snare): beats come out of the ring and fade before the time. The room and the island open with one curve (`room`, `IslandShape.resize`); closing, the line fades first. Which song it is, the track moment and the hover card say.
- `IslandMap`: the ring at rest, an arc for each of this screen's workspaces, the first on the left and round over the top to the last on the right, yours in the accent (niri's empty one at the end isn't counted unless you are on it). Yours keeps its length and the others shrink to dots; from nine on they join into one ring. A dot in the middle says that something wants you, and the arc it comes from lights up; from another screen, or nowhere known, only the dot. It is redrawn only when something changes.
- `Calls` (singleton): what wants you, each notification since the inbox was last open, matched to its app's windows by app id, desktop entry or name (a web app's by the site its browser names in the text). Not for the app in front, low or transient ones, or with Do Not Disturb. A call ends when the inbox opens, the notification closes, its app comes to the front or its workspace is visited. niri's urgent mark counts too.
- `MomentView`: from `Moments` — volume, brightness, notification, track (cover tinted with the theme's accent via `RoundedPicture.tint`), or Caps Lock. A track changed with the island's own buttons isn't announced (`MediaState.askedAt`): the card already shows it. A notification stays while the pointer is on it, and at least 1.5 s after it leaves (`IslandState.hoverGrace`); a thin line under it shows the time left (`timeLeft`) and hides while hovered.
- `HoverCard`: large time (on laptops the battery beside it) over today and the six days after it (`DayStrip`). On the right, one `HoverSide`: with a song, playing or paused, its title, artist, cover and buttons (`MediaButtons`, the control panel's too); without one, the app in front on this screen (`Niri.apps`, named by `LauncherModel.appOf`), its workspace and the dots (`IslandDots`). One side fades out before the other comes, and the app's icon changes with `SwapFade`. Another track passes (`PassingCover`): old and new cover move together, the next from below and the one before from above (`MediaState.back`), and the words go the same way. In the media center the covers pass sideways and the words drop in. Seeking is in the media center.
- `ControlPanel`: wheel/trackpad and keyboard navigable tabs (`theme`, `wallpaper`, `media`, `panel`, `inbox`):
  - Control center (`panel`): Wi-Fi/Ethernet, Bluetooth, Do Not Disturb, Night Light, brightness and sound levels, Settings, and Power. Details open in place (`SoundPage`, `BrightnessPage`, `NetworkPage`, `BluetoothPage`).
  - Themes (`ThemeStrip`), Wallpapers (`WallpaperStrip` over `WallpaperLibrary`; the last card, Find New, opens Settings on `wallpaper/find`), Music (`MediaCenter`), Inbox (`InboxPage` with notifications, Clear All, DND, and `SystemTray` apps + inline `TrayMenu`).
  - **Keys:** Ctrl+Tab / Left / Right cycle tabs; Up / Down show `KeyRing` and step through controls; Space / Enter act; Down from the last control dismisses the ring, so Left / Right cycle tabs again (a held key stops at the last); Escape dismisses the ring, then detail page, then panel.
- `LauncherView`: searchable app list over `LauncherModel` with debounced search. `google/` or `g/` before the words searches Google instead, in the default browser (`xdg-open`), and `youtube/` or `yt/` searches YouTube (`LauncherModel.sites`, their marks in `icons/`). Nothing is sent before Enter or a click. One card glides from row to row (`at`), rows open and close as it passes, and the list scrolls with it; from the last app round to the first it fades instead.
- `ClipboardView`: what was copied (Mod+V, `clipboard`): a search, the list with the pinned first, and the whole of the chosen one. Enter, or a click on the chosen one, puts it on the clipboard again and closes; it isn't typed into the app, since apps paste with different keys. Ctrl+P pins, Delete removes (with the cursor at the end of the search), Clear takes what isn't pinned. `Clipboard` runs `wl-paste --watch scripts/clipboard.py store`, and every run prints the whole history.
  - **Private:** the history is in `$XDG_RUNTIME_DIR/iro-clipboard`, in memory, and is gone after logging out; only the pinned are on disk (`~/.local/state/iro/clipboard`). What a password manager marks (`x-kde-passwordManagerHint`) is never kept, but one that doesn't mark its passwords can't be told apart. Removing what is on the clipboard now clears that too.
  - **Limits:** 50 besides the pinned, 64 MiB together; a text up to 1 MiB, a picture up to 32 MiB.
- `PowerView`: Lock, Log out, Restart, Shut down. Owns its choices and commands directly; destructive actions require a second confirmation click (ignoring double-clicks).
- `PasswordView`: polkit and sudo prompts (`Passwords.qml`). Blocks other views until answered or cancelled; holds notifications briefly after a sudo answer in case of retry.

A click opens the panel; Mod+S (`hub`) toggles the control center, Mod+Shift+W (`wallpapers`) toggles the wallpaper tab, launcher/clipboard/power/audio/network/bluetooth/brightness/notifications IPC targets open their corresponding view or panel page directly in the focused screen's island. Windows keep clear of `restReach` via `Spacers.qml`. While Settings is open on a screen, the island fades away (`away`) and Settings opens as a floating card in its place (`settingsArea`). Closing, the island is the same empty card under it at once (`takeOver`), Settings fades off it, and it goes home as from the panel. When a window goes full screen, the island slides into its edge and fades while the window grows (`tuck`), and springs back out as it shrinks, a few pixels too far first (`Motion.overshootReturn`); niri alone would keep it over the video until the window settled, then cut.

### Shell surface styling
The island, the lock's island and Settings are one material: the theme's `background` (on dark themes the shell cap keeps it near black) lit from above, with a rim that catches the light, over `CardShadow`. `Lit.qml` works the colours out from the theme and holds the one `strength` for all of it; it weakens the light in a theme whose small text would drop under 4.5:1. `LitCard.qml` paints it for all of them. The lock's island is lit the same way.

- **Where it comes from:** above. Joined to the screen's edge (a notch at rest or on hover) from its free edge instead, since the other belongs to the screen.
- **What lies on it is a film** (`Lit.film`, `filmHover`, `filmEdge`, `tile`), so the light goes on through it. What floats over other things (menus, names, previews) stays solid.
- **A film covers nothing.** Cards that slide under each other need the island's own colour behind them while they do (`IslandShape.behind`, the inbox).
- **It fades as one** (`layer.enabled` while its opacity is between 0 and 1): layer by layer, the rim shines through the face.

### 4.1 Audio Visualizer Architecture
1. **GStreamer Spectrum Streamer (`scripts/audio-spectrum.py`)**: streams PipeWire `@DEFAULT_MONITOR@` bass/mids/snare energy for the island's beat line; prints nothing during silence.
2. **One analyzer (`components/AudioSpectrum.qml`)**: singleton that runs `audio-spectrum.py` only while a stream actively plays into the default sink.

### 4.2 Motion Design System (`Motion.qml`)
Animations are standardized through the `Motion` singleton (`durInstant`, `durFast`, `durNormal`, `durSlow`, `durWallpaper`, `durShellFade`, `settingsPagesOut`, `durLeave`, `durHome`, `durOpen`, `durRide`, `durFold`, `easeSpring`, `easeStandard`, `easeExit`). niri's window animations are configured under Appearance > Window animation (`theme/niri_animations.py`).

What opens in the island arrives part by part, each page in its own way, from one `Arrival` per page: a single clock from which every part reads how far in it is (`arrival.at(start, duration)`). A page leaves as a whole. From the hover card, the panel's time goes on from the card's (`ControlPanel.ride`), and the header keeps to the island's edge while it changes size, which matters on the bottom edge. A detail of the control center (`shownPage`) changes as the tabs do: one goes, then the other comes; its cards read their turn from `PageHost.arrive`. Settings changes pages the same way, its sections by `PageClock`.

Lists that lose or gain rows while open (the inbox, the launcher's search) keep the rows that stay, through a `ScriptModel`. Two things to know about Qt's `ListView` there: a change of its own height cuts short the rows on their way out, so it has a fixed height inside a frame that folds, and the island follows that frame (`IslandShape.follows`); and now and then it forgets a removed row, so each one fades itself instead of trusting the `remove` transition.

### 4.3 Standalone Floating Settings (`SettingsDialog.qml` & `SettingsApp.qml`)
**Settings is its own process.** `settings.qml` runs the dialog and exits once shown and closed, keeping the shell's memory footprint lean. `SettingsApp.qml` keeps one hidden standby process waiting (`IRO_SETTINGS_STANDBY=1`, under `setpriv --pdeathsig`) and talks to it over `$XDG_RUNTIME_DIR/iro-settings.sock` (falling back to `qs ipc -p settings.qml call settings ...` if not listening yet). A hidden standby that crashes three times in a row is not restarted automatically.

**Pages are built lazily.** Each tab in `SettingsDialog.qml` sits in a `Loader` (active tab built immediately; others warmed asynchronously after open). Cross-process shell actions go over `qs ipc` (`wallpaper change`, `wallpaper rotation`, `wallpaper share`, `services error`, `dimming raise`).

**Floating card.** `SettingsDialog.qml` is always a `600 × 500` floating card (`CardShadow`) positioned at the active screen's `IslandWindow.settingsArea` (passed via `IRO_SETTINGS_AREAS` and updated live via `area` messages). Navigation uses a 72 px icon rail (`SettingsSidebar.qml`) with hover tooltips; the card drops in slightly and fades without dimming the desktop (`mask` restricts input to the card, expanding to `fullInput` only for the full-screen wallpaper preview or web-app dialog). It reports `["opening"]` and `["closing"]` on its socket so the island coordinates its fade-away and return.

**Keys.** While open, Settings takes the keyboard whole (`WlrKeyboardFocus.Exclusive`), so Escape always closes it (what lies over it first: a preview, a menu, the web app dialog). `OnDemand` lost that: niri takes the focus away when a window is clicked, opens or is moved to by a shortcut, and gives it back only for a click on the card. So nothing else can be typed in while Settings is out; when the island opens something on its screen (the launcher, a password) `IslandWindow` closes Settings.
`settings/KeyNav.qml` moves a ring (`KeyStop`) through the page: without one Up and Down change page, Right, Tab or Enter go in; then the arrows and Tab move it, Enter or Space press, Left and Right change a slider, and Left past the first column goes back to the pages. Ctrl+Tab changes page from anywhere. It finds the controls itself: a `MouseArea` with `Qt.PointingHandCursor`, or a `TextInput`. So give whatever can be clicked that cursor, and nothing else, and a `radius` if it is rounded but no `Rectangle`, for the ring; its `clicked` is called without a mouse event.

### 4.4 Wallpaper Layer Architecture (`theme/wallpaper.py` & `WallpaperPage.qml`)
- **Backend (`theme/wallpaper.py`)**: discovers images/videos in `~/Wallpapers`, extracts still frames and thumbnails into `~/.cache/theme/wallpapers/`, recolors displayable wallpapers to the active curated theme with a color grade (`theme/grade.py`) when `theme_wallpaper` is enabled (cached per wallpaper + theme), manages `swaybg` via `niri msg action spawn` (`$XDG_RUNTIME_DIR/iro-wallpaper.pid`), generates `wallpaper_blur.jpg`, points `shown-wallpaper` at the picture on the desktop (the lock screen's), and writes runtime state to `~/.cache/theme/state.json`.
- **Fade (`WallpaperFade.qml`)**: opens a background-layer cover with the new picture, fades it in over `Motion.durWallpaper`, spawns `swaybg` with the same picture, then removes the cover.
- **Backdrop (`Backdrop.qml`)**: double-buffered blurred overview backdrop (`place-within-backdrop`) so reloads never flash blank.
- **Gallery (`WallpaperPage.qml` & `WallpaperLibrary.qml`)**: tabs for Downloaded, Find (Wallhaven via `theme/wallhaven.py`, Bing Picture of the Day via `theme/bing.py`), Seen, and Collections; supports Try, Download, full-screen preview, and persisting search/scroll state across closes (`~/.cache/theme/wallpaper-page.json`).
- **Collections (`WallpaperCollections.qml`)**: names with the pictures in them, by file name, in `~/.config/dotfiles/wallpaper-collections.json`, read and written by Settings and by the island. Without that file, the stars of before (`wallpaper-favorites.json`, only read) are the first one. The folder on a card opens `CollectionMenu`; the island's `WallpaperStrip` starts at the collections, and with none it is the pictures alone. A file that is gone is not shown, but stays listed.
- **Changing by itself (`WallpaperRotation.qml`, in the shell)**: to another picture of the collection that `rotates` (`""` is all of them), every hour, day or week (`wallpaper_every`). A day starts at 5 in the morning. Each picture comes once before any comes again (`~/.cache/theme/wallpaper-rotation.json`). It waits while a window is full screen, and while the screen is locked: niri starts nothing then, so `swaybg` couldn't change. It looks for `lock.sh`'s own `$XDG_RUNTIME_DIR/iro-lock.ready`, and only when a change is due; the lock knows nothing of it, and has to stay that way.
- **Shared between computers (`theme/shared.py`, `WallpaperSharing.qml`, `ShareCard.qml`)**: pictures and collections are copied both ways between here and `Iro` in a folder the user chose (`wallpaper_folder`), which something else carries along. The desktop never reads from there: a drive can be slow, hang or be gone. Rules to keep:
  - Only choosing a folder makes `Iro`. Without it a sync does nothing: where a drive isn't mounted there is an empty folder, and a file in it can keep the drive from mounting.
  - No picture is replaced, and only the trash button deletes: `shared.py trash` leaves a note in `Iro/trashed.json`, and every other computer puts its own copy (same name and size) in its own trash, except the wallpaper in use. A file that is only missing never counts. A computer that joins ignores the notes from before.
  `~/.config/dotfiles/wallpaper-folder.json` keeps how both were after the last sync: that tells a picture trashed here from one that is new there. A missing file or folder never counts as everything deleted.
  - Which collection rotates is each computer's own.
  - `settings.py` only checks how `wallpaper_folder` is written: looking at it would make every reader of the settings wait for a drive that hangs.
  - A drive doesn't say when another computer changed it. So it is looked at after login, when the wallpapers are opened and after a change here, not all the time.

---

## 5. Niri State & Notifications

### 5.1 The Compositor (`components/Compositor.qml`, `components/Niri.qml`)
`Compositor` is all the shell knows of the compositor: `workspaces`, `workspacesOn(screen)`, `apps`, `places`, `focusedWorkspace`, `focusedWindow`, `focusedScreen()`, `fullscreenOn(screen)`, `visit(workspace)`, and the commands `logout`, `screensOff` and `screensOn`. Its comments say what each one promises. Nothing else may name a compositor; `tests/test_hygiene.sh` checks it. A backend provides the same things, with the workspaces as `spaces`. The scripts have `lib/compositor.py` in the same way.

`Niri` is niri's backend: a singleton reading one `niri msg --json event-stream` for the whole shell and mirroring `workspaces` by id (niri's own objects), and in `apps` each window's app id and in `sizes` its tile's size (always reassigned, never mutated in place). Reconnects after 1 s if the stream ends. `fullscreenOn(screen)`: niri has no full-screen flag in its IPC, so a window in front whose tile is as big as the screen counts, except in the overview; the size arrives as the window starts to grow.

### 5.2 Notification Daemon (`components/Notifications.qml`)
- Registers `org.freedesktop.Notifications` (Desktop Notifications Spec v1.2).
- Tracks persistent notifications (`trackedNotifications`) and Do Not Disturb (`PersistentProperties`).
- Surfaces notifications in two places inside the island: briefly as `MomentView` moments (unless DND is on or the inbox is open), and persistently in `InboxPage` (with Clear All, DND, actions as pills, and `SystemTray` apps).
- All sender text is rendered as plain text (body sanitized via `Notifications.safeMarkup`); remote image URLs are never fetched.
- IPC (`qs ipc call notifications <cmd>`): `toggle`, `open`, `close`, `clear`, `dnd`.
