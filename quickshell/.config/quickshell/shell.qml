pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "components"

ShellRoot {
    id: root

    // Reactive Theme Connection (reloads on ~/.cache/theme/theme.json changes)
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            root.reloadTheme();
            root.reloadBackdrop();
        }
        onLoaded: root.applyTheme()
    }

    // Reactive State Connection (watches ~/.cache/theme/state.json for wallpaper updates)
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/state.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            root.reloadBackdrop();
        }
    }

    // Direct IPC endpoint for Backdrop reload
    IpcHandler {
        target: "backdrop"

        function reload(): void {
            root.reloadBackdrop();
        }
    }

    // wallpaper.py asks for the fade to a picture; see WallpaperFade.qml
    IpcHandler {
        target: "wallpaper"

        function change(picture: string): void {
            WallpaperFade.change(picture);
        }

        // At login, before any swaybg: fades in from black.
        function start(picture: string): void {
            WallpaperFade.start(picture);
        }
    }

    // For the lock screen, which is another process: who sent notifications, never their text.
    IpcHandler {
        target: "lock"

        function notices(): string {
            return Notifications.summary();
        }
    }

    // Direct IPC endpoint for external scripts (e.g. apply.py)
    IpcHandler {
        target: "theme"

        function reload(): void {
            root.reloadTheme();
        }
    }

    // Direct IPC endpoint for Motion Animation Speed
    IpcHandler {
        target: "motion"

        function setSpeed(val: string): void {
            Motion.setSpeed(val);
        }

        function reload(): void {
            Motion.reloadFromTheme();
        }
    }

    // Direct IPC endpoint for Application Launcher toggle
    IpcHandler {
        target: "launcher"

        function toggle(): void {
            sidebarPopovers.close();
            appLauncher.toggle();
        }

        function open(): void {
            sidebarPopovers.close();
            appLauncher.open();
        }

        function close(): void {
            appLauncher.close();
        }
    }

    // Direct IPC endpoint for Settings Dialog toggle
    IpcHandler {
        target: "settings"

        function toggle(): void {
            sidebarPopovers.close();
            settingsDialog.toggle();
        }

        function open(): void {
            sidebarPopovers.close();
            settingsDialog.open();
        }

        function openTab(tab: string): void {
            sidebarPopovers.close();
            settingsDialog.open(null, tab);
        }

        function createWebApp(): void {
            sidebarPopovers.close();
            settingsDialog.openCreateWebApp();
        }

        function close(): void {
            settingsDialog.close();
        }
    }

    // Backwards-compatible IPC endpoint for Appearance Dialog toggle
    IpcHandler {
        target: "appearance"

        function toggle(): void {
            sidebarPopovers.close();
            settingsDialog.toggle();
        }

        function open(): void {
            sidebarPopovers.close();
            settingsDialog.open();
        }

        function openTab(tab: string): void {
            sidebarPopovers.close();
            settingsDialog.open(null, tab);
        }

        function createWebApp(): void {
            sidebarPopovers.close();
            settingsDialog.openCreateWebApp();
        }

        function close(): void {
            settingsDialog.close();
        }
    }

    // Settings runs apart from the shell and opens later than the shell asked: it says when,
    // so the dimming goes above it, as it does above everything that opens.
    IpcHandler {
        target: "dimming"

        function raise(): void {
            BrightnessState.surfaceOpened();
        }
    }

    // Settings runs apart from the shell; what it shows of the shell's services it asks here.
    IpcHandler {
        target: "services"

        function error(): string {
            return SystemServices.error;
        }
    }

    // The calendar, where the layout has one (Frame)
    IpcHandler {
        target: "calendar"

        function toggle(): void {
            Frame.handle("calendar", "toggle");
        }

        function open(): void {
            Frame.handle("calendar", "open");
        }

        function close(): void {
            Frame.handle("calendar", "close");
        }
    }

    // Opens the power dialog, alone.
    function openPower(screen): void {
        sidebarPopovers.close();
        settingsDialog.close();
        appLauncher.close();
        powerDialog.open(screen);
    }
    function togglePower(screen): void {
        if (powerDialog.isOpen) powerDialog.close();
        else openPower(screen);
    }

    // Direct IPC endpoint for the power dialog
    IpcHandler {
        target: "power"

        function toggle(): void {
            root.togglePower();
        }

        function open(): void {
            root.openPower();
        }

        function close(): void {
            powerDialog.close();
        }
    }

    // The hub (Mod+S), where the layout has one (Frame): on the screen with the focused workspace.
    IpcHandler {
        target: "hub"

        function toggle(): void {
            Frame.handle("hub", "toggle");
        }

        function open(): void {
            Frame.handle("hub", "open");
        }

        function close(): void {
            Frame.handle("hub", "close");
        }
    }

    // Direct IPC endpoint for Audio popover & controls
    IpcHandler {
        target: "audio"

        function toggle(): void {
            sidebarPopovers.toggleAudio();
        }

        function open(): void {
            sidebarPopovers.openAudio();
        }

        function close(): void {
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for the internet popover
    IpcHandler {
        target: "network"

        function toggle(): void {
            sidebarPopovers.toggleNetwork();
        }

        function open(): void {
            sidebarPopovers.openNetwork();
        }

        function close(): void {
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for the Bluetooth popover
    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            sidebarPopovers.toggleBluetooth();
        }

        function open(): void {
            sidebarPopovers.openBluetooth();
        }

        function close(): void {
            sidebarPopovers.close();
        }
    }

    IpcHandler {
        target: "brightness"

        function toggle(): void {
            sidebarPopovers.toggleBrightness();
        }

        function open(): void {
            sidebarPopovers.openBrightness();
        }

        function close(): void {
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for Notifications toggle & management
    IpcHandler {
        target: "notifications"

        function toggle(): void {
            sidebarPopovers.toggleNotifications();
        }

        function open(): void {
            sidebarPopovers.openNotifications();
        }

        function close(): void {
            sidebarPopovers.close();
        }

        function clear(): void {
            Notifications.dismissAll();
        }

        function dnd(): void {
            Notifications.toggleDnd();
        }
    }

    Component.onCompleted: {
        SystemServices.begin();
        Quickshell.watchFiles = true;
        applyTheme();
        reloadBackdrop();
        // Touch Notifications singleton to initialize D-Bus server at startup
        let _ = Notifications.count;
    }

    FontLoader {
        id: cjkFont
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }

    FontLoader {
        id: nerdFont
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    }

    property var themeData: ({
        "container_radius": 16,
        "window_radius": 16,
        "outer_padding": 14,
        "internal_padding": 12,
        "sidebar_width": 50,
        "chassis_opacity": 0.92,
        "background": Defaults.background,
        "border": Defaults.border,
        "accent": Defaults.accent,
        "auto_accent": false,
        "foreground": Defaults.foreground,
        "foreground_muted": Defaults.foregroundMuted,
        "urgent": Defaults.urgent,
        "anim_speed": 1.0
    })

    // Dynamic Overview Backdrop source state (refreshes on wallpaper change)
    property double backdropEpoch: Date.now()
    readonly property string backdropSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_blur.jpg?v=" + backdropEpoch
    // The glass of the frame and the cards: the wallpaper blurred as the Blur setting asks, and
    // as it is with the blur off (wallpaper.py --glass), never the windows under them.
    readonly property string glassSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_glass.jpg?v=" + backdropEpoch

    function reloadBackdrop(): void {
        backdropEpoch = Date.now();
    }

    // Reading is asynchronous: themeFile.onLoaded calls applyTheme() when it's done.
    function reloadTheme(): void {
        themeFile.reload();
    }

    function applyTheme(): void {
        try {
            const raw = themeFile.text();
            if (raw && raw.trim().length > 0) {
                root.themeData = JSON.parse(raw);
                if (root.themeData && root.themeData.anim_speed !== undefined) {
                    Motion.setSpeed(root.themeData.anim_speed);
                }
            }
        } catch (e) {
            // retain existing themeData
        }
    }

    // How strong the floating cards' shadows are: the frame's (Appearance > Shadows).
    Binding { target: Shadow; property: "chosen"; value: root.themeData.frame_shadow ?? "off" }

    onThemeDataChanged: {
        if (root.themeData && root.themeData.anim_speed !== undefined) {
            Motion.setSpeed(root.themeData.anim_speed);
        }
    }

    // Settings: its own process, started on demand (SettingsApp.qml, settings.qml)
    SettingsApp {
        id: settingsDialog
    }

    // Application Launcher Modal Dialog
    AppLauncher {
        id: appLauncher
        themeData: root.themeData
        glassSource: root.glassSource
        settingsTabs: settingsDialog.tabs
        onSettingsRequested: tab => settingsDialog.open(appLauncher.targetScreen, tab)
    }

    PowerDialog {
        id: powerDialog
        themeData: root.themeData
    }

    // Asks for the password when an app wants an admin action (the polkit agent)
    PolkitDialog {
        id: polkitDialog
        themeData: root.themeData
    }

    // Sidebar Popovers (Calendar, Notifications, Audio, Bluetooth, Brightness & Internet) Overlay
    SidebarPopovers {
        id: sidebarPopovers
        themeData: root.themeData
        glassSource: root.glassSource
    }

    // Floating Notification Toast Overlay (top middle of the desktop)
    NotificationToasts {
        id: notificationToasts
        themeData: root.themeData
        glassSource: root.glassSource
    }

    // The hub: each screen's right frame widens into a bar with Iro's actions and the apps' tray
    // icons (HubBar, in the chassis window below). One thing open at a time: the hub and the
    // other shell windows close each other (the layout's own panels through Frame.closePanels).
    Connections {
        target: HubState
        function onOpened() {
            sidebarPopovers.close();
            appLauncher.close();
            settingsDialog.close();
            if (powerDialog.isOpen) powerDialog.close();
        }
    }
    Connections {
        target: sidebarPopovers
        function onActivePopupChanged() {
            if (sidebarPopovers.activePopup !== "") Frame.closePanels();
        }
    }
    Connections {
        target: appLauncher
        function onVisibleChanged() {
            if (appLauncher.visible) Frame.closePanels();
        }
    }
    Connections {
        target: powerDialog
        function onIsOpenChanged() {
            if (powerDialog.isOpen) Frame.closePanels();
        }
    }
    Connections {
        target: polkitDialog
        function onIsOpenChanged() {
            if (polkitDialog.isOpen) Frame.closePanels();
        }
    }

    // What opens lies above the dimming, so that has to be put on top again.
    readonly property string overlays: [settingsDialog, appLauncher, powerDialog, polkitDialog, sidebarPopovers, notificationToasts]
        .map(w => w.visible ? "open " + (w.screen?.name ?? "") : "").join()
    onOverlaysChanged: if (overlays.includes("open")) BrightnessState.surfaceOpened()

    // Variants supplies modelData; qmllint now and then fails to see that.
    // qmllint disable required
    // 0. Transparent Spacers: Reserve layer-shell exclusive zones so tiled windows respect the container
    Variants {
        id: spacerSets
        model: Quickshell.screens

        Spacers {
            required property var modelData
            screenTarget: modelData
        }
    }

    // Settings is told where its pages go on each screen, as the layout says (Frame.settingsArea)
    Variants {
        model: Quickshell.screens

        QtObject {
            required property var modelData
            readonly property var area: Frame.settingsArea(modelData?.name ?? "")
            onAreaChanged: settingsDialog.setArea(modelData?.name ?? "", area)
            Component.onCompleted: settingsDialog.setArea(modelData?.name ?? "", area)
        }
    }

    Variants {
        model: Quickshell.screens

        DimOverlay {
            required property var modelData
            screenTarget: modelData
        }
    }

    // 0.1 Static Blurred Wallpaper Backdrop for Niri Overview (Mod+O) and workspace transitions
    Variants {
        id: backdrops
        model: Quickshell.screens

        Backdrop {
            required property var modelData
            screenTarget: modelData
        }
    }

    // qmllint enable required

    // What the layout tells the rest of the shell (Frame.qml) needs the theme for its defaults
    Binding {
        target: Frame
        property: "themeData"
        value: root.themeData
    }

    // Visual Desktop Frame & Left Sidebar
    Variants {
        id: chassisWindows
        model: Quickshell.screens

        PanelWindow {
            id: win

            property var modelData
            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "shell-chassis"
            WlrLayershell.keyboardFocus: hubBar.open && HubState.by === "key" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Geometry constants dynamically derived from theme engine
            readonly property int pad: root.themeData.outer_padding ?? 14
            readonly property int sideWidth: root.themeData.sidebar_width ?? 50
            readonly property int cutoutX: sideWidth + pad
            readonly property int cutoutY: pad
            readonly property int cutoutW: Math.max(100, width - cutoutX - Math.round(hubBar.rightWidth + settingsSlot.width))
            readonly property int cutoutH: Math.max(100, height - pad * 2)
            readonly property int cornerR: root.themeData.container_radius ?? 16
            readonly property real chassisOpacity: Glass.opacity(root.themeData.chassis_opacity ?? 0.92, root.themeData.background ?? Defaults.background, false)
            readonly property Item frameShadow: frameShadowItem   // for the tests
            readonly property Item frameGlassShape: frameShape    // for the tests
            readonly property color chassisBg: {
                let base = Qt.color(root.themeData.background ?? Defaults.background);
                return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
            }

            // What this layout tells the rest of the shell about the screen (Frame.qml)
            QtObject {
                id: frameReport
                readonly property string screenName: win.screen?.name ?? ""
                readonly property var insets: ({ left: win.cutoutX, top: win.pad, right: win.pad, bottom: win.pad })
                readonly property var opening: ({ x: win.cutoutX, y: win.cutoutY, width: win.cutoutW, height: win.cutoutH, radius: win.cornerR })
                readonly property var settingsArea: settingsSlot.area
                function popoverAnchor(name: string): var {
                    return name === "calendar" ? { x: win.cutoutX, y: calendarSection.y, align: "top" }
                                               : { x: win.cutoutX, y: win.height - win.pad, align: "bottom" };
                }
                function closePanels(): void {
                    HubState.close();
                }
                function handle(target: string, action: string): bool {
                    if (target === "hub" && action === "toggle") HubState.toggle(screenName);
                    else if (target === "hub" && action === "open") HubState.open(screenName, "key");
                    else if (target === "hub" && action === "close") HubState.close();
                    else if (target === "calendar" && action === "toggle") sidebarPopovers.toggleCalendar();
                    else if (target === "calendar" && action === "open") sidebarPopovers.openCalendar();
                    else if (target === "calendar" && action === "close") sidebarPopovers.close();
                    else return false;
                    return true;
                }
                Component.onCompleted: Frame.attach(frameReport)
                Component.onDestruction: Frame.detach(frameReport)
            }

            // 1. Click-through Mask & Background Blur Setup
            Rectangle {
                id: maskCutout
                x: win.cutoutX
                y: win.cutoutY
                width: win.cutoutW
                height: win.cutoutH
                radius: win.cornerR
                visible: false
            }

            Rectangle {
                id: maskRoot
                anchors.fill: parent
                visible: false
            }

            mask: Region {
                item: maskRoot
                Region {
                    item: maskCutout
                    intersection: Intersection.Subtract
                }
                Region {
                    item: hubBar.menuCard.visible ? hubBar.menuCard : null
                    intersection: Intersection.Combine
                }
            }

            // 2. Animated Shell Canvas: on startup and reload, once the window has been drawn,
            // it fades in while settling from a little larger to its size. At login the
            // wallpaper fades in after it (WallpaperFade.chassisArriving).
            Item {
                id: shellCanvas
                property bool drawn: false
                anchors.fill: parent
                opacity: drawn ? 1.0 : 0.0
                scale: drawn ? 1.0 : Motion.scaleIntro
                Component.onCompleted: WallpaperFade.chassisArriving = true
                onDrawnChanged: arrived.start()

                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.durShellFade
                        easing.type: Motion.easeStandard
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Motion.durShellFade
                        easing.type: Motion.easeEmphasized
                    }
                }
                Timer {
                    id: arrived
                    interval: Motion.durShellFade
                    onTriggered: WallpaperFade.chassisArriving = false
                }

                Connections {
                    target: shellCanvas.Window.window
                    enabled: !shellCanvas.drawn
                    ignoreUnknownSignals: true
                    function onFrameSwapped() {
                        shellCanvas.drawn = true;
                    }
                }

                // The frame's soft shadow (Appearance > Shadows), under the frame, following the
                // opening as the hub's bar widens it.
                FrameShadow {
                    id: frameShadowItem
                    anchors.fill: parent
                    themeData: root.themeData
                    openX: win.cutoutX
                    openY: win.cutoutY
                    openW: win.cutoutW
                    openH: win.cutoutH
                    openR: win.cornerR
                }

                // The frame's glass: the blurred wallpaper (root.glassSource), cut to the frame, so it fades in with it
                // (see WallpaperGlass; niri's blur can't fade).
                ChassisCutout {
                    id: frameShape
                    // 1 px short of the opening: on the frame's soft edge pixels the bright
                    // picture showed as a light ring
                    cutoutX: win.cutoutX - 1
                    cutoutY: win.cutoutY - 1
                    cutoutW: win.cutoutW + 2
                    cutoutH: win.cutoutH + 2
                    cornerR: win.cornerR + 1
                    chassisBg: "white"
                    visible: false
                    layer.enabled: true
                }
                Item {
                    objectName: "frameGlass"
                    anchors.fill: parent
                    visible: root.glassSource !== ""
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: frameShape
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                    Image {
                        anchors.fill: parent
                        source: root.glassSource
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        retainWhileLoading: true
                    }
                }

                // The Solid Chassis with the Hollow Desktop Cutout
                ChassisCutout {
                    cutoutX: win.cutoutX
                    cutoutY: win.cutoutY
                    cutoutW: win.cutoutW
                    cutoutH: win.cutoutH
                    cornerR: win.cornerR
                    chassisBg: win.chassisBg
                }

                // Subtle 1px Desktop Container Chassis Border
                Rectangle {
                    id: chassisBorder
                    x: win.cutoutX
                    y: win.cutoutY
                    width: win.cutoutW
                    height: win.cutoutH
                    radius: win.cornerR
                    color: "transparent"
                    border.color: root.themeData.border ?? Defaults.border
                    border.width: 1

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                // The battery: the outline's bottom lights up with the charge
                BatteryEdge {
                    cutoutX: win.cutoutX
                    cutoutY: win.cutoutY
                    cutoutW: win.cutoutW
                    cutoutH: win.cutoutH
                    cornerR: win.cornerR
                    pad: win.pad
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                    accentColor: root.themeData.accent ?? Defaults.accent
                    urgentColor: root.themeData.urgent ?? Defaults.urgent
                    backgroundColor: root.themeData.background ?? Defaults.background
                    borderColor: root.themeData.border ?? Defaults.border
                }

                // The room for Settings' pages, beside the hub's bar
                SettingsSlot {
                    id: settingsSlot
                    x: win.width - hubBar.rightWidth - width
                    y: win.pad
                    height: win.height - win.pad * 2
                    open: settingsDialog.panelOut && settingsDialog.panelScreen === (win.screen?.name ?? "")
                    snap: hubBar.snap
                    openRight: win.width - hubBar.openWidth
                }

                // The hub: the right frame, widening into a bar (HubBar.qml)
                HubBar {
                    id: hubBar
                    anchors.fill: parent
                    screenName: win.screen?.name ?? ""
                    themeData: root.themeData
                    glassSource: root.glassSource
                    settingsOpen: settingsSlot.open
                    besideGrow: settingsSlot.grow
                    onSettingsRequested: {
                        sidebarPopovers.close();
                        settingsDialog.toggle(win.screen);
                    }
                }

                // The Left Sidebar
                Item {
                    id: sidebar
                    x: 0
                    y: 0
                    width: win.cutoutX
                    height: win.height

                // Top: Kanji 色 (iro, "color"; opens the launcher)
                KanjiLauncher {
                    id: topSection
                    width: parent.width
                    height: win.pad * 2
                    anchors.top: parent.top
                    anchors.topMargin: win.pad
                    fontFamily: cjkFont.name
                    accentColor: root.themeData.accent ?? Defaults.accent
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    onRequested: {
                        sidebarPopovers.close();
                        appLauncher.toggle(win.screen);
                    }
                }

                // Under the kanji: Calendar & Clock Capsule Widget
                VerticalClock {
                    id: calendarSection
                    width: parent.width
                    height: implicitHeight
                    anchors.top: topSection.bottom
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                    accentColor: root.themeData.accent ?? Defaults.accent
                    surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                    borderColor: root.themeData.border ?? Defaults.border
                    cornerRadius: root.themeData.container_radius ?? 16
                    capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                    isOpen: sidebarPopovers.activePopup === "calendar"
                    onCalendarRequested: sidebarPopovers.toggleCalendar(win.screen)
                }

                // Under the clock: the media capsule, always the same size
                MediaPlayer {
                    id: mediaCapsule
                    anchors.top: calendarSection.bottom
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                    cornerRadius: root.themeData.container_radius ?? 16
                    surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                    borderColor: root.themeData.border ?? Defaults.border
                    accentColor: root.themeData.support_color ?? root.themeData.accent ?? Defaults.accent   // the support color
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                }

                // Middle: the workspaces, centred on the whole sidebar so they stay put when
                // anything else changes, and kept 12px clear of the media capsule and the
                // bottom cluster. Their height animates, so the capsule grows from its centre.
                // On a short screen the pills move closer rather than crossing either one.
                Workspaces {
                    id: workspacesSection
                    readonly property real margin: 12
                    readonly property real minY: mediaCapsule.y + mediaCapsule.height + margin
                    readonly property real maxY: bottomSection.y - margin - height
                    width: parent.width
                    height: implicitHeight
                    maxHeight: bottomSection.y - margin - minY
                    y: Math.max(minY, Math.min(maxY, (sidebar.height - height) / 2))
                    screenName: win.screen.name
                    accentColor: root.themeData.accent ?? Defaults.accent
                    urgentColor: root.themeData.urgent ?? Defaults.urgent
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                    surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                    borderColor: root.themeData.border ?? Defaults.border
                    cornerRadius: root.themeData.container_radius ?? 16
                    capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                }

                // Bottom: Action Icons Capsules
                Column {
                    id: bottomSection
                    width: parent.width
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.pad
                    spacing: 12

                    // Action Icons Cluster (Quick actions capsule + Power below)
                    ActionCluster {
                        anchors.horizontalCenter: parent.horizontalCenter
                        accentColor: root.themeData.accent ?? Defaults.accent
                        supportColor: root.themeData.support_color ?? root.themeData.accent ?? Defaults.accent
                        fgColor: root.themeData.foreground ?? Defaults.foreground
                        mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                        urgentColor: root.themeData.urgent ?? Defaults.urgent
                        surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                        borderColor: root.themeData.border ?? Defaults.border
                        cornerRadius: root.themeData.container_radius ?? 16
                        capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                        isAudioOpen: sidebarPopovers.activePopup === "audio"
                        isPowerOpen: powerDialog.isOpen
                        isNotificationsOpen: sidebarPopovers.activePopup === "notifications"
                        isBluetoothOpen: sidebarPopovers.activePopup === "bluetooth"
                        isNetworkOpen: sidebarPopovers.activePopup === "network"
                        onNetworkRequested: sidebarPopovers.toggleNetwork(win.screen)
                        onBluetoothRequested: sidebarPopovers.toggleBluetooth(win.screen)
                        onAudioRequested: sidebarPopovers.toggleAudio(win.screen)
                        onNotificationsRequested: sidebarPopovers.toggleNotifications(win.screen)
                        isBrightnessOpen: sidebarPopovers.activePopup === "brightness"
                        output: win.screen?.name ?? ""
                        onBrightnessRequested: sidebarPopovers.toggleBrightness(win.screen)
                        onPowerRequested: root.togglePower(win.screen)
                    }
                }
            }
        }
        }
    }
}
