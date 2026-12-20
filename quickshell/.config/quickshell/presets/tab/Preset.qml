pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../components"

// The "tab" layout: the side bar as a tab on the left edge of each screen, and nothing around
// the desktop but the screen's own corners, rounded by the theme. Windows start right of the
// tab. No hub yet. Options (preset.json): its shape and whether its groups sit in capsules.
PanelWindow {
    id: win

    property var modelData
    property var options: ({})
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
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int side: themeData.sidebar_width ?? 50
    readonly property int cornerR: themeData.container_radius ?? 16
    readonly property string shape: options.shape ?? "short"
    readonly property bool floating: shape === "floating"
    readonly property bool capsules: options.capsules ?? false
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, themeData.background ?? Defaults.background, false)
    readonly property color tabColor: {
        const base = Qt.color(themeData.background ?? Defaults.background);
        return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
    }
    readonly property color edgeColor: themeData.border ?? Defaults.border

    // Where the tab is. Short leaves a tenth of the screen above and below it; otherwise it keeps
    // the windows' gaps from the screen's edges, so it lines up with them.
    readonly property int gaps: Defaults.windowGaps
    // Floating, it keeps three quarters of the gaps beside it: from the screen's edge, and to the windows
    readonly property int sideGap: Math.round(gaps * 0.75)
    readonly property int tabX: floating ? sideGap : 0
    readonly property int tabW: side + 8
    readonly property int tabMargin: shape === "short" ? Math.round(height * 0.09) : gaps
    readonly property int edge: tabX + tabW   // the tab's right side, which popovers open beside
    // What niri keeps clear: it adds the gaps after it, so floating, a quarter of them is taken back
    readonly property int zone: floating ? edge + sideGap - gaps : edge
    readonly property Item tab: tabCard   // for the tests

    // What this layout tells the rest of the shell about the screen (Frame.qml)
    QtObject {
        id: frameReport
        readonly property string screenName: win.screen?.name ?? ""
        readonly property var insets: ({ left: win.zone, top: 0, right: 0, bottom: 0 })
        readonly property var opening: ({ x: win.edge, y: 0, width: win.width - win.edge, height: win.height, radius: win.cornerR })
        // Settings on the right until this layout has a place for it
        readonly property var settingsArea: [win.width - win.pad - SettingsTabs.panelWidth, win.pad, SettingsTabs.panelWidth, win.height - win.pad * 2]
        readonly property bool settingsCard: true    // nothing behind the pages: Settings brings its own card
        // The calendar level with the clock; the others centred on the button that opens them
        function popoverAnchor(name: string): var {
            if (name === "calendar")
                return { x: win.edge, y: Math.round(tabCard.targetY + calendarSection.y), align: "top" };
            if (name === "media")
                return { x: win.edge, y: Math.round(tabCard.targetY + mediaCapsule.y), align: "top" };
            const button = actionCluster.buttonFor(name);
            if (!button)
                return { x: win.edge, y: tabCard.targetY + tabCard.targetH, align: "bottom" };
            // where the tab will be, not where it is while it moves; the cluster sits at its bottom
            const inBar = button.mapToItem(bar, 0, button.height / 2).y;
            return { x: win.edge, y: Math.round(tabCard.targetY + inBar + (tabCard.targetH - bar.height)), align: "center",
                     top: tabCard.targetY, bottom: tabCard.targetY + tabCard.targetH };   // beside the tab where it fits
        }
        function closePanels(): void {}
        function handle(target: string, action: string): bool {
            if (target === "calendar" && action === "toggle") win.popovers.toggleCalendar();
            else if (target === "calendar" && action === "open") win.popovers.openCalendar();
            else if (target === "calendar" && action === "close") win.popovers.close();
            else return false;
            return true;
        }
        Component.onCompleted: Frame.attach(frameReport)
        Component.onDestruction: Frame.detach(frameReport)
    }

    // Only the tab takes the pointer
    mask: Region { item: tabCard }

    // On startup and reload, once drawn, it fades in while settling to its size, as the frame
    // does. At login the wallpaper fades in after it (WallpaperFade.chassisArriving).
    Item {
        id: canvas
        property bool drawn: false
        anchors.fill: parent
        opacity: drawn ? 1.0 : 0.0
        scale: drawn ? 1.0 : Motion.scaleIntro
        Component.onCompleted: WallpaperFade.chassisArriving = true
        onDrawnChanged: arrived.start()
        Behavior on opacity { NumberAnimation { duration: Motion.durShellFade; easing.type: Motion.easeStandard } }
        Behavior on scale { NumberAnimation { duration: Motion.durShellFade; easing.type: Motion.easeEmphasized } }
        Timer {
            id: arrived
            interval: Motion.durShellFade
            onTriggered: WallpaperFade.chassisArriving = false
        }
        Connections {
            target: canvas.Window.window
            enabled: !canvas.drawn
            ignoreUnknownSignals: true
            function onFrameSwapped() {
                canvas.drawn = true;
            }
        }

        CardShadow { target: tabCard }
        WallpaperGlass {
            target: tabCard
            source: win.glassSource
        }

        // The tab. Flush, its rounded left corners are off the screen, so it is square on the edge.
        Rectangle {
            id: tabCard
            readonly property real targetY: win.tabMargin
            readonly property real targetH: win.height - win.tabMargin * 2
            x: win.floating ? win.tabX : -win.cornerR
            y: targetY
            width: win.floating ? win.tabW : win.tabW + win.cornerR
            height: targetH
            radius: win.cornerR
            color: win.tabColor
            border.color: win.edgeColor
            border.width: 1

            Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
            Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
            Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
            Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }

            // What is inside, on the visible part
            Item {
                id: bar
                x: win.floating ? 0 : win.cornerR
                width: win.tabW
                height: parent.height
                readonly property int capsuleWidth: Math.max(36, win.side - 8)
                readonly property color capsuleColor: win.capsules ? (win.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
                readonly property color capsuleEdge: win.capsules ? (win.themeData.border ?? Defaults.border) : "transparent"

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
                    surfaceColor: bar.capsuleColor
                    borderColor: bar.capsuleEdge
                    cornerRadius: win.cornerR
                    capsuleWidth: bar.capsuleWidth
                    isOpen: win.popovers.activePopup === "calendar"
                    onCalendarRequested: win.popovers.toggleCalendar(win.screen)
                }

                MediaPlayer {
                    id: mediaCapsule
                    anchors.top: calendarSection.bottom
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    capsuleWidth: bar.capsuleWidth
                    cornerRadius: win.cornerR
                    surfaceColor: bar.capsuleColor
                    borderColor: bar.capsuleEdge
                    accentColor: win.themeData.support_color ?? win.themeData.accent ?? Defaults.accent
                    fgColor: win.themeData.foreground ?? Defaults.foreground
                    mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
                    onOpenRequested: win.popovers.toggleMedia(win.screen)
                }

                // The workspaces in the middle of the tab, kept 12 px clear of what is above and below
                Workspaces {
                    id: workspacesSection
                    readonly property real margin: 12
                    readonly property real minY: mediaCapsule.y + mediaCapsule.height + margin
                    readonly property real maxY: bottomSection.y - margin - height
                    width: parent.width
                    height: implicitHeight
                    maxHeight: Math.max(0, bottomSection.y - margin - minY)
                    y: Math.max(minY, Math.min(maxY, (bar.height - height) / 2))
                    screenName: win.screen?.name ?? ""
                    accentColor: win.themeData.accent ?? Defaults.accent
                    urgentColor: win.themeData.urgent ?? Defaults.urgent
                    mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
                    surfaceColor: bar.capsuleColor
                    borderColor: bar.capsuleEdge
                    cornerRadius: win.cornerR
                    capsuleWidth: bar.capsuleWidth
                }

                Column {
                    id: bottomSection
                    width: parent.width
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.pad
                    spacing: 12

                    ActionCluster {
                        id: actionCluster
                        anchors.horizontalCenter: parent.horizontalCenter
                        accentColor: win.themeData.accent ?? Defaults.accent
                        supportColor: win.themeData.support_color ?? win.themeData.accent ?? Defaults.accent
                        fgColor: win.themeData.foreground ?? Defaults.foreground
                        mutedColor: win.themeData.foreground_muted ?? Defaults.foregroundMuted
                        urgentColor: win.themeData.urgent ?? Defaults.urgent
                        surfaceColor: bar.capsuleColor
                        borderColor: bar.capsuleEdge
                        cornerRadius: win.cornerR
                        capsuleWidth: bar.capsuleWidth
                        isAudioOpen: win.popovers.activePopup === "audio"
                        isPowerOpen: win.power.isOpen
                        isNotificationsOpen: win.popovers.activePopup === "notifications"
                        isBluetoothOpen: win.popovers.activePopup === "bluetooth"
                        isNetworkOpen: win.popovers.activePopup === "network"
                        isBrightnessOpen: win.popovers.activePopup === "brightness"
                        output: win.screen?.name ?? ""
                        onNetworkRequested: win.popovers.toggleNetwork(win.screen)
                        onBluetoothRequested: win.popovers.toggleBluetooth(win.screen)
                        onAudioRequested: win.popovers.toggleAudio(win.screen)
                        onNotificationsRequested: win.popovers.toggleNotifications(win.screen)
                        onBrightnessRequested: win.popovers.toggleBrightness(win.screen)
                        onPowerRequested: win.powerRequested(win.screen)
                    }
                }
            }
        }

        // The screen's corners, rounded by the theme
        Repeater {
            model: 4
            ScreenCorner {
                required property int index
                radius: win.cornerR
                corner: index
                x: index % 2 ? win.width - width : 0
                y: index > 1 ? win.height - height : 0
            }
        }
    }
}
