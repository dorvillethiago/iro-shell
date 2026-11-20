# QuickShell Desktop Chassis & Sidebar

[QuickShell](https://github.com/quickshell-mirror/quickshell) is a lightweight, Qt Quick/QML-based desktop shell for Wayland. In this rice, QuickShell is not just a status bar—it forms a **complete 4-sided hardware chassis** enclosing the desktop viewport and sidebar into a single continuous visual canvas.

---

## 1. High-Level Architecture

```
┌────────────────────────────────────────────────────────────────────────┐
│ QuickShell Unified Chassis (WlrLayer.Top, exclusionMode: Ignore)        │
│ ┌───────────┬────────────────────────────────────────────────────────┐ │
│ │           │  [Top Aesthetic Chassis Frame]                         │ │
│ │  道 Kanji │  y=0 to y=pad, Inner Cutout Arc begins at y=pad+cornerR│ │
│ │  (Launcher├────────────────────────────────────────────────────────┤ │
│ │   Trigger)│                                                        │ │
│ │           │                                                        │ │
│ │  Work-    │               HOLLOW CENTER CUTOUT                     │ │
│ │  space    │        (Region.Subtract passes mouse clicks)           │ │
│ │  Pills    │                                                        │ │
│ │  (Dynamic │    • mpvpaper Live Wallpaper visible underneath        │ │
│ │   Niri    │    • Tiled windows scroll and maximize inside frame    │ │
│ │   Stream) │    • Zero input latency to underlying apps             │ │
│ │           │                                                        │ │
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

### 5.4 Dynamic Niri Workspace Event Stream
QuickShell tracks active and urgent workspaces via Niri's JSON event stream:
```qml
Process {
    id: wsStream
    command: ["niri", "msg", "--json", "event-stream"]
    running: true
    stdout: SplitParser {
        onRead: data => {
            let evt = JSON.parse(data);
            if (evt.WorkspacesChanged) {
                // Filter workspaces matching this monitor
                let myWs = evt.WorkspacesChanged.workspaces.filter(w => w.output === win.screen.name);
                // Update wsModel...
            }
        }
    }
}
```
This ensures workspaces on the 4K TV and Ultrawide monitor are rendered exclusively on their respective physical screens.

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
│   ├── AudioVisualizer.qml # Live 4-band PipeWire audio spectrum visualizer
│   ├── VerticalClock.qml   # HH over MM stacked vertical clock
│   └── ActionCluster.qml   # Radial Theme, Settings, and Power action buttons
└── scripts/
    └── audio-spectrum.py   # Low-overhead PipeWire monitor GStreamer pipeline
```

### 6.1 Audio Visualizer Architecture
Rather than requiring heavyweight C++ plugins or unmaintained external packages, the audio visualizer utilizes GStreamer with PipeWire's default monitor audio sink:

1. **GStreamer Spectrum Streamer (`scripts/audio-spectrum.py`)**:
   ```python
   pulsesrc device=@DEFAULT_MONITOR@ ! audioconvert ! audioresample ! spectrum bands=4 threshold=-55 interval=40000000 ! fakesink
   ```
   Outputs 4 normalized floats `[0.00 - 1.00]` representing bass, low-mid, mid-high, and treble on `stdout` every 40ms (~25 FPS).
2. **QML Consumer (`components/AudioVisualizer.qml`)**:
   Spawns `audio-spectrum.py` via `Quickshell.Io.Process` and consumes lines via `SplitParser`.
3. **Smooth Visual Dynamics**:
   - **Vertical Bars**: 4 vertical pill bars (3px width, 2.5px gap; 19.5px total width) side-by-side, perfectly centered above the clock.
   - **Auto-Hide When Inactive**: Fades completely to `opacity: 0` (`visible: false`) when silence is detected for 800ms, preserving clean negative space in the chassis without shifting adjacent widgets.
   - **Active State**: Fades in with `themeData.accent` and bounces up to 18px tall using 65ms `Easing.OutQuad` animations.
   - **Interaction**: Clicking toggles mute on the default audio sink via `wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle`.
