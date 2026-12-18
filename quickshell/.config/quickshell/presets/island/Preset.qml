pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../components"
import "."

// The "island" layout: no side bar and no frame, one island at the top (or bottom) edge of each
// screen that grows into what is wanted. At rest it shows the workspaces and a slot beside them
// (SlotView); something that happens shows for a moment (MomentView); resting the pointer on it
// shows the hover card; a click opens the panel; the launcher and the wallpaper picker open in it
// too. What it shows is IslandState's; how, IslandShape's and the views'. Options: preset.json.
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
    WlrLayershell.namespace: "shell-island"
    WlrLayershell.layer: WlrLayer.Top
    // The launcher and the picker take the keys while open; the panel when clicked into
    readonly property int keys: island.opened === "launcher" || island.opened === "wallpaper" ? WlrKeyboardFocus.Exclusive
        : island.opened === "panel" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.keyboardFocus: keys

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Options
    readonly property string edge: options.edge ?? "top"
    readonly property bool notch: (options.shape ?? "notch") === "notch"
    readonly property bool split: options.split ?? false
    readonly property string slotChoice: options.slot ?? "time"
    readonly property string launcherStyle: options.launcher ?? "list"
    readonly property var shows: ({
        volume: options.moment_volume ?? true,
        brightness: options.moment_brightness ?? true,
        notification: options.moment_notification ?? true,
        track: options.moment_track ?? true,
        capslock: options.moment_capslock ?? true
    })

    // Geometry: the theme's, as everywhere
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int gaps: UserSettings.values.gaps ?? 16
    readonly property int cornerR: themeData.container_radius ?? 16
    readonly property int islandRadius: Math.max(10, Math.min(28, cornerR + 6))
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, themeData.background ?? Defaults.background, false)
    readonly property color islandColor: {
        const base = Qt.color(themeData.background ?? Defaults.background);
        return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
    }
    readonly property color edgeColor: themeData.border ?? Defaults.border
    readonly property int margin: Math.round(gaps * 0.6)    // floating: from the screen's edge
    readonly property int restContent: 20
    readonly property int restPadding: 14
    // How far the resting island reaches into the screen: what windows keep clear of (niri adds
    // the gaps after it). Fixed: what grows over it (moments, hover, what opens) never moves them.
    readonly property int restReach: (notch ? 0 : margin) + restContent + restPadding

    // The main bubble's width at rest: where the slot's own bubble sits beside it
    readonly property real restWidth: restView.implicitWidth + 2 * restPadding
    // The slot's own bubble comes back once the main one has mostly shrunk, and goes at once
    property bool sideReady: island.view === "rest"
    Connections {
        target: island
        function onViewChanged(): void {
            if (island.view === "rest") {
                sideTimer.restart();
            } else {
                sideTimer.stop();
                win.sideReady = false;
            }
        }
    }
    Timer {
        id: sideTimer
        interval: Motion.speedFactor === 0 ? 0 : Motion.durNormal
        onTriggered: win.sideReady = true
    }

    readonly property alias islandState: island    // for the tests
    readonly property Item main: mainShape
    readonly property Item side: sideShape

    IslandState {
        id: island
        shows: win.shows
    }
    Connections {
        target: Moments
        function onHappened(kind: string, data: var): void {
            island.show(kind, data);
        }
    }
    // Caps Lock is read only while a layout shows it
    Binding {
        target: Moments
        property: "watchCapsLock"
        value: win.shows.capslock
    }

    // What this layout tells the rest of the shell about the screen (Frame.qml)
    QtObject {
        id: frameReport
        readonly property string screenName: win.screen?.name ?? ""
        readonly property var insets: win.edge === "top" ? ({ left: 0, top: win.restReach, right: 0, bottom: 0 })
                                                          : ({ left: 0, top: 0, right: 0, bottom: win.restReach })
        readonly property var opening: ({ x: 0, y: win.edge === "top" ? win.restReach : 0, width: win.width,
                                          height: win.height - win.restReach, radius: win.cornerR })
        // Settings on the right, clear of the island, in a card of its own
        readonly property var settingsArea: {
            const top = (win.edge === "top" ? win.restReach : 0) + win.gaps;
            const bottom = (win.edge === "bottom" ? win.restReach : 0) + win.gaps;
            return [win.width - win.gaps - SettingsTabs.panelWidth, top, SettingsTabs.panelWidth, win.height - top - bottom];
        }
        readonly property bool settingsCard: true
        readonly property string toasts: "own"      // notifications come as moments
        // The island shows the side popovers itself, in its panel
        function popoverAnchor(name: string): var {
            return null;
        }
        function closePanels(): void {
            island.close();
        }
        function handle(target: string, action: string): bool {
            const where = { hub: ["panel", ""], calendar: ["panel", ""], launcher: ["launcher", ""], wallpapers: ["wallpaper", ""],
                            audio: ["panel", "audio"], network: ["panel", "network"], bluetooth: ["panel", "bluetooth"],
                            brightness: ["panel", "brightness"], notifications: ["panel", "notifications"] }[target];
            if (!where)
                return false;
            if (action === "close") {
                if (island.opened === where[0]) island.close();
            } else if (action === "open") {
                island.open(where[0], where[1]);
            } else {
                island.toggle(where[0], where[1]);
            }
            return true;
        }
        Component.onCompleted: Frame.attach(frameReport)
        Component.onDestruction: Frame.detach(frameReport)
    }

    // The pointer: only the island at rest; the whole screen while something is open, so a click
    // beside it closes it
    Region {
        id: restRegion
        item: mainShape.body
        Region {
            item: sideShape.body
            intersection: Intersection.Combine
        }
    }
    Region {
        id: openRegion
        item: canvas
    }
    mask: island.opened !== "" ? openRegion : restRegion

    // Something open puts away the shell's other surfaces, and they put it away
    Connections {
        target: island
        function onOpenedChanged(): void {
            if (island.opened !== "") {
                win.popovers?.close();
                win.launcher?.close();
            }
        }
    }

    Item {
        id: canvas
        property bool drawn: false
        anchors.fill: parent
        opacity: drawn ? 1.0 : 0.0
        Component.onCompleted: WallpaperFade.chassisArriving = true
        onDrawnChanged: arrived.start()
        Behavior on opacity { NumberAnimation { duration: Motion.durShellFade; easing.type: Motion.easeStandard } }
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

        // A click beside the open island closes it
        MouseArea {
            anchors.fill: parent
            enabled: island.opened !== ""
            onClicked: island.close()
        }

        CardShadow { target: mainShape.body }
        WallpaperGlass {
            target: mainShape.body
            source: win.glassSource
        }
        CardShadow { target: sideShape.body; visible: sideShape.shown }
        WallpaperGlass {
            target: sideShape.body
            source: win.glassSource
            visible: sideShape.shown
        }

        // The slot's own bubble, when split and at rest
        IslandShape {
            id: sideShape
            edge: win.edge
            notch: win.notch
            margin: win.margin
            radius: win.islandRadius
            color: win.islandColor
            borderColor: win.edgeColor
            shown: win.split && win.sideReady && !sideSlot.empty
            contentWidth: sideSlot.implicitWidth
            contentHeight: win.restContent
            onHoveredChanged: island.hovered = hovered || mainShape.hovered
            onClicked: button => button === Qt.RightButton ? island.toggle("wallpaper", "") : island.open("panel", "")
            // Beside where the main bubble comes to rest, not where it is while it shrinks
            centerX: mainShape.centerX + win.restWidth / 2 + 6 + (contentWidth + 2 * padding) / 2
            SlotView {
                id: sideSlot
                anchors.horizontalCenter: parent.horizontalCenter
                height: parent.height
                choice: win.slotChoice
                theme: win.themeData
                screenName: win.screen?.name ?? ""
            }
        }

        IslandShape {
            id: mainShape
            edge: win.edge
            notch: win.notch
            margin: win.margin
            radius: win.islandRadius
            color: win.islandColor
            borderColor: win.edgeColor
            readonly property Item current: ({ rest: restView, moment: momentView, hover: hoverView, panel: panelView,
                                                launcher: launcherView, wallpaper: wallpaperView })[island.view] ?? restView
            contentWidth: current.implicitWidth
            // At rest, the rest bubble's height always, also with only the dots in it (split)
            contentHeight: island.view === "rest" ? win.restContent : current.implicitHeight
            // A notification or a track has two lines: it gets a card's room; a level or a key, a pill's
            readonly property bool roomy: island.view === "moment" && ["notification", "track"].includes(island.moment?.kind ?? "")
            padding: roomy ? 20 : island.view === "rest" || island.view === "moment" ? win.restPadding : 24
            // a pill at rest, for a level and on hover; what opens is a card, as deep as it is wide
            verticalPadding: island.opened !== "" ? padding : roomy ? 14 : padding / 2
            // In the middle of the screen; split, the pair is
            centerX: win.width / 2 - (sideShape.shown ? (sideShape.contentWidth + 2 * sideShape.padding + 6) / 2 : 0)

            // A click opens the panel (a notification's moment: on the notifications); a right
            // click, the wallpapers
            onHoveredChanged: island.hovered = hovered || sideShape.hovered
            onClicked: button => {
                if (button === Qt.RightButton)
                    island.toggle("wallpaper", "");
                else if (island.opened !== "")
                    return;
                else if (island.view === "moment" && island.moment?.kind === "notification")
                    island.open("panel", "notifications");
                else
                    island.open("panel", "");
            }

            // At rest: the workspaces, and the slot beside them unless it has its own bubble
            Row {
                id: restView
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property bool active: island.view === "rest"
                // Leaves at once, shrinking a little; comes back once the island is nearly its size
                opacity: restIn.k
                scale: 0.92 + 0.08 * restIn.k
                visible: opacity > 0.01
                Stagger { id: restIn; shown: restView.active; delay: 120 }
                spacing: 12
                height: win.restContent
                IslandDots {
                    anchors.verticalCenter: parent.verticalCenter
                    screenName: win.screen?.name ?? ""
                    theme: win.themeData
                }
                Rectangle {
                    visible: inlineSlot.visible
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 12
                    color: win.edgeColor
                }
                SlotView {
                    id: inlineSlot
                    visible: !win.split && !empty
                    height: win.restContent
                    choice: win.slotChoice
                    theme: win.themeData
                    screenName: win.screen?.name ?? ""
                }
            }

            MomentView {
                id: momentView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "moment"
                moment: island.moment
                theme: win.themeData
            }
            HoverCard {
                id: hoverView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "hover"
                theme: win.themeData
                screenName: win.screen?.name ?? ""
            }
            ControlPanel {
                id: panelView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "panel"
                page: island.page
                theme: win.themeData
                screen: win.screen
                onPageRequested: p => island.page = p
                onDone: island.close()
                onSettingsRequested: {
                    island.close();
                    win.settings?.open(win.screen, "");
                }
                onPowerRequested: {
                    island.close();
                    win.powerRequested(win.screen);
                }
            }
            LauncherView {
                id: launcherView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "launcher"
                style: win.launcherStyle
                theme: win.themeData
                screen: win.screen
                onDone: island.close()
            }
            WallpaperStrip {
                id: wallpaperView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "wallpaper"
                theme: win.themeData
                onDone: island.close()
            }
        }
    }
}
