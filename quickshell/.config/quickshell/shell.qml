pragma ComponentBehavior: Bound

import QtQuick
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

    // Direct IPC endpoint for Calendar popover
    IpcHandler {
        target: "calendar"

        function toggle(): void {
            sidebarPopovers.toggleCalendar();
        }

        function open(): void {
            sidebarPopovers.openCalendar();
        }

        function close(): void {
            sidebarPopovers.close();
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

    onThemeDataChanged: {
        if (root.themeData && root.themeData.anim_speed !== undefined) {
            Motion.setSpeed(root.themeData.anim_speed);
        }
    }

    // Settings Studio Modal Dialog
    SettingsDialog {
        id: settingsDialog
        themeData: root.themeData
        onThemeReloadRequested: root.reloadTheme()
    }

    // Application Launcher Modal Dialog
    AppLauncher {
        id: appLauncher
        themeData: root.themeData
        settingsTabs: settingsDialog.tabs
        onSettingsRequested: tab => settingsDialog.open(appLauncher.targetScreen, tab)
    }

    PowerDialog {
        id: powerDialog
        themeData: root.themeData
    }

    // Sidebar Popovers (Calendar, Notifications, Audio, Bluetooth, Brightness & Internet) Overlay
    SidebarPopovers {
        id: sidebarPopovers
        themeData: root.themeData
    }

    // Floating Notification Toast Overlay (Top-Right Heads-Up Display)
    NotificationToasts {
        id: notificationToasts
        themeData: root.themeData
    }

    // What opens lies above the dimming, so that has to be put on top again.
    readonly property string overlays: [settingsDialog, appLauncher, powerDialog, sidebarPopovers, notificationToasts]
        .map(w => w.visible ? "open " + (w.screen?.name ?? "") : "").join()
    onOverlaysChanged: if (overlays.includes("open")) BrightnessState.surfaceOpened()

    // Variants supplies modelData; qmllint now and then fails to see that.
    // qmllint disable required
    // 0. Transparent Spacers: Reserve layer-shell exclusive zones so tiled windows respect the container
    Variants {
        model: Quickshell.screens

        Spacers {
            required property var modelData
            screenTarget: modelData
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
        model: Quickshell.screens

        Backdrop {
            required property var modelData
            screenTarget: modelData
        }
    }
    // qmllint enable required

    // Visual Desktop Frame & Left Sidebar
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            property var modelData
            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "shell-chassis"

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
            readonly property int cutoutW: Math.max(100, width - cutoutX - pad)
            readonly property int cutoutH: Math.max(100, height - pad * 2)
            readonly property int cornerR: root.themeData.container_radius ?? 16
            readonly property real chassisOpacity: root.themeData.chassis_opacity ?? 0.92
            readonly property color chassisBg: {
                let base = Qt.color(root.themeData.background ?? Defaults.background);
                return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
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
            }

            BackgroundEffect.blurRegion: Region {
                item: maskRoot
                Region {
                    item: maskCutout
                    intersection: Intersection.Subtract
                }
            }

            // 2. Animated Shell Canvas (Fade-in on startup/reload)
            Item {
                id: shellCanvas
                anchors.fill: parent
                opacity: 0.0

                NumberAnimation on opacity { // qmllint disable duplicate-property-binding
                    from: 0.0
                    to: 1.0
                    duration: Motion.durShellFade
                    easing.type: Motion.easeStandard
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
                    onCalendarRequested: sidebarPopovers.toggleCalendar(win.screen, calendarSection.y)
                }

                // Under calendar: Dynamic Workspaces with smooth pill morph animation
                Workspaces {
                    id: workspacesSection
                    width: parent.width
                    height: implicitHeight
                    anchors.top: calendarSection.bottom
                    anchors.topMargin: 12
                    screenName: win.screen.name
                    accentColor: root.themeData.accent ?? Defaults.accent
                    urgentColor: root.themeData.urgent ?? Defaults.urgent
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                    surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                    borderColor: root.themeData.border ?? Defaults.border
                    cornerRadius: root.themeData.container_radius ?? 16
                    capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                }

                // Right under the workspace pills container: raw active window icon (no container, no label)
                FocusedApp {
                    id: focusedApp
                    width: parent.width
                    height: iconSize
                    anchors.top: workspacesSection.bottom
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    screenName: win.screen.name
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                    accentColor: root.themeData.accent ?? Defaults.accent
                }

                // Center of the sidebar: Media Player Capsule (previous, art, next)
                MediaPlayer {
                    id: mediaCapsule
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    capsuleWidth: Math.max(36, (root.themeData.sidebar_width ?? 50) - 8)
                    cornerRadius: root.themeData.container_radius ?? 16
                    surfaceColor: root.themeData.surface_variant ?? Defaults.surfaceVariant
                    borderColor: root.themeData.border ?? Defaults.border
                    accentColor: root.themeData.accent ?? Defaults.accent
                    fgColor: root.themeData.foreground ?? Defaults.foreground
                    mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
                }

                // Bottom: Visualizer & Action Icons Capsules
                Column {
                    id: bottomSection
                    width: parent.width
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.pad
                    spacing: 12

                    // Vertical Audio Visualizer (mirrored waveform, hidden on inactive)
                    AudioVisualizer {
                        anchors.horizontalCenter: parent.horizontalCenter
                        barColor: root.themeData.accent ?? Defaults.accent
                    }

                    // Action Icons Cluster (Quick actions capsule + Power below)
                    ActionCluster {
                        anchors.horizontalCenter: parent.horizontalCenter
                        accentColor: root.themeData.accent ?? Defaults.accent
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
