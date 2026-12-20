pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../components"

// The "frame" layout: the desktop framed on every side, the side bar on the left and the hub on
// the right. One per screen; it tells the rest of the shell where things are through Frame.
PanelWindow {
    id: win

    property var modelData
    property var options: ({})      // this layout's options, from preset.json
    // Options: the side bar's groups in capsules (on, as it has always been)
    readonly property bool capsules: options.capsules ?? true
    readonly property color capsuleColor: capsules ? (themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
    readonly property color capsuleEdge: capsules ? (themeData.border ?? Defaults.border) : "transparent"
    // What the shell gives the layout: the theme, the glass, and the shell's own parts it opens
    property var themeData: ({})
    property string glassSource: ""
    property string kanjiFont: ""
    property var settings: null     // SettingsApp
    property var popovers: null     // SidebarPopovers
    property var launcher: null     // AppLauncher
    property var power: null        // PowerDialog
    signal powerRequested(var screen)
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
    readonly property int pad: win.themeData.outer_padding ?? 14
    readonly property int sideWidth: win.themeData.sidebar_width ?? 50
    readonly property int cutoutX: sideWidth + pad
    readonly property int cutoutY: pad
    readonly property int cutoutW: Math.max(100, width - cutoutX - Math.round(hubBar.rightWidth + settingsSlot.width))
    readonly property int cutoutH: Math.max(100, height - pad * 2)
    readonly property int cornerR: win.themeData.container_radius ?? 16
    readonly property real chassisOpacity: Glass.opacity(win.themeData.chassis_opacity ?? 0.92, win.themeData.background ?? Defaults.background, false)
    readonly property Item frameShadow: frameShadowItem   // for the tests
    readonly property Item frameGlassShape: frameShape    // for the tests
    readonly property color chassisBg: {
        let base = Qt.color(win.themeData.background ?? Defaults.background);
        return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
    }

    // What this layout tells the rest of the shell about the screen (Frame.qml)
    QtObject {
        id: frameReport
        readonly property string screenName: win.screen?.name ?? ""
        readonly property var insets: ({ left: win.cutoutX, top: win.pad, right: win.pad, bottom: win.pad })
        readonly property var opening: ({ x: win.cutoutX, y: win.cutoutY, width: win.cutoutW, height: win.cutoutH, radius: win.cornerR })
        readonly property var settingsArea: settingsSlot.area
        readonly property bool settingsCard: false   // the frame's glass is behind the pages
        function popoverAnchor(name: string): var {
            return name === "calendar" ? { x: win.cutoutX, y: calendarSection.y, align: "top" }
                 : name === "media" ? { x: win.cutoutX, y: mediaCapsule.y, align: "top" }
                 : { x: win.cutoutX, y: win.height - win.pad, align: "bottom" };
        }
        function closePanels(): void {
            HubState.close();
        }
        function handle(target: string, action: string): bool {
            if (target === "hub" && action === "toggle") HubState.toggle(screenName);
            else if (target === "hub" && action === "open") HubState.open(screenName, "key");
            else if (target === "hub" && action === "close") HubState.close();
            else if (target === "calendar" && action === "toggle") win.popovers.toggleCalendar();
            else if (target === "calendar" && action === "open") win.popovers.openCalendar();
            else if (target === "calendar" && action === "close") win.popovers.close();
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
            themeData: win.themeData
            openX: win.cutoutX
            openY: win.cutoutY
            openW: win.cutoutW
            openH: win.cutoutH
            openR: win.cornerR
        }

        // The frame's glass: the blurred wallpaper (win.glassSource), cut to the frame, so it fades in with it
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
            visible: win.glassSource !== ""
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: frameShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Image {
                anchors.fill: parent
                source: win.glassSource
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
            border.color: win.themeData.border ?? Defaults.border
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
            fgColor: win.themeData.foreground ?? Defaults.foreground
            mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
            accentColor: win.themeData.accent ?? Defaults.accent
            urgentColor: win.themeData.urgent ?? Defaults.urgent
            backgroundColor: win.themeData.background ?? Defaults.background
            borderColor: win.themeData.border ?? Defaults.border
        }

        // The room for Settings' pages, beside the hub's bar
        SettingsSlot {
            id: settingsSlot
            x: win.width - hubBar.rightWidth - width
            y: win.pad
            height: win.height - win.pad * 2
            open: win.settings.panelOut && win.settings.panelScreen === (win.screen?.name ?? "")
            snap: hubBar.snap
            openRight: win.width - hubBar.openWidth
        }

        // The hub: the right frame, widening into a bar (HubBar.qml)
        HubBar {
            id: hubBar
            anchors.fill: parent
            screenName: win.screen?.name ?? ""
            themeData: win.themeData
            glassSource: win.glassSource
            settingsOpen: settingsSlot.open
            besideGrow: settingsSlot.grow
            onSettingsRequested: {
                win.popovers.close();
                win.settings.toggle(win.screen);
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
            fontFamily: win.kanjiFont
            accentColor: win.themeData.accent ?? Defaults.accent
            fgColor: win.themeData.foreground ?? Defaults.foreground
            onRequested: {
                win.popovers.close();
                win.launcher.toggle(win.screen);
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
            fgColor: win.themeData.foreground ?? Defaults.foreground
            mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
            accentColor: win.themeData.accent ?? Defaults.accent
            surfaceColor: win.capsuleColor
            borderColor: win.capsuleEdge
            cornerRadius: win.themeData.container_radius ?? 16
            capsuleWidth: Math.max(36, (win.themeData.sidebar_width ?? 50) - 8)
            isOpen: win.popovers.activePopup === "calendar"
            onCalendarRequested: win.popovers.toggleCalendar(win.screen)
        }

        // Under the clock: the media capsule, always the same size
        MediaPlayer {
            id: mediaCapsule
            anchors.top: calendarSection.bottom
            anchors.topMargin: 12
            anchors.horizontalCenter: parent.horizontalCenter
            capsuleWidth: Math.max(36, (win.themeData.sidebar_width ?? 50) - 8)
            cornerRadius: win.themeData.container_radius ?? 16
            surfaceColor: win.capsuleColor
            borderColor: win.capsuleEdge
            accentColor: win.themeData.support_color ?? win.themeData.accent ?? Defaults.accent   // the support color
            fgColor: win.themeData.foreground ?? Defaults.foreground
            mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
            onOpenRequested: win.popovers.toggleMedia(win.screen)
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
            accentColor: win.themeData.accent ?? Defaults.accent
            urgentColor: win.themeData.urgent ?? Defaults.urgent
            mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
            surfaceColor: win.capsuleColor
            borderColor: win.capsuleEdge
            cornerRadius: win.themeData.container_radius ?? 16
            capsuleWidth: Math.max(36, (win.themeData.sidebar_width ?? 50) - 8)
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
                accentColor: win.themeData.accent ?? Defaults.accent
                supportColor: win.themeData.support_color ?? win.themeData.accent ?? Defaults.accent
                fgColor: win.themeData.foreground ?? Defaults.foreground
                mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
                urgentColor: win.themeData.urgent ?? Defaults.urgent
                surfaceColor: win.capsuleColor
                borderColor: win.capsuleEdge
                cornerRadius: win.themeData.container_radius ?? 16
                capsuleWidth: Math.max(36, (win.themeData.sidebar_width ?? 50) - 8)
                isAudioOpen: win.popovers.activePopup === "audio"
                isPowerOpen: win.power.isOpen
                isNotificationsOpen: win.popovers.activePopup === "notifications"
                isBluetoothOpen: win.popovers.activePopup === "bluetooth"
                isNetworkOpen: win.popovers.activePopup === "network"
                onNetworkRequested: win.popovers.toggleNetwork(win.screen)
                onBluetoothRequested: win.popovers.toggleBluetooth(win.screen)
                onAudioRequested: win.popovers.toggleAudio(win.screen)
                onNotificationsRequested: win.popovers.toggleNotifications(win.screen)
                isBrightnessOpen: win.popovers.activePopup === "brightness"
                output: win.screen?.name ?? ""
                onBrightnessRequested: win.popovers.toggleBrightness(win.screen)
                onPowerRequested: win.powerRequested(win.screen)
            }
        }
    }
}
}
