# QuickShell Desktop Chassis & Sidebar

[QuickShell](https://github.com/quickshell-mirror/quickshell) is a lightweight, Qt Quick/QML-based desktop shell for Wayland. In this rice, QuickShell is not just a status bar—it forms a **complete 4-sided hardware chassis** enclosing the desktop viewport and sidebar into a single continuous visual canvas.

---

## 1. High-Level Architecture

```
┌────────────────────────────────────────────────────────────────────────┐
│ QuickShell Unified Chassis (WlrLayer.Top, exclusionMode: Ignore)        │
│ ┌───────────┬────────────────────────────────────────────────────────┐ │
│ │           │  [Top Aesthetic Chassis Frame]                         │ │
│ │  色 Kanji │  y=0 to y=pad, Inner Cutout Arc begins at y=pad+cornerR│ │
│ │  (Launcher├────────────────────────────────────────────────────────┤ │
│ │   Trigger)│                                                        │ │
│ │           │                                                        │ │
│ │  Work-    │               HOLLOW CENTER CUTOUT                     │ │
│ │  space    │        (Region.Subtract passes mouse clicks)           │ │
│ │  Pills    │                                                        │ │
│ │           │    • swaybg Wallpaper underneath (shell fades)       │ │
│ │  Focused  │    • Tiled windows scroll and maximize inside frame    │ │
│ │  App icon │    • Zero input latency to underlying apps             │ │
│ │  + name   │                                                        │ │
│ │  Clock    │                                                        │ │
│ │  (HH/MM)  │                                                        │ │
│ │           ├────────────────────────────────────────────────────────┤ │
│ │  ⏻ Power  │  [Bottom Aesthetic Chassis Frame]                      │ │
│ └───────────┴────────────────────────────────────────────────────────┘ │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. The Optical "Cutout" & Click-Through Illusion

Wayland's security protocol forbids arbitrary clients from reparenting external windows. To achieve the illusion that tiled windows and the live wallpaper sit "inside" an enclosed hardware frame, QuickShell combines two mechanisms:

### 2.1 The Visual Cutout (`ShapePath.OddEvenFill`)
A single `Shape` element draws the entire chassis:
```qml
Shape {
    anchors.fill: parent
    ShapePath {
        fillColor: root.themeData.background ?? "#111111"
        strokeColor: "transparent"
        fillRule: ShapePath.OddEvenFill

        // Outer Screen Boundary (Clockwise)
        startX: 0; startY: 0
        PathLine { x: win.width; y: 0 }
        PathLine { x: win.width; y: win.height }
        PathLine { x: 0; y: win.height }
        PathLine { x: 0; y: 0 }

        // Inner Cutout with Rounded Corners (Counter-Clockwise)
        PathMove { x: win.cutoutX + win.cornerR; y: win.cutoutY }
        PathLine { x: win.cutoutX + win.cutoutW - win.cornerR; y: win.cutoutY }
        PathArc { ... }
        // ... (lines and arcs for bottom-right, bottom-left, top-left)
    }
}
```
Because the outer rect is clockwise and the inner rounded rect is counter-clockwise, the `OddEvenFill` rule punches an optically transparent hole through the chassis.

### 2.2 Click-Through Input Masking (`Region.Subtract`)
By default, a fullscreen `PanelWindow` intercepts all mouse input. QuickShell allows defining an input mask using Wayland surface regions:
```qml
mask: Region {
    item: maskRoot // Fullscreen rectangle
    Region {
        item: maskCutout // Inner viewport rectangle
        intersection: Intersection.Subtract
    }
}
```
**Outcome:** Mouse clicks on the sidebar or outer chassis interact with QuickShell widgets. Any clicks inside the hollow inner viewport pass through to Niri windows and desktop wallpaper with zero latency.

---

## 3. The Spacers Discovery: Struts vs Layer-Shell Exclusive Zones

> [!IMPORTANT]
> **Why Niri struts were replaced with QuickShell Spacers.**

### The Problem with Niri Struts:
Previously, inner boundaries were reserved using Niri's `layout.struts` in `config.kdl`:
```kdl
layout {
    struts { left 78; right 14; top 14; bottom 14; }
}
```
This caused two major visual flaws:
1. **Side Column Peeking:** In Niri, left and right struts cause off-screen window columns to peek into view at the edge of the strut instead of staying off-canvas.
2. **Maximize-to-Edges Collision:** When running `niri msg action maximize-column-to-edges`, Niri maximized over struts inconsistently, breaking the 14px outer padding aesthetic.

### The Solution: Transparent Layer-Shell Spacers
We removed the `struts` block from `config.kdl` and introduced four zero-overhead, transparent `PanelWindow` spacers in `shell.qml`:
```qml
component Spacer: PanelWindow {
    screen: modelData
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "frame-spacer"
}

Spacer {
    anchors { left: true; top: true; bottom: true }
    implicitWidth: (root.themeData.sidebar_width ?? 50) + (root.themeData.outer_padding ?? 14)
    exclusiveZone: implicitWidth
}
Spacer {
    anchors { right: true; top: true; bottom: true }
    implicitWidth: root.themeData.outer_padding ?? 14
    exclusiveZone: implicitWidth
}
Spacer {
    anchors { top: true; left: true; right: true }
    implicitHeight: root.themeData.outer_padding ?? 14
    exclusiveZone: implicitHeight
}
Spacer {
    anchors { bottom: true; left: true; right: true }
    implicitHeight: root.themeData.outer_padding ?? 14
    exclusiveZone: implicitHeight
}
```
The visual chassis itself sets `exclusionMode: ExclusionMode.Ignore`.

**Result:**
- Niri automatically respects the standard `wlr-layer-shell` exclusive zones.
- Tiled and maximized windows align with mathematical perfection to the container.
- Horizontal column scrolling works smoothly without premature peeking.

---

## 4. Optical Alignment: The Tangent Math

When aligning sidebar elements (e.g., top launcher kanji and bottom power icon) with the desktop container border:
- Outer padding is `win.pad` (14px).
- Container corner radius is `win.cornerR` (16px).
- The flat top edge of the container starts at $y = \text{pad}$, but its corner curve sweeps downward to join the vertical boundary at:
  $$y = \text{pad} + \text{cornerR} = 14 + 16 = 30\text{px}$$
- If you position icons at `topMargin: win.pad`, they appear visually too high relative to the flat edge of tiled windows.
- **The Rule:** Set `topMargin: win.cornerR` and `bottomMargin: win.cornerR` (or size icon containers to $\text{pad} \times 2$ with center anchoring). This centers the icon directly on the visual tangent where the container's straight border meets the rounded arc.

---

## 5. Critical QML Implementation Gotchas

### 5.1 Unsupported `ShapePath` Properties
QuickShell's bundled Qt Quick Shapes version does **not** expose:
- `strokeLineJoin` (e.g., `ShapePath.RoundJoin`)
- `strokeLineCap` (e.g., `ShapePath.RoundCap`)

Attempting to assign these properties will crash QuickShell with:
```text
Cannot assign to non-existent property "strokeLineJoin"
Cannot assign to non-existent property "strokeLineCap"
```
**Fix:** Do not declare these properties in `ShapePath`.

### 5.2 Hot Reloading & `FileView`
To watch files for reactive theme changes:
```qml
FileView {
    id: themeFile
    path: "file://" + Quickshell.env("HOME") + "/.cache/theme/theme.json"
    watchChanges: true
    onFileChanged: Quickshell.reload() // Note: Quickshell.reload(), NOT this.reload()
}

Component.onCompleted: {
    Quickshell.watchFiles = true;
}
```
- `this.reload()` only reloads the `FileView` buffer, NOT the QML document tree.
- `Quickshell.reload()` triggers a complete compositor shell reload.

### 5.3 Triggering External Commands via `Process`
Do not use `Qt.openUrlExternally()` for system actions like poweroff. Use QuickShell's `Process` component:
```qml
Process {
    id: poweroffProc
    command: ["systemctl", "poweroff"]
}

// In MouseArea onClicked:
onClicked: {
    poweroffProc.running = false;
    poweroffProc.running = true;
}
```

### 5.4 Niri Workspace State
Components don't open their own event stream. `components/Niri.qml` is a singleton that reads `niri msg --json event-stream` once for the whole shell (see §7.1), and `Workspaces.qml` derives its screen's list from it:
```qml
readonly property var screenWorkspaces: Object.values(Niri.workspaces)
    .filter(w => w.output === wsRoot.screenName)
    .sort((a, b) => a.idx - b.idx)

onScreenWorkspacesChanged: syncModel(screenWorkspaces)
Component.onCompleted: syncModel(screenWorkspaces)
```
`Component.onCompleted` matters when a screen is plugged in later: the singleton already holds the state, so no event is needed.

---

## 6. Modular Component Architecture & Audio Visualizer

To prevent `shell.qml` from growing into an unwieldy monolith, the chassis is partitioned into modular, single-responsibility QML components registered via `components/qmldir`:

```text
quickshell/.config/quickshell/
├── shell.qml               # Top-level shell root & screen variant assembly
├── components/             # Reusable UI & subsystem components
│   ├── qmldir              # QML module export definitions
│   ├── Spacers.qml         # 4-sided transparent layer-shell exclusive zones
│   ├── ChassisCutout.qml   # OddEvenFill shape cutting the desktop viewport
│   ├── KanjiLauncher.qml   # Top Kanji launcher button
│   ├── Workspaces.qml      # Dynamic Niri workspace pills with morph animation
│   ├── CreateWebAppDialog.qml # "New web app" dialog: form state, validation, `webapp add`
│   ├── webappdialog/       # Its error strip
│   ├── pages/              # The pages the island and the side bar share: Sound, Wi-Fi, Bluetooth,
│   │                       #   Brightness, the inbox, the music; their cards, rows, pills and level
│   │                       #   (LevelPill); PagePopover and PageHost show one beside the side bar
│   ├── BluetoothState.qml  # Singleton: the adapter, its devices and the pairing helper
│   ├── NetworkState.qml    # Singleton: wired devices, Wi-Fi and its networks
│   ├── BrightnessState.qml # Singleton: every screen's brightness
│   ├── DimOverlay.qml      # Darkens a screen that has no brightness to set
│   ├── UserSettings.qml    # Singleton: choices kept by settings/settings.py
│   ├── InputPage.qml       # Settings page: mouse, keyboard, touchpad
│   ├── input/              # Its keyboard layout selector and list
│   ├── WindowsPage.qml      # Settings page: sizes and focus
│   ├── LayoutPage.qml       # Settings page: the layout (preset) and its options
│   ├── windows/            # Its layout preview
│   ├── GeneralPage.qml      # Settings page: locking, night light, clock and more
│   ├── general/            # Its night light and screenshot folder sections
│   ├── SystemServices.qml  # Singleton: swayidle and wlsunset, run by Service.qml
│   ├── lock/               # The lock screen's parts (lock.qml, run by scripts/lock.sh)
│   ├── MicMonitor.qml      # Singleton: plays the microphone on the current output
│   ├── Niri.qml            # Singleton: shared niri window/workspace state (one event stream)
│   ├── AudioSpectrum.qml   # The one analyzer, run only while sound plays
│   ├── VerticalClock.qml   # HH over MM stacked vertical clock
│   ├── MediaPlayer.qml     # Media capsule: previous, cover (opens the music), the sound's four bars, next
│   ├── MediaState.qml      # What plays (MPRIS): the player that counts, its track, trackChanged
│   ├── AudioState.qml      # The default output's volume and mute, levelChanged, the actions
│   ├── Moments.qml         # What is worth a glance as it happens, for layouts that show it
│   ├── LauncherModel.qml   # The launcher's apps, search and launching, for any launcher view
│   ├── ActionCluster.qml   # Bluetooth, network, volume, notifications, brightness and power buttons
│   ├── SettingsDialog.qml  # Two-pane sidebar Settings modal dialog: tabs, pages, status line
│   ├── SettingsApp.qml     # In the shell: starts settings.qml, or passes requests to it
│   ├── SettingsTabs.qml    # Singleton: the pages of Settings, for its sidebar and the launcher
│   ├── settings/           # Its sidebar and header
│   ├── ColorsPage.qml      # Settings > Colors: accent, support color, base and color step, folder icons
│   ├── AppearancePage.qml  # Settings > Appearance: shape, effects and motion
│   ├── WallpaperPage.qml   # Wallpaper settings: state and calls to wallpaper.py, gallery grid
│   ├── WallpaperLibrary.qml # The downloaded wallpapers, the one in use, and choosing one
│   ├── WallpaperFade.qml   # The fade between wallpapers over swaybg (asked for by wallpaper.py)
│   ├── wallpaper/          # Its cards, tabs, stars, trash, the Find tab (Wallhaven and Bing) and preview
│   ├── WebAppsPage.qml     # Web app settings: state and calls to `webapp`
│   ├── webapps/            # Its card
│   ├── DisplayPage.qml     # Display settings: state, drafts and calls to the `display` command
│   ├── display/            # Its sections: monitor cards, scale, layout offset, details
│   ├── CalendarPopover.qml # Glassmorphic interactive calendar popover
│   ├── PowerDialog.qml     # Lock, log out, restart, shut down; what can lose work asks first. Its
│   │                       #   choices and commands are the only ones: the island's PowerView uses them (run())
│   ├── PolkitDialog.qml    # The polkit agent; asks for passwords (polkit's and sudo's) over the desktop
│   ├── Passwords.qml       # Every password asked, one at a time: polkit's and sudo's (askpass.py)
│   ├── power/              # Its tiles
│   ├── SidebarPopovers.qml # Popover manager with mutual exclusion and blur
│   ├── NotificationToasts.qml  # Floating heads-up toast notifications overlay
│   ├── Notifications.qml   # Singleton: D-Bus NotificationServer daemon & state
│   ├── Scrim.qml           # Dims what's behind a modal surface and catches clicks outside it
│   ├── Motion.qml          # Singleton: centralized motion tokens & animation physics
│   └── Defaults.qml        # Singleton: every hard-coded color, defined once (see 6.0)
└── scripts/
    ├── default-apps.py     # Which app opens what: Settings → Default Apps and the shortcuts
    ├── askpass.py          # sudo's askpass: asks for the password in the shell's prompt
    ├── bluetooth-agent.py  # Answers BlueZ's pairing questions for the popover
    └── audio-spectrum.py   # Low-overhead PipeWire monitor GStreamer pipeline
```

### 6.0 Colors
Don't write hex colors in components. Live theme colors come from `themeData` (`~/.cache/theme/theme.json`), with the fallback taken from the `Defaults` singleton; fixed colors are named there too:
```qml
color: themeData.accent ?? Defaults.accent   // themed
color: Defaults.accentText                   // fixed
```
The swatches in `appearance/AccentSection.qml` are the exception: they are the choices offered to the user. So are the bases in `ThemePalette.qml`, a copy of `theme/colors.json`'s, and the recipes it and `appearance/FolderPreview.qml` repeat from `theme/palette.py` and `theme/folder_icons.py`, so Settings can preview a draft without running anything; tests keep each pair alike. (The singleton isn't called `Palette`: QtQuick has a type of that name, which would hide it.)

### Fonts
`Type` names three families: `sans` for words (titles, labels, names, messages), `mono` for values, keys, counts, the clock and technical text, and `glyphs` for icons, which has to be a Nerd Font. `sans` is Geist (from the variable-font package; the static one renders too heavy), the others JetBrainsMono Nerd Font; changing one there changes it everywhere. Emphasis in `sans` text is `font.weight: Type.strong`, not `font.bold`, which is too heavy in Geist. A running `qs` doesn't see a newly installed font, so restart it after installing one. Text uses `font.family: Type.sans` and so on; Settings parts take `face: "mono"` instead. Never mix an icon and words in one `Text`. Only the 色 has its own font. `tests/qml_fonts.py`, run by `tests/test_hygiene.sh`, rejects any other family, a text without one, and full bold in `sans` text.

### Settings pages
Text in Settings uses the roles in the `Type` singleton (`title`, `heading`, `body`, `caption`, `badge`) through `settings/Label.qml`. Build pages from `SettingsSection` (title, optional description, value or action on the right), `OptionButton` (a choice: outlined, selected has an accent outline), `SettingsButton` (an action: filled, no border; `kind: "primary"` for a page's one main action, `"danger"` for a confirmed destructive one; a new label cross-fades and its width eases to it, a width set from outside stays as set, disabled it fades back, and `pop()` springs its contents for a change worth noticing), `ChoiceSection` (a section with one row of options), `Toggle`, `Field` (a labeled input), `Slider`, `Unfold` (an item that unfolds under what opens it), `ResetFooter` and `Badge`. `tests/test_hygiene.sh` rejects raw font sizes in settings files. Only things such as a monitor or an app get a card; sections are separated by space. Pages leave a 12px gutter on the right; `ScrollPill` goes there, never over content. A destructive action asks first, in place, with Cancel where the pointer already is. Each tab's `about` text is the line under the title, replaced by the page's status or error.

### Scroll markers
Every list that scrolls shows `settings/ScrollPill.qml` beside it, a sibling of the list: in the Settings pages' right gutter, in the launcher list's margin. (The pages in `components/pages`, the island's and the side bar's, only fade their edges.) It shows only while the list can scroll. It can be grabbed and dragged: it widens from 3 to `wideWidth` px under the pointer, and an invisible grip `grabWidth` wide, centered on it, takes the drag. A drag reaches the same ends as the wheel, `topMargin` and `bottomMargin` included (Input, Windows and General keep 20 px under their last row for the footer's line). Keep both clear of content; the launcher's 5 px margin is the one place where the grip reaches 3 px into the rows. A list inside an `Unfold` needs `clipOpen: false`, or the marker beside it is cut off; `Unfold` then clips only while it moves.
The same lists fade their edges with `settings/ScrollFade.qml`, the list's layer effect: the list's own pixels go clear over 24 px, so the card or the glass behind shows through, and an edge fades only while content is hidden past it, easing in and out through `Motion`. The layer is on only while the list can scroll (`layer.enabled: visibleArea.heightRatio < 1.0`). `MultiEffect` gives a soft mask only with `maskThresholdMin: 0.5` and `maskSpreadAtMin: 1.0`; its defaults cut hard. Every file with a `ScrollPill` needs a `ScrollFade` too (`tests/test_hygiene.sh`).
### Input, Windows and General settings
`InputPage.qml`, `WindowsPage.qml`, `LayoutPage.qml` and `GeneralPage.qml` apply every change at once through `UserSettings`, which runs `settings/settings.py`. The script keeps the choices that differ from the defaults in `~/.config/dotfiles/settings.json` and generates `~/.config/dotfiles/niri.kdl` from them, which `config.kdl` includes just before `local.kdl`, so anything written by hand in `local.kdl` wins. Nothing is saved unless `niri validate` accepts it. Three things to know before changing it:
- niri replaces `mouse` and `touchpad` sections instead of merging them, so each is written whole or not at all.
- niri uses the system's keyboard layout only while its `xkb` section is empty. Anything written there has to come with the layout, or the keyboard becomes a US one.
- `niri validate` accepts layouts that don't exist, so the script checks them against xkb's own list.

The defaults in the script repeat what `config.kdl` sets; `tests/test_settings.py` fails if they differ.

General also turns on two programs, which `SystemServices.qml` runs while they are wanted: `swayidle` locks the screen and turns it off, `wlsunset` is the night light. Both are off by default. `Service.qml` starts a program again when its arguments change or when it ends by itself, and `setpriv --pdeathsig` ends it with the shell. The lock isn't ended that way: a shell that crashes must not unlock the screen.

### Display modes
The Display page offers the modes the monitor reports. A new one goes through `display try`, which applies it live, prints `{"confirm": 15}` and saves only when it reads `keep`. Anything else (no answer, the shell ending, a signal) puts mode, scale and positions back: the countdown is the script's, so it works when the picture is gone. `display apply` doesn't ask. niri accepts a mode the monitor doesn't have and silently picks another, so the script checks first.

### Default apps
`DefaultAppsPage.qml` shows what `scripts/default-apps.py list` reports and runs `set` for a choice; nothing is stored by the shell. The script asks GLib, so it agrees with Files and every other app, and writes `~/.config/mimeapps.list`. GLib only recommends apps found in a folder's `mimeinfo.cache`, which can be missing (a Flatpak whose install trigger failed, hand-made entries), so the choices also include every app whose desktop file lists the type. After writing it reads back: a `~/.config/niri-mimeapps.list` comes first, and then the page says so. A choice takes along the app's other types of the same sort (all images, say); the browser also gets `http` and web pages. The terminal has no type, so it is the first installed entry of `~/.config/xdg-terminals.list`, else Alacritty.

Super+B, Super+E and Super+Return run `default-apps.py open`. Super+Return skips the script while that file doesn't exist and opens Alacritty whenever the script fails: it is the key that gets you out of trouble. Terminal programs such as Neovim are only offered when GLib finds a terminal to start them in, and it doesn't know Alacritty; `xdg-terminal-exec` solves that. Yazi is offered anyway: its own `yazi.desktop` (in `apps`) starts it in Alacritty, so Files offers Yazi and Nautilus, and Yazi is the default.

### Lock screen
`scripts/lock.sh` (Super+Alt+L and auto-lock) locks the screen and returns once it is locked. It runs `lock.qml` as a process of its own, which uses the compositor's session lock and checks the password with PAM through swaylock's PAM file. Rules to keep:
- Only a correct password may make it end with status 42. After any other ending, `lock.sh` starts swaylock; the compositor shows nothing of the desktop in between.
- Anyone can see and click it: notifications show as app names and counts, nothing is fetched from the network, and there are no power actions: a failed suspend can leave the graphics card slow until a reboot.
- A lock can't be see-through, so `LockCover.qml`, an ordinary window with the same picture (`LockScene.qml`), fades in before locking and out after unlocking. It takes the keyboard, or the first letters of a password would go to another window. `LockSteps.qml` decides when to lock with timers, never by waiting for an animation. Auto-lock fades too; only locking before sleep uses `lock.sh --now`, which doesn't.
- It doesn't reload while locked, and doesn't depend on the running shell.
- Try every change against a real compositor with a real password, killing each process on the way, before using it: a mistake locks the user out.

If it ever hangs, `pkill -9 -f lock.qml` from a text console (Ctrl+Alt+F3) hands over to swaylock.

### Asking for the password (polkit and sudo)
Every password the session asks for goes through `Passwords.qml`, one at a time: polkit's (an app wants an admin action) and sudo's (a command in the terminal runs as administrator). polkit's come first; sudo's wait their turn. The layout decides where it shows: a report with `passwords: "own"` asks in its own place on its screen (the island, as its `password` view), else `PolkitDialog` asks over the desktop. Both use the same typing object and the lock screen's `PasswordField`.

`PolkitDialog.qml` is the session's polkit agent, through QuickShell's `PolkitAgent`. When an app asks for an admin action (mounting a disk, `pkexec`), it blurs and dims the screen with niri's focused workspace and shows polkit's message, the lock screen's `PasswordField` and "Enter to allow, Escape to cancel". Escape or a click outside cancels; a click on the message or the field doesn't.
- polkit queues requests and shows one at a time. A wrong password doesn't end a request: polkit starts a new attempt, and the field shakes and says so.
- The password is sent once and dropped at once; the typing goes to a hidden `TextInput` with `NoEcho`, as on the lock screen.
- Only one agent can serve a session. Without one (QuickShell not running), apps that need a password fail or wait.
- Tests turn the system bus off, so the agent never registers there; `case_polkit` hands the dialog a stand-in `flow`.
- `pkexec` refuses to run when `$SHELL` isn't listed in `/etc/shells`, before polkit is asked. `/usr/sbin/zsh` isn't, though it's the same file as `/usr/bin/zsh`.

sudo asks through `scripts/askpass.py`, its askpass: Iro's zsh runs `sudo` as `sudo -A` with `SUDO_ASKPASS` pointing there (see `docs/zsh.md`). sudo runs it once per try. It listens on a socket in `$XDG_RUNTIME_DIR/iro-askpass` (a folder only the user can open; it refuses one anyone else can), calls `qs ipc call passwords ask SOCKET COMMAND RETRY`, and prints the line the shell sends back: `ok PASSWORD`, or `cancel`, which makes sudo give up. The password never goes through a command line or a file.
- The title is "Run as administrator", with the command sudo runs (its options left out) below it, from `/proc/<sudo>/cmdline`.
- A try from the same sudo process (checked by its start time) is a retry: the last password was wrong, and the field shakes and says so. sudo doesn't say whether a password was right, so the prompt closes when the answer is sent and comes back for the next try.
- When the shell isn't running, doesn't connect within 5 seconds, or goes away before answering (a reload), the helper asks in the terminal instead. Stopped (Ctrl+C), it closes its socket and the prompt goes away.
- The shell takes asks only for sockets named like the helper's. Any program of the same user could still ask for a password this way, as it could already draw a prompt of its own.
- `test_askpass.py` tests the helper with a stand-in `qs`; `case_polkit` tests sudo's asks with a stand-in listener (real `/usr/bin/python3`, since the suites stub `python3`, and a socket under `/tmp`, since a socket's path must fit in 108 bytes).

### List delegates
Every file with a delegate (`Repeater`, `delegate:`, `Variants`) starts with `pragma ComponentBehavior: Bound`; without it `qmllint` doesn't check references to outer ids inside the delegate. Under that pragma a delegate only gets list data it declares:
```qml
Repeater {
    model: list.items
    Text {
        required property var modelData
        required property int index
        text: modelData.name
    }
}
```
A missing declaration passes lint and fails at run time with a `ReferenceError`. `tests/test_hygiene.sh` checks the pragma is there.

### Splitting a page into sections
`DisplayPage.qml`, `WallpaperPage.qml`, `CreateWebAppDialog.qml` and `SettingsDialog.qml` keep the state and actions; each file in `components/display/`, `components/wallpaper/`, `components/webappdialog/` and `components/settings/` is the layout of one section and gets its owner as a typed property. Where the owner needs something inside a section, such as moving focus to an input, the section offers a function (`focusInput()`). Refer to it as `section.page.…`: `qmllint` only checks member names on the qualified form.
```qml
Column {
    id: section
    required property DisplayPage page
    Text { color: section.page.fgColor }
}
```
The page instantiates it with `ScaleSection { page: displayRoot } // qmllint disable incompatible-type` (a `qmllint` false positive).

### Listening to the microphone
"Listen to mic" in the audio popover (and Listen on the island's sound page, whose level for it folds in and out with it) runs `pw-loopback`, with its own volume and a dot on the bar's volume icon while it is on. It is always off when the shell starts, and nothing about it is saved. `MicMonitor.qml` starts it under `setpriv --pdeathsig`, so a shell that crashes can't leave it running, and passes the first volume (30%) as a property of the stream: setting it afterwards lets a moment through at 100%. WirePlumber moves the stream when the output changes.

### Volume above 100%
"Allow above 100%" in the audio popover raises the limit of its slider and of scrolling on the bar's icon to 150% (`UserSettings.boostLimit`), with a mark at 100%. It is saved as `volume_boost`. Turning it off brings a louder volume back to 100%. Other programs can set more than the limit: steps up leave that alone. The volume keys are niri's and stop at 100%.

### Bluetooth
The Bluetooth popover shows connected devices first, with their battery. `BluetoothState.qml` holds all state, on top of `Quickshell.Bluetooth`; it and the bar's icon need `bluez` and its service. It looks for new devices only after "Add a device", for a minute at most. Closing the popover stops that and cancels a pairing, because a code nobody sees can't be answered.

QuickShell can pair but can't show or confirm codes, so `scripts/bluetooth-agent.py` registers as BlueZ's default agent while the popover is open with Bluetooth on. It talks in JSON lines, accepts calls from BlueZ only, and runs under `setpriv --pdeathsig`. A device is trusted once the user has paired it, so it may connect by itself later. Device names come from strangers: show them as `Text.PlainText`.

On a computer without an adapter BlueZ's service doesn't start, so a stopped service alone says nothing: `BluetoothState` looks for `hci*` in `/sys/class/bluetooth` first. Without one the bar has no Bluetooth icon (`qs ipc call bluetooth open` still opens the popover, which says why). An adapter that goes away gets 1.5 seconds to come back.

Tests replace `BluetoothState.adapter` and `devices`, and `run.py` disables the system bus, which would reach the real adapter.

### Internet
The internet popover has a card for Wi-Fi and one for the cable, each only on a computer with that hardware. `NetworkState.qml` holds all state, on top of `Quickshell.Networking`, which needs NetworkManager. That loads lazily: devices arrive a moment after the first use, so nothing is called missing in the first 1.5 seconds. Devices NetworkManager doesn't manage are left out, and bridges never get there. Wi-Fi is scanned only while the popover is open.

A new network's profile is saved before its password has proved right, so a failed first attempt is forgotten again when the user gives up; a network that was saved before never is. Company logins (802.1X), hidden networks and VPNs can't be set up here. "Sign-in needed" depends on NetworkManager's connectivity check, which can be turned off. Network names come from strangers: show them as `Text.PlainText`.

Tests replace `NetworkState.service` and `devices`.

### Brightness
`scripts/brightness.py` handles what the hardware offers: built-in panels through `brightnessctl`, monitors through `ddcutil` (DDC/CI). It can be missing for many reasons: nouveau has no bus for HDMI, for one. The other screens get `DimOverlay`, a black surface that clicks go through, and their slider says "Dims the picture", so that a slider never means one thing and does another. Dimming shows in screenshots, doesn't reach the lock screen or the pointer, and is forgotten when the shell is restarted.

`BrightnessState.qml` looks for screens at start, when one comes or goes and when the popover opens. DDC is slow, so it sends one change at a time and keeps only the latest for each screen. Scrolling on the bar's icon changes the screen that bar is on. The lowest value is 5%, or 20% when dimming: below that the screen can be black.

### Battery
The battery is drawn on the frame, by `BatteryEdge.qml`. The bottom outline of the window area lights up from the left, as far as the charge, round both lower corners. The number sits in the frame's bottom-right corner, right-aligned with the window area.
- **On battery:** the line is muted.
- **Always:** the line fades in from the outline's color at the left to its own color at the lit end.
- **Charging:** the line and the number turn the accent color, a bolt goes before the number, and the line breathes.
- **At 15% and below:** both turn the urgent color.
- **Hovering the number:** shows the time left, or "Fully charged", in a tooltip.
- **No battery, or UPower isn't running:** nothing is shown.

The line is one dash of a dashed `ShapePath`: `dashPattern` counts in stroke widths, so the lit length is divided by the stroke width. `ShapePath` has no stroke gradient, so the line is drawn in white and used as a `MultiEffect` mask over a horizontal gradient: from the outline's border color at the left to the line's color at the lit end (`headX`). The mask's threshold must be above 0, or the whole band shows.

`BatteryState.qml` reads `UPower.displayDevice`, which is UPower's combined battery. Things that are easy to get wrong:
- `percentage` runs from 0 to 1.
- The device stays empty (`ready: false`) until something binds to it, so it is bound from the start, not read later.
- Only the computer's own battery counts (`isLaptopBattery`), not a mouse or a headset.
- An `Item` can't declare a property named `bottom`: Qt says it overrides a FINAL property. QuickShell then refuses the whole file, and the shell doesn't start.

Tests replace `BatteryState.device` with a plain object.

### Settings in the launcher
The bar has no Settings button (the hub has one). Settings and its pages are launcher results while something is typed; each tab's `words` in `SettingsTabs.qml` are searched too.

### Launcher icons
The icon theme is Papirus-Dark (`lib/steps/60-configure.sh`), whose app icons share one style; the shell takes it from the same gsettings key as GTK and Qt apps, through `QT_QPA_PLATFORMTHEME=gnome`. `launcher/AppIconTile.qml` draws each icon on a quiet tile, in gray (a `MultiEffect` with `saturation: -1` over the icon); the selected row's icon fades to its own colors and its tile takes the accent. Accent tiles with accent-tinted icons were tried and were too much accent. A web app's icon is a file named after the site (`figma.png`): the theme's icon of that name goes first, so Papirus's own drawing shows when it has one. Without an icon the tile shows the entry's glyph (Settings and its pages) or its first letter.

### The hub
The right frame of each screen, which widens into a bar the width of the left one, over the windows (they don't move). It is laid out like the left bar: tools at the top (Screenshot, Color), the apps' tray icons centred on the screen as the workspaces are, and Settings at the bottom, centred on Power's line; the first tool is as far from the top as Settings from the bottom. State is in `HubState.qml`; the bar is `HubBar.qml`, which lives in the chassis window: the chassis cuts its desktop narrower by `HubBar.rightWidth`, so the frame, the bar and the card beside it are one surface and the pointer never crosses between windows. Its parts are in `components/hub/`.
- **Opening:** a click on the right frame opens it, anywhere along it. A pull, a short bar halfway down the frame, shows that it opens: it brightens while the pointer is on the frame, fades as the bar opens, and gives way to an app's attention dot. It stays inside the frame: a lip reaching into the gap beside the windows was tried and got in the way of the hub's card and the toasts. `Mod+S` opens it too (`qs ipc call hub toggle`, on the screen with the focused workspace), and so does niri's overview (`Niri.overviewOpen`, from the `OverviewOpenedOrClosed` event): on the focused screen, with `by: "overview"`, and closing the overview puts it away again; a hub already open is left as it is. Touching the edge opens nothing: it was uneven on some screens and set off by apps used near the edge. `HubState.wallSpans()` is still used to tell a pointer pushed into a wall from one that went on to the next screen.
- **Fullscreen:** the chassis window lies under fullscreen windows, so the frame can't be clicked over a game or video; the key still opens it.
- **Closing:** opened by a click (`by: "hover"`), it closes once the pointer has been away from the bar, its icons and its card for `HubState.grace` ms. The pointer is watched by a fixed strip as wide as the open bar, not by the widening frame: under a still pointer, Qt re-sends its old position inside a moving area. niri lets a pointer pushed into the edge reach x == the screen's width, one step outside the window, and says it left; lost from the frame's outer column of a wall, the pointer counts as still in (`pinned`) until it moves again. Opened with the key (`by: "key"`) it has the keyboard and stays until Escape (which first puts the card away) or the key again; once the pointer comes to it, it follows the pointer like a hover one (`HubState.adopt()`) and gives the keyboard back.
- **The card:** a choice opens a card beside the bar, toward the middle: a tool's at the top, all in one place, an app's menu level with its icon; either no nearer the screen's top or bottom than the toasts' top. It glides to a new height and place. Screenshot lists niri's own three; the bar folds at once before niri is asked (`snap`), so it isn't in the picture. The cog opens Settings in the frame on that screen, and closes it again.
- **Color:** "Pick from the screen" folds the bar and runs `niri msg --json pick-color`, which answers `{"rgb": [r, g, b]}` from 0 to 1, or null when cancelled. The color goes to the clipboard (`Quickshell.clipboardText`) as `#rrggbb`, a "Color copied" notification is sent with `notify-send` if it is there, and the last five are listed in the card (`HubState.colors`, in memory only) to copy again.
- **Tray:** `Quickshell.Services.SystemTray`, which also makes the shell the bus's tray host. Passive items are left out. Click activates (an item with only a menu shows it), right click shows the menu, middle click is the secondary action, the wheel scrolls. Pictures are grey until hovered. Menus come from `QsMenuOpener` and arrive a moment after they are asked for: until they do, the menu drawn before stays (`TrayMenu.held`, decided once a switch has settled), and after 400 ms with nothing the menu counts as empty. A submenu replaces the list with a Back row, `_` access marks are removed, and labels are plain text (they come from other apps). An item asking for attention gets a dot on its icon and one on the frame at that height while the hub is closed. `TrayMenu.showTitle: false` leaves out the app's name where the one who opens it shows it (the island's inbox), and the fade and scroll pill come only when the menu is taller than it can be.
- **Settings in the frame:** Settings opens in the hub's frame. The shell widens the frame by `SettingsTabs.panelWidth`: `SettingsSlot.qml`, in the chassis beside the hub's bar, is that room (`grow`, `width`), and the chassis cuts the desktop narrower by the bar's `rightWidth` plus the slot's `width`. The hub's column shows beside it with the cog lit (`HubBar.settingsOpen`), while the hub itself stays closed; HubBar knows the slot only as `besideGrow`, so its own fold and its card wait for it; Settings, a process of its own, draws its pages on the frame's glass in that space (see 6.3). The shell knows Settings is out from its own requests (`SettingsApp.panelOut`) and from what Settings says on its socket: `["opening"]` and `["closing"]`, so a close from inside Settings folds the frame too. Closing, the pages fade first (`Motion.settingsPagesOut`) and the slot and the bar wait `Motion.settingsFoldWait` before they fold, so no page is left past the frame's edge. Which way the frame moves is read from the Behavior's `targetValue`: a duration bound to `settingsOpen` was still the old one when the animation started. A tool, a tray menu, `Mod+S` or the overview opens the hub, which puts Settings away (`HubState.opened`); a card asked for beside Settings waits until the frame has folded and then fades in beside the bar, never carried along by the folding frame.
- **Tests:** `case_hub.qml` puts the bar in a window as big as a screen, with stand-in tray items (no session bus there); a stand-in's menu lists its entries in `children`.

### Presets: the desktop's layout
What surrounds the desktop on each screen (the frame, its side bar and the hub) is a preset: a folder `presets/<name>` (lowercase letters and digits) with `Preset.qml`, a `PanelWindow` per screen; `Preview.qml`, the desktop it makes in small for Settings > Layout (`theme`, `options`, `wallpaper`, and its `width`: it takes a 16:9 height), where the layouts are chosen as pictures on the wallpaper; and `preset.json`, its `name`, a line `about` it and its `options`. Settings > Layout chooses one (`preset`, default `frame`).

`Presets.qml` reads the choice and the chosen preset's options straight from `settings.json` when the shell starts, so the first windows built are the right ones, and again when the file changes. `shell.qml` builds `Presets.source` on every screen with `createObject` in a `Variants` (`layoutSlots`; `layoutWindows` lists the windows), not with a Loader: a `LazyLoader` can't give the window its screen before it exists. Switching closes the popovers, the launcher and the layout's own panels, then swaps the windows; Spacers, the toasts, the launcher and the popovers follow `Frame`. A preset that doesn't exist or doesn't load gives the frame and a warning in the log, never an empty desktop.

A preset gets what it needs from the shell as properties (`modelData`, its screen; `options`; `themeData`, `glassSource`, `kanjiFont`; and the shell's `settings`, `popovers`, `launcher` and `power`, which it opens) and asks for Power with `powerRequested(screen)`; it doesn't look up the shell's ids or read its options itself. It reports where things are through `Frame` (below). Widgets two presets could use stay in `components/`; what only one preset uses goes in its folder. The theme, the services, the launcher, Settings, the popovers, the toasts and the lock are the same for every preset; the lock has no frame or side bar of its own.

**State apart from views.** What two layouts could show differently lives in a model in `components/`, not in the view that shows it today: `LauncherModel` (apps, search, launching; `launcher/AppLauncher.qml` keeps only its query and selection), `MediaState` (what plays), `AudioState` (the output's level) and `WallpaperLibrary` (the downloaded wallpapers and choosing one). A layout draws its own view over them and never reaches into another view.

**What a layout may take over.** The shell asks the layout first (`Frame.handle(target, action)`) for the keys of the hub, the calendar, the launcher, the wallpaper picker (`wallpapers`, Mod+Shift+W) and the side popovers (audio, network, bluetooth, brightness, notifications); what it doesn't take, the shell's own surface shows, and where no layout has a picker, Mod+Shift+W opens Settings > Wallpaper. A report with `toasts: "own"` keeps the shell's toasts away from its screen, and shows notifications itself. `Moments.qml` gathers what is worth a glance as it happens (`happened(kind, data)`: volume, brightness, notification, track, Caps Lock) for any layout to show; Caps Lock is read only while `Moments.watchCapsLock`.

**A preset's options** are listed in its `preset.json` and drawn by Settings > Layout (`LayoutPage.qml`), which names no preset, so a new preset's options show there on their own. Two kinds: a choice (`{"key", "label", "choices": [[id, label], ...], "default"}`) and a switch (`{"key", "label", "switch": true, "default"}`). Switches that name the same `"group"` are drawn together, as rows under the group's name (the island's Moments). `settings.py` turns each into a checked setting `preset_<preset>_<key>`, in a group `preset_<preset>`, so each preset keeps its own and Restore puts back only the chosen one's; an option that doesn't describe itself properly is left out. The shell hands the preset `options`, one object with the defaults filled in (`Presets.options`), and a change shows at once, without a reload. Options are arrangement only: padding, radius and bar width stay in the theme, the same for every preset.

**The presets:**
- `frame`: the desktop framed on every side, the side bar on the left and the hub on the right. Capsules: its groups in capsules, on by default.
- `island`: no side bar and no frame: one island at the top (or bottom) edge of each screen, which grows into what is wanted. `IslandState.qml` decides what it shows (`view`: rest, moment, hover, panel, launcher, power, password), `IslandShape.qml` draws a bubble of it (a notch flush with the edge, or floating; what opens and moments always float). Each view centres itself in a holder as wide as the whole shape that stays still while the card morphs: centring rounds to whole pixels, so in one as wide as the card the content shook sideways while it changed shape and grows and shrinks it through Motion with a little overshoot, and each view is a file of its own fed by the shared models:
  - `RestView`, at rest, one thing only: the time (Geist strong, a breathing colon, a ring of the hour's minutes and the short date; on a laptop the ring is the battery instead: plain on battery, the urgent colour at 15% and under, the accent on the charger, breathing slowly while it charges) or, while music plays, its cover, title and artist and a line that pulses with the beat: a short history of one smooth signal, now at its right end and 0.7 s ago at its left, so each beat comes in on the right, runs left and leaves, bright where it is now and fading into the past (a small `Canvas` stroked with a gradient: a filled band through Shape's curve renderer cost three times as much). The signal is how far the bass and some mids rise above what they have been doing for the last 1.5 s, so a held bass (a drop's long sub) becomes the normal and hits show on top; smoothed twice, softly limited, plus a snare's crack (a rise in the 1.8-5 kHz band) like a smaller second beat, times a steady 3.5-a-second wiggle. While sound plays the line keeps a ripple at least (a smaller one in a song's silent first second), and it dims when beats stop. The bass alone sets its pace, the whole picture at once like a tape: it winds down to about half without bass (a build-up) and picks up at once when it comes back, with a push past its pace as big as the absence was long (the drop; the gaps between kicks earn none). Paused, it settles flat and stops once nothing it shows moves. Its numbers are named at the top of the line's code. `presets/island/LineDebug.qml` shows what it hears and decides, live, and logs it; it is off, and its header says how to turn it on.
  - `MomentView`, from `Moments`: a level, a notification, a track (its cover tinted with the music's colour, `RoundedPicture.tint`) or Caps Lock (a key that lights, `a` turning into `A`).
  - `HoverCard`: on a laptop the battery small above it (`BatteryState.glyph` and the percentage, in the ring's colours), the time large, the date, what plays with a bar to seek (clicks are gathered and sent once, and what was sent is shown until the player catches up; only for a player that says how long and where, `MediaState.timed`), the workspaces. A click on the track opens the Music tab; leaving for the panel, its time drifts right as the panel's comes in.
  - `ControlPanel`, in tabs a slide of the wheel goes through (`tabs`: the wallpapers, the music, the control center, the inbox; the first bit of a slide picks the next and the page leaves, sliding on chooses on, and the tab chosen shows once the slide rests). The control center: Wi-Fi (Ethernet when a cable is in), Bluetooth, Do Not Disturb, Night Light, the screen's brightness and the sound, Settings and Power. Its details open in the panel: the pages for the sound, the brightness, Wi-Fi and Bluetooth (`SoundPage`, `BrightnessPage`, `NetworkPage`, `BluetoothPage` in `components/pages`, built of `PageCard`, `PageRow`, `PagePill` and `LevelPill`; Wi-Fi and Bluetooth look for networks and devices only while they show). The frame and the tab layout show the same pages beside the side bar (`PagePopover`, with a `PageHost` for the panel's colours): a page built of cards floats its cards, each on the frame's glass; the inbox and the music get one glass card each. The music is `MediaCenter`; the inbox is `InboxPage` (a card per notification, Clear All, Do Not Disturb, and the tray, whose menus open there; its empty message fades in and out, and it and the bell change their words with `SwapText`, the panel's fade and drop); the wallpapers are `WallpaperStrip` (over `WallpaperLibrary`).
  - `LauncherView`: List or Grid (a button beside the search switches the layout's Launcher option) or Bar, over `LauncherModel`; the search waits for a pause in the typing (Enter, the arrows and Tab search at once), and says when nothing matches.
  - `PowerView`: the power key (`qs ipc call power`, through `Frame.handle`) and the panel's power button open it, not the dialog: the dialog's choices, keys and commands (`PowerDialog.run`), and the same rule that what can lose work asks first and a double click isn't an answer. It opens under the pointer, so hovering chooses only once the pointer has moved.
  - `PasswordView`: a password (polkit's or sudo's) opens the island on the screen it is asked on, and nothing else opens over it until it is answered or cancelled (`passwords: "own"`). After a sudo answer, notifications wait three seconds (`IslandState.hold`), since sudo asks again if it was wrong.

  A click opens the panel, Mod+Shift+W its wallpapers, the launcher key the launcher; the side popovers' keys open their page in the panel. Opened onto a tab, it shows that tab at once; closing keeps the tab and page while it fades out. Windows keep clear of the island at rest; moments, the hover card and what opens grow over them. While something is open, moments are dropped, but a notification waits and shows once it closes (unless the inbox was open); a level during a notification shows at once, and the notification comes back for the rest of its time. Escape closes what is open (in the panel, a detail first). Its toasts are its moments (`toasts: "own"`). A theme with square corners (`container_radius` 0) makes every corner in it square (each view's `rr()`), save the hour's ring. Options: Edge, Shape (Notch or Floating), Launcher, and Moments, a switch for each.
- `tab`: the side bar as a tab on the left edge, and nothing around the desktop but the screen's corners, rounded by the theme's radius (`ScreenCorner.qml`). Windows start right of the tab. Shape: Short (a tenth of the screen above and below it), Full height or Floating (every corner rounded, three quarters of the windows' gaps from the screen's edge and from the windows), both the windows' gaps from the screen's top and bottom, so the tab lines up with the windows; Capsules: its groups in capsules, off by default because the tab is narrow. Its popovers open beside it, each centred on the button that opens it (`ActionCluster.buttonFor`, `align: "center"`), kept between the tab's ends (the screen's padding for one taller than the tab); the calendar level with the clock. It has no hub yet: Mod+S does nothing there, and Settings opens on the right in a card of its own.

### What the layout reports (`Frame.qml`)
The rest of the shell asks `Frame`, a singleton, where things are on a screen, and doesn't work it out from `sidebar_width`: the window insets niri keeps clear (`insets`), the desktop's opening as it is now (`opening`, which narrows as the hub and Settings widen the frame), where Settings' pages go (`settingsArea`) and whether the layout has glass behind them (`settingsCard`: if not, as in the tab, Settings draws its own card there, with glass, shade, outline and shadow), where a side popover opens (`popoverAnchor(screen, name)`: the edge it opens beside, and its top or bottom line), putting the layout's own panels away (`closePanels()`, which the launcher, the popovers, Power and polkit call instead of closing the hub) and the IPC that belongs to the layout (`handle(target, action)`: today `hub` and `calendar`, on the screen with the focused workspace; false where the layout has no such part). The layout fills these in with a report per screen (`Frame.attach`): the active preset's (`frameReport` in `presets/frame/Preset.qml`). What a report leaves out is today's layout, with a warning. Everything is read through functions, so a binding on them follows the report's properties.

### Glass: the blurred wallpaper instead of niri's blur
niri's blur is all or nothing and can't fade, so a card that fades in showed its blur a moment before itself. The frame, the launcher, the sidebar popovers, the hub's card and the toasts draw their glass instead: `WallpaperGlass.qml`, beside each card just after its `CardShadow` and placed the same way (`target`, `via`), shows `wallpaper_glass.jpg` (filling the screen as the overview backdrop does) cut to the card, and takes the card's place and opacity, so it fades and moves with it. `originX`/`originY` say where its parent is on the screen; a window smaller than the screen (the toasts) gives the screen's size in `screenWidth`/`screenHeight`. A toast's glass takes the card's slide (`transform`) and adds it back to `originY`, so the picture stays put while the card moves. It shows the wallpaper, never the windows under the card. The frame's glass is the same picture in `shell.qml`, masked by a white copy of `ChassisCutout`, so it follows the opening as the hub's bar widens it and fades in with the chassis. The picture follows Appearance > Blur and Grain: `wallpaper.py --glass` blurs a screen-sized copy with a Gaussian of 0.9 times niri's reach (within 1% of niri's dual kawase) and adds the grain as niri does; it is made again when the wallpaper or those settings change. With the blur off the glass is the wallpaper as it is, without grain: see-through cards would show the text of the windows under them. A window that uses it must not be in niri's blur `layer-rule`: with that rule and no region, niri blurs the whole window.

**How see-through the cards are over it** (`Glass.qml`, a singleton): a card shows its glass by the glass's contrast with the card's color, times what the card lets through, so on a dark wallpaper with the OLED look 8% of a dark glass showed nothing. `wallpaper.py` saves the glass's median brightness in `wallpaper_glass.json` each time it makes the glass, and `Glass.opacity(chosen, background)` gives a card whose contrast is under a light wallpaper's on the Gray look (0.28) a lower opacity, so it shows about as much, at most 0.2 under Appearance's opacity, so text stays on a dark glass. A light glass keeps the chosen opacity. The frame, the sidebar popovers and the hub's card go by the glass's median (`level`); the launcher, in the middle of the screen, and the toasts are as see-through as their text allows, as the terminal and Files are (`theme/glass.py`): `behind`, the brightness only the brightest tenth of the glass inside the frame exceeds (vivid colors counted as bright as they look), may come through at most 22/255 above the card's color, so a wallpaper with dark edges and a sunlit middle keeps it solid. Both ease to a new wallpaper's over `Motion.durWallpaper`.

### Sidebar popovers: motion and blur
The popovers move as the hub's cards do: each card fades in over `Motion.durFast` while sliding 8 px out of the sidebar (`x: -8 * (1 - opacity)`), and fades out the same way with `easeStandard`. Don't set `card.x` in code: that replaces the binding and the card stops sliding.
- **Glass:** each card and panel has a `WallpaperGlass` (see above), so it fades and slides with them.

### 6.1 Audio Visualizer Architecture
Rather than requiring heavyweight C++ plugins or unmaintained external packages, the audio visualizer utilizes GStreamer with PipeWire's default monitor audio sink:

1. **GStreamer Spectrum Streamer (`scripts/audio-spectrum.py`)**:
   ```python
   pulsesrc device=@DEFAULT_MONITOR@ ! audioconvert ! audioresample ! spectrum bands=4 threshold=-55 interval=40000000 ! fakesink
   ```
   Outputs, about 60 times a second, 4 normalized floats `[0.00 - 1.00]` (bass, low mids, mids, highs), then the raw loudness of 6 bars from bass to treble (cava's way), then the raw strength of the bass (30-150 Hz), the mids (150-2000 Hz) and a snare's crack (1800-5000 Hz) for the island's line, each the reader scales. A line equal to the one before is left out, so silence prints nothing.
2. **One analyzer (`components/AudioSpectrum.qml`)**:
   A singleton runs `audio-spectrum.py` and reads its lines, for every screen at once. It runs only while a stream plays into the default output (an active Pipewire link into the sink; a paused stream's link sits at `init`), so a quiet desktop captures nothing and the output can sleep.
3. **Bars (in `components/MediaPlayer.qml`)**:
   Each screen's media capsule reads `AudioSpectrum.levels` and `AudioSpectrum.active` and draws four bars (3px wide, 2.5px apart) between the cover and the next button.
4. **How they look**:
   - **Same space always:** the bars' row is 18px tall whether or not anything plays, so the capsule never changes size.
   - **While sound plays:** the bars turn the accent colour and grow up from the row's bottom, to 18px at full level, with 65ms `Easing.OutQuad` steps.
   - **Otherwise:** they rest as 3px dots in the muted colour. Only the colour animates between the two.
   - **Click:** play or pause. (A click on the cover opens the music beside the side bar.)

### 6.2 Motion Design System & Animation Framework (`Motion.qml`)
To prevent duplicated animation magic numbers and ensure consistent physics across all QuickShell widgets and modals, animations are standardized through the `Motion` singleton:

| Token | Value | Purpose |
| :--- | :--- | :--- |
| `Motion.durInstant` | 80ms | Tactile click depression (`Motion.scalePress = 0.94`) |
| `Motion.durFast` | 150ms | Hover reactions, color fades, border glows |
| `Motion.durNormal` | 240ms | Workspace pill morphs, geometry shifts, dividers |
| `Motion.durSlow` | 350ms | Modal dialog entrances, drawer reveals |
| `Motion.durExit` | 200ms | Modal dismissals & unmapping |
| `Motion.durWallpaper` | 1000ms | One wallpaper fading into the next (`WallpaperFade.qml`) |
| `Motion.durShellFade` | 450ms | The chassis coming in at startup, settling from `Motion.scaleIntro = 1.04`; the wallpaper's login fade |
| `Motion.easeSpring` | `Easing.OutBack` | Tactile overshoot pop (`overshootBounce: 1.30`, `overshootSubtle: 1.12`) |
| `Motion.easeStandard` | `Easing.OutCubic` | Natural deceleration for dimensions and positions |
| `Motion.easeExit` | `Easing.InQuad` | Clean swift exit without lingering |

**Applied throughout:**
- `SettingsDialog.qml`: Coordinated backdrop fade, card pop/translation with subtle spring, rotating close/settings icons, animated swatch rings, and theme card indicators.
- `ActionCluster.qml`: Rotating gear settings icon, hover spring bell icon, tactile press depression, smooth color transitions.
- `KanjiLauncher.qml`: Spring hover scale and click bounce.
- `Workspaces.qml`: Standardized pill height and color transitions.

**Windows:** niri's own animations are chosen under Appearance → Window animation (`appearance/StyleSection.qml`) and written by `theme/niri_animations.py`. Its small desktop imitates each style in QML, so keep its numbers in step with that file; Ink's shader can only be hinted at. The speed applies to both the shell and niri, and when it is Off the style folds away.

### 6.3 Two-Pane Sidebar Dialog Framework (`SettingsDialog.qml`)
**Settings is its own process.** `settings.qml`, next to `shell.qml`, runs the dialog and exits once it has been shown and closed, so the shell keeps none of it: built inside the shell once, the dialog and its pages stay there for good (about 70 MB, measured; Qt doesn't give it back). Starting a process costs about 0.15 s before anything is built, so one waits: the shell's `SettingsApp.qml` starts one hidden (`IRO_SETTINGS_STANDBY=1`, its window built and no page; about 40 MB private) two seconds after the shell starts and after each Settings exits, under `setpriv --pdeathsig` so a crashed shell doesn't leave it behind. Asked to open, the shell passes it on through a socket Settings listens on (`$XDG_RUNTIME_DIR/iro-settings.sock`, named in `IRO_SETTINGS_SOCKET`; a JSON array a line, such as `["open","display","DP-1"]`), which needs no new process, and Settings counts as shown at once; the window is up in about 20 ms, 75 ms on Wallpaper. A Settings not listening yet, in its first moments, is told through `qs ipc -p settings.qml call settings …` instead, asked again until it answers, one message at a time so none overtakes another. Asked while none waits, it starts one with `IRO_SETTINGS_SCREEN`, `IRO_SETTINGS_TAB` and `IRO_SETTINGS_WEBAPP`, as before. Every start, standby included, gets `IRO_SETTINGS_AREAS`: where each screen's frame makes room for the pages (see below). A hidden one that ends three times in a row without being shown isn't started again. `qs ipc call settings …` and the launcher work as before.

**Pages are built when first shown.** Each page in `SettingsDialog.qml` sits in a `Loader`: opening builds the page asked for; the others are built in the background (`asynchronous`) once the open animation has finished (`warm`), so changing tabs stays quick, and a tab chosen before that is built at once. The Wallpaper page's preview is built with that page. Code outside a page reaches it through the dialog's typed properties (`wallpaperPage`, …), which are null until it's built, so use `?.`. Whether Settings was closed on the Wallpaper page within the hour is read from its saved file before that page is built. What only the shell may run, Settings asks of it: `qs ipc call wallpaper change` (the fade), `qs ipc call services error` (swayidle and wlsunset run in the shell, never twice) and `qs ipc call dimming raise` (it opened apart from the shell, so the brightness dimming is put above it). Each process reads `settings.json` again when the other saves it. Tests: `case_settings` runs inside a copy of `settings.qml`; in `tests/qml/run.py` a stand-in `qs` plays the app for the shell's tests.

**It sits in the hub's frame.** The window covers the screen on the Overlay layer, but its pages (`card`) go where the shell's frame makes room for them: each screen's `SettingsSlot.area`, `[x, y, width, height]` once out, which the shell passes at start (`IRO_SETTINGS_AREAS`, by screen name) and sends again as `["area", screen, "[x,y,w,h]"]` when it changes (`SettingsApp.setArea`). Settings doesn't work out the frame itself; until it has been told, it places them beside a bar as wide as the left one, as the shell does. Today that is a column `SettingsTabs.panelWidth` wide on the right, beside the hub's bar, inside the frame's padding; they have no background of their own and lie on the frame's glass, which the shell draws as it widens the frame. Nothing dims or blurs the desktop, and only the pages take clicks (`mask`, a `Region` on the card), so the windows beside them stay usable while a setting changes; the wallpaper preview and the web-app dialog take the whole window while they show (`fullInput`). The pages come in from the right (24 px) as the frame grows, and leave first and fast as it folds. Over a fullscreen window (`Niri.fullscreenOn`) the shell's frame, on the Top layer, is covered: Settings then draws that part of the frame itself (`ownFrame`: `WallpaperGlass` and the chassis's shade and shadow, from the area's left side to the screen's edge) and its clicks stay off the window under it; the hub's icons don't show there. It tells the shell `["opening"]` and `["closing"]` on the socket the shell connected to (`said`).

Modeled after modern GNOME Settings while adopting Iro Shell's chassis aesthetic, `SettingsDialog.qml` implements a two-pane sidebar window:
- **Left Navigation Pane (~200px):** Category tabs with icons, labels and hover transitions. No heading: the page title is the only one, and the selected tab has a fill, strong text and an accent-colored icon. Driven by a `tabs` model (`[ { id: "appearance", name: "Appearance", icon: "󰏘" }, { id: "wallpaper", name: "Wallpaper", icon: "󰸉" } ]`).
- **Center Divider (1px):** Vertical border token separation.
- **Right Content Area:** Header with active tab title and animated `✕` close button, with page views routed by `currentTab`.
- **Extensible:** Modular child pages (`AppearancePage.qml` and `WallpaperPage.qml`) routed with smooth cross-fade and gentle vertical lift transitions ($\Delta y = 8\text{px} \to 0\text{px}$, `Motion.durNormal`) inside a clipped container.
- **Dynamic Header:** Header title softly fades upon tab changes.

### 6.4 Wallpaper Layer Architecture (`theme/wallpaper.py` & `WallpaperPage.qml`)
The wallpaper subsystem shows still wallpapers on Wayland, without hardcoded paths or git pollution:
- **Backend Orchestrator (`theme/wallpaper.py`):**
  - **Dynamic Media Discovery:** Finds images (`.png`, `.jpg`, `.webp`), GIFs and videos (`.mp4`, `.webm`, `.mkv`) in `~/Wallpapers`. The desktop shows still pictures: PNG and JPEG as they are, one full-size frame of anything else (cached as `~/.cache/theme/wallpapers/NAME.still.jpg`). What moves is listed with `still: true` and badged "Still frame". `--list --wait` first waits until files being copied have stopped changing.
  - **Showing it:** `swaybg` draws one picture per screen and nothing more, which costs far less memory than a daemon that keeps frames for transitions (about 45 MB against 300 MB on a 4K screen and an ultrawide). `wallpaper.py` starts it through `niri msg action spawn`, so a shell reload never touches it, and keeps its PID in `$XDG_RUNTIME_DIR/iro-wallpaper.pid` to replace it. At login `--start` asks the shell to fade the saved wallpaper in over niri's background, black like the login screen (`qs ipc call wallpaper start PICTURE`), asking again for up to 3 s while the shell loads; with no shell, or a swaybg already running, it shows it directly. On startup and reload the chassis fades in while settling from `Motion.scaleIntro` to its size; a login fade waits for it, and takes `durShellFade` instead of `durWallpaper`. Both fades start only once their windows have been drawn. A screen whose login screen runs at another refresh rate than niri goes black while it re-syncs, and these fades play unseen: give the console niri's modes with `video=` kernel options.
  - **The fade (`WallpaperFade.qml`, a singleton):** swaybg can't fade. On a click the Wallpaper page starts the fade itself and saves with `wallpaper.py --set PATH --shown`; `--set` from anywhere else asks the shell (`qs ipc call wallpaper change PICTURE`). The shell opens a cover with the new picture on each screen on the **background** layer, above the old swaybg, fades it in over `Motion.durWallpaper`, starts a swaybg with the same picture (`--show`, which stops every other swaybg it started) and then closes the cover. Every handoff is between identical pictures, so none can flash, and since niri's blur reads only the background layer, blurred windows fade along. While the shell runs, only it starts swaybg, so changes can't race: one asked for during a fade follows it. Without a shell, `--set` swaps directly.
  - **One change at a time:** from a click until `wallpaper.py --set` has exited (saved, blurred, re-themed) and the shell's fade has had `Motion.durWallpaper`, the page takes no new pick, and the other cards fade to 60%. A picture tried meanwhile is shown once it's done.
  - **The overview backdrop (`Backdrop.qml`):** a blurred copy, `~/.cache/theme/wallpaper_blur.jpg`, made after each change, shown behind niri's overview on the background layer (`place-within-backdrop`). One change reloads it up to three times (state.json, `wallpaper.py`, theme.json), and an `Image` that reloads is blank until it has decoded, so it has two: the new one loads behind and fades in over `Motion.durSlow`, then the old one is let go.
  - **Copies cut to the screens:** a picture bigger than what "fill" shows on the screens (read from niri) is shown from a JPEG cut and scaled to that, `~/.cache/theme/wallpapers/NAME.WxH.screen.jpg`, so it decodes quickly. The scan lists it as `display`; missing copies are made afterwards in the background (`--prepare`), and until then the original is shown.
  - **Thumbnails:** `ffmpeg` makes them in `~/.cache/theme/wallpapers/`: a frame of each video, and for PNG and JPG a 540 × 304 copy (`NAME.thumb.jpg`, made in the background by `--prepare` after a scan), so the gallery never unpacks 4K originals: 26 pictures went from about 2 s to under 0.1 s. Until a thumbnail exists, the card shows the picture itself; one older than its picture isn't used.
  - **Dominant Accent Color Extraction:** `extract_accent_color(path)` extracts the dominant vibrant hue via lightweight `ffmpeg` RGB sampling and perceptual hue clustering.
  - **Auto-Retheming Integration:** When `auto_accent` or `auto_look` is active in `state.json`, `set_wallpaper(path)` triggers desktop-wide re-theming (`apply.py --extract-accent --keep-auto-accent`) once the wallpaper is shown. If it can't be shown, nothing is saved or re-themed.
  - **Zero Git Pollution:** Runtime state stored in `~/.cache/theme/state.json` with symlink `~/.cache/theme/active-wallpaper`.
- **Frontend UI (`components/GeneralPage.qml` & `WallpaperPage.qml`):**
  - **Auto-Accent Toggle Card (`GeneralPage.qml`):** Dedicated toggle card with `󰸉` icon, title, description, and an iOS/macOS-style sliding toggle switch animated with `Motion.easeSpring`.
  - **Mode Indicator Badge:** Header displays `AUTO (WALLPAPER)` in the active accent color when enabled or `MANUAL` when disabled.
  - **Automatic rescan:** `WallpaperLibrary.qml` (made by the page, and by any layout's own picker) holds the list, the active one and choosing one; it watches the folder with a `FolderListModel` and scans after every change and whenever the page opens; Rescan is a fallback. `ScriptModel` keeps the cards that are still there.
  - **Gallery (`WallpaperPage.qml`):** Two columns of previews; the active one has an accent outline and a check, and the page opens scrolled to it. Videos are marked "Still frame", since the daemon only draws images.
  - **Responsive Gallery Grid:** Scrollable card grid with thumbnail previews, format badges, accent selection ring, and click-to-apply.
  - **Folder Integration:** One-click launcher to open `~/Wallpapers` in Nautilus.
  - **Tabs (`wallpaper/Tabs.qml`):** Downloaded, Find, Seen and Favorites, as underline tabs with counts.
  - **Find (`wallpaper/SearchView.qml`):** one tab for both online sources. The source is a menu at the start of the search field (Wallhaven, the default, or Bing; `page.source`). With Bing, the field shows a note instead of taking words, Wallhaven's chips and results fade out and `BingView` fades in under the field. More like this goes back to Wallhaven. The source is saved with the tab (Where you were).
  - **Stars and trash:** on hover, a card of a wallpaper you have shows a star (`StarButton.qml`) and a trash button (`TrashButton.qml`); a starred one keeps its star. Stars are kept by file name in `~/.config/dotfiles/wallpaper-favorites.json`, newest first, and the Favorites tab shows the starred ones still in the folder. Only wallpapers you have can be starred. The trash is `gio trash` (the file manager can bring it back), never for the wallpaper in use, and takes the star too.

### 6.5 Wallhaven search (`theme/wallhaven.py`, `components/wallpaper/`)
Find on the Wallpaper page, with Wallhaven as its source, finds pictures on [Wallhaven](https://wallhaven.cc/help/api) and downloads one into `~/Wallpapers` in a click.
- **Safe for work only:** no API key; every search asks for `purity=100`, and a download asks Wallhaven again about that picture and refuses anything else. Pictures come only from `w.wallhaven.cc`, saved as `wallhaven-ID.jpg` or `.png` (written whole, then renamed, so the gallery never sees half of one). One that is there already is not downloaded again.
- **What it searches:** by default, the most liked pictures at least as big as the biggest screen. The size comes from niri's modes in real pixels (`wallhaven.py --atleast screens`), not from Qt, which can round a scale like 1.75 up to 2 and ask for more than the screen has. The filters are a menu behind the sliders icon at the end of the search field, one row each with what it's set to; a row opens that filter's own menu in the same place, with a way back to the list. The icon shows a dot while any filter narrows the search, and only then a row of chips opens under the field: one per filter that narrows it (a click clears it), Reset and the count of pictures. The filters: Sort (most liked, latest, relevance to the words, top of the week, month or year, random, most viewed), Category (Subjects and Styles: one Wallhaven tag each, and with typed words a picture needs all of them), Kind (general, anime, people; several at once), Color (Wallhaven's 29), Shape (any, fits my screens, 16:9, 21:9, 32:9, portrait), Size (big enough for my screens, any size). Typing searches once it pauses for 0.7 s, and `-word` leaves a word out: Wallhaven allows 45 requests a minute. More pages load as the end of the results comes into view; placeholders pulse where pictures are coming. The grid (`ResultGrid.qml`) is a `GridView`: only the cards within a screen of the view exist, so a long search stays quick; it measures how far down it is from `originY`, which moves as pictures come.
- **Installed and in use:** a result you have shows "✓ Installed", the one on the desktop "✓ In use", known from the gallery's `wallhaven-ID` files.
- **The look over a picture (`LookOverlay.qml`):** each card in the gallery shows a small window (its surface, a line of text, a button) in the colors that picture would give: the saved accent, darkness and color step, and the wallpaper's own only where Colors follows it (Match wallpaper on Accent or Look). Where one follows, a picture not yet measured shows none rather than the wrong colors. Pictures are measured once by `wallpaper.py --prepare`. Find's preview shows none: measured from a site's thumbnail, a picture near the color cutoff could promise colors the downloaded file doesn't give.
- **Preview (`PreviewDialog.qml`):** a click opens the picture big over the whole Settings dialog: the small picture at once, the full one fading in over it. Try (downloads it into `~/.cache/theme/wallhaven-try` and changes the desktop as a pick does, without joining the gallery; `wallpaper.py` keeps the last 6 tried, never the one shown, and one tried again is the newest), Download (into `~/Wallpapers` only, the desktop stays; one being tried is moved there, and its new place is saved without a second fade), Use it for one you have, Close, More like this (Wallhaven's `like:ID`, which takes no other words; picking a category ends it), See it full screen and, for one you have, Star. Under the picture, the last 6 seen, the one shown outlined: a click shows that one without reordering them. Escape closes it first, then an open filter menu, then Settings.
- **See it full screen:** Settings fades away and the picture covers the whole screen, cropped as the desktop would show it (the small picture at once, the full one over it), with one line: "Click or press Esc to come back". It covers windows and niri's blur, so it shows a picture before it's tried.
- **Seen:** every picture opened in the preview, newest first, up to 30, in `~/.cache/theme/wallhaven-seen.json`, as the search described it. The Seen tab, between Find and Favorites, shows them as Find does; it folds in with the first (a tab with `hidden` keeps its place in `Tabs.qml` and folds away).
- **Where you were:** Settings exits once closed, so as it closes the Wallpaper page saves its tab and Find's source, the search (words, filters, seed, the results loaded and how far down they were scrolled) and the picture open in the preview to `~/.cache/theme/wallpaper-page.json` (`remember`, a blocking FileView write). The next Settings within the hour reads it once (`resume`): the search comes back without asking Wallhaven again, and if it was closed on the Wallpaper page and no other page is asked for, it opens there, with that preview. A failed search keeps only its words and filters.
- **Tests:** `tests/test_wallhaven.py` and `tests/test_bing.py` never reach the network; in `tests/qml/run.py` the stand-in `python3` answers searches from `wallhaven-pageN.json` and a stand-in `gio` handles the trash.

### 6.6 Bing's picture of the day (`theme/bing.py`, `components/wallpaper/BingView.qml`)
Find, with Bing as its source, shows Bing's picture of the day for the last 15 days: all there is, since Bing answers 8 days a request and nothing past `idx=8`. It asks once per Settings, when Bing is first shown (`bing.py list`, market `en-US`, two requests). The newest is big, with its title, its day and the photographer's credit; the days before are in three columns, each with its day (Today, Yesterday, then the date) and title. Bing licenses them as wallpapers only, so the preview keeps the credit where Wallhaven's shows the size.
- **One preview for both:** a Bing picture's id is `bing-NAME` (Bing's own `OHR.NAME`, such as `FourGait_EN-US3037551528`), which no Wallhaven id can be. From it the Wallpaper page picks the script (`scriptFor`) and the file (`fileStem`): Try, Download, Use it, Seen, Star and the look over the picture work as for Wallhaven, and the file is `~/Wallpapers/bing-NAME.jpg`. More like this is Wallhaven's alone. Tried pictures share `~/.cache/theme/wallhaven-try`.
- **Only from Bing:** a download is rebuilt from the id (`www.bing.com/th?id=OHR.NAME_UHD.jpg`, 3840 × 2160), never from an address in the answer, and kept only if it is a JPEG.

---

## 7. Sidebar Layout

```text
色            KanjiLauncher      anchored to the top
12 06        VerticalClock      under the kanji
⏮ ▣ ▮▮ ⏭     MediaPlayer        under the clock, always shown, one fixed size
   ·
▮ ▪ ▪        Workspaces          centred on the whole sidebar, clamped between
   ·                             the media capsule and the bottom cluster
▢ ▢ / ▢ ▢ ▢ / ⏻  bottom cluster  Bluetooth + network, then volume, notifications,
                                brightness, then power
```

- **Only the workspaces change size.** The kanji, clock, media capsule and bottom cluster keep one size whatever plays or happens.
- **Media capsule:** always there. With no player it shows the music-note placeholder in place of the cover, and previous and next are muted and do nothing (also when the player says it can't go back or forward). The sound's bars sit between the cover and next; see §6.1.
- **Workspaces placement:** the preset (`presets/frame/Preset.qml`) centres the capsule on the *whole* sidebar height, so it doesn't move when anything else changes, and clamps it to stay at least 12px (`margin`) below the media capsule and above the bottom cluster. It shifts only when it would cross one of them. Its height animates, so it grows and shrinks from its centre.
- **Short screens:** `shell.qml` gives `Workspaces` the room between the two margins as `maxHeight`. When the pills don't fit, their gap shrinks from 10px (`fullGap`) to as little as 6px (`minGap`), animated, and comes back when there is room. At 720 logical px tall (a 1080p laptop at 150%) this keeps 6 workspaces clear of both neighbours.
- **No focused app.** The sidebar used to show the focused window's icon and name. Niri's focus border already shows which window is focused, so it was removed.
- **Workspace pill lifecycle:** `Workspaces.qml` diffs niri's list into its `ListModel` *in place* (`remove` / `insert` / `move` only what changed) and renders it with a non-interactive `ListView` (`spacing: 0`; each delegate owns its *slot*: pill + gap).
  - **New workspace:** an `appear` property animates 0 → 1 (340ms, soft `OutBack`). It scales the slot height, so the space opens smoothly, and the dot scales and fades in with it.
  - **Workspace dies:** `appear` animates 1 → 0 (240ms, `InOutCubic`) while `ListView.delayRemove` keeps the delegate alive. The dot shrinks and fades as its slot collapses, so when a workspace *in the middle* dies, every pill below glides up instead of jumping. (A fade-only exit was tried: it leaves the pills below to snap up 20px once the fade ends.)
  - **Reorder** (`move-workspace-up/down`): `move` / `moveDisplaced` slide pills to their new slots.

  Gotchas:
  - Never `clear()` and re-append the model. That recreates every delegate, and pills just pop.
  - Animate the delegate's own properties, not only `add`/`remove` view transitions. A 10px dot scaling in is invisible if its slot appears instantly.
  - The `ListView` is taller than its content (`height: max(contentHeight, 2000)`). ListView only instantiates delegates inside its viewport, so a pill appended at the end would otherwise be created after the resize and skip its animation.
  - `ready` is set by a 400ms `Timer` after the first list arrives. `Qt.callLater` runs before the delegates exist, so startup pills would still animate.
  - Don't declare a property named `gap` on the `Workspaces` instance in `shell.qml`: it shadows the component's own pill gap.

### 7.1 Niri state

1. **`components/Niri.qml` (singleton)** runs one `niri msg --json event-stream` for the whole shell and mirrors `windows` / `workspaces` by id. Objects are always *reassigned*, never mutated in place, so QML bindings re-evaluate. If the stream exits, it reconnects after 1s; niri replays full state on connect.
   Handled events: `WorkspacesChanged`, `WorkspaceActivated`, `WorkspaceActiveWindowChanged`, `WorkspaceUrgencyChanged`, `WindowsChanged`, `WindowOpenedOrChanged`, `WindowClosed`, `WindowFocusChanged`, `WindowUrgencyChanged`.

---

## 8. Notification Daemon & Notification Center

The desktop incorporates an integrated, zero-dependency notification daemon built using Quickshell's native D-Bus services:

### 8.1 Architecture & Services
1. **D-Bus Server (`components/Notifications.qml`)**:
   - Registers as the system notification server under `org.freedesktop.Notifications`.
   - Supports Desktop Notifications Specification v1.2 (`actions`, `body`, `body-markup`, `body-images`, `body-hyperlinks`, `persistence`).
   - Automatically tracks persistent notifications in `trackedNotifications`.
   - Manages Do Not Disturb (DND) state via `PersistentProperties`.
2. **Action Cluster Bell Integration (`components/ActionCluster.qml`)**:
   - Clicking the bell icon toggles the Notification Center popover.
   - Shows active unread indicator badge (dot or pill count) when unread notifications are queued.
   - Switches icon to `"󰂛"` and mutes badges when Do Not Disturb is enabled.
   - Turns `accentColor` while the Notification Center is open.
3. **The inbox (`components/pages/InboxPage.qml`)**, the island's inbox tab and, beside the side bar, the bell's popover:
   - A card per notification, newest first; its actions as pills (the default one is a click on the card).
   - Do Not Disturb and Clear All in its header. In the island, the tray under it; beside the side bar the tray is on the bar.
   - A sender's text is plain everywhere (summary, actions, app names), and the body keeps only `Notifications.safeMarkup`'s tags: nothing a notification names is fetched from the web.
4. **Heads-Up Toasts (`components/NotificationToasts.qml`)**:
   - Transient overlay window at the top middle of the desktop for incoming alerts, on the blurred-wallpaper glass (see Glass above).
   - Centred as the launcher is: in the middle of the desktop inside the frame (the left bar is wider than the right frame), or of the screen while a fullscreen window shows there (`Niri.fullscreenOn(screen)`: the active window of the screen's active workspace fills the screen; niri has no fullscreen flag, and a maximized window fills only the desktop). The toasts decide when the first of a stack comes, so a stack that shows never moves; the launcher follows at once.
   - Smooth entrance and exit animations with progress countdown timer.
   - Hovering pauses dismissal timer.
   - Silenced automatically when Do Not Disturb is active.
5. **IPC Endpoints (`qs ipc call notifications <cmd>`)**:
   - `toggle`: Toggle Notification Center popover.
   - `open` / `close`: Open or close the popover.
   - `clear`: Dismiss all active notifications.
   - `dnd`: Toggle Do Not Disturb mode.


