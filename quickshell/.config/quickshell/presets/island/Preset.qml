pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../components"
import "."

// The "island" layout: no side bar and no frame, one island at the top (or bottom) edge of each
// screen that grows into what is wanted. At rest it shows one thing: the time, or what plays
// (RestView); something that happens shows for a moment (MomentView); resting the pointer on it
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
    // What opens takes the keys while open (Escape closes it)
    readonly property int keys: island.opened !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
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
    readonly property int gaps: Defaults.windowGaps
    readonly property int cornerR: themeData.container_radius ?? 16
    readonly property int islandRadius: cornerR === 0 ? 0 : Math.max(10, Math.min(28, cornerR + 6))   // square with the theme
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

    readonly property alias islandState: island    // for the tests
    readonly property int settingsWidth: 600
    readonly property int settingsHeight: 500
    // While Settings is out on this screen the island is away: it fades, then Settings comes in
    // its place; once Settings' pages have faded, it is back
    readonly property bool settingsHere: (win.settings?.panelOut ?? false) && win.settings?.panelScreen === (win.screen?.name ?? "")
    property bool settingsAsked: false      // from the panel, before Settings is out
    property bool away: false
    onSettingsHereChanged: {
        if (settingsHere) {
            settingsAsked = false;
            backTimer.stop();
            away = true;
            // opened from elsewhere (the launcher, a key): what showed doesn't come back with it
            if (island.opened !== "" && island.opened !== "password") island.close();
        } else if (!settingsAsked) {
            backTimer.restart();
        }
    }
    Timer {
        id: backTimer
        interval: Motion.settingsPagesOut
        onTriggered: if (!win.settingsHere) win.away = false
    }
    Timer {
        id: settingsAfterFade
        interval: Motion.durFast
        onTriggered: {
            win.settings?.open(win.screen, "");
            giveUp.restart();
        }
    }
    // Settings that never comes out (it failed to start) doesn't keep the island away
    property int settingsPatience: 5000
    Timer {
        id: giveUp
        interval: win.settingsPatience
        onTriggered: if (win.settingsAsked && !win.settingsHere) {
            win.settingsAsked = false;
            win.away = false;
        }
    }
    readonly property Item main: mainShape

    IslandState {
        id: island
        shows: win.shows
    }
    Connections {
        target: Moments
        function onHappened(kind: string, data: var): void {
            if (kind === "track" && win.shows.track)
                coverWait.start(data);
            else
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
        // Settings in a card of its own in the island's place (the island is away meanwhile),
        // no bigger than one of its menus: narrow, Settings shows its tabs as icons
        readonly property var settingsArea: [Math.round(win.width / 2 - win.settingsWidth / 2),
            win.edge === "top" ? win.margin : win.height - win.margin - win.settingsHeight,
            win.settingsWidth, win.settingsHeight]
        readonly property bool settingsCard: true
        readonly property string toasts: "own"      // notifications come as moments
        readonly property string passwords: "own"   // asked in the island
        // The island shows the side popovers itself, in its panel
        function popoverAnchor(name: string): var {
            return null;
        }
        function closePanels(): void {
            if (island.opened !== "password")
                island.close();
        }
        function handle(target: string, action: string): bool {
            const where = { hub: ["panel", ""], calendar: ["panel", ""], launcher: ["launcher", ""], wallpapers: ["wallpaper", ""],
                            audio: ["panel", "audio"], network: ["panel", "network"], bluetooth: ["panel", "bluetooth"],
                            brightness: ["panel", "brightness"], notifications: ["panel", "notifications"],
                            power: ["power", ""] }[target];
            if (!where)
                return false;
            if (action === "close") {
                if (island.opened === (where[0] === "wallpaper" ? "panel" : where[0])) island.close();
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
    }
    Region {
        id: openRegion
        item: canvas
    }
    mask: island.opened !== "" ? openRegion : restRegion

    // A password asked on this screen opens the island onto it; answered, it closes
    readonly property bool asksHere: Passwords.asking && Passwords.screenName === (win.screen?.name ?? "")
    onAsksHereChanged: {
        if (asksHere) {
            island.open("password", "");
        } else if (island.opened === "password") {
            // sudo answered: if it was wrong, sudo asks again in a couple of seconds; until then
            // notifications wait, so they don't come between the tries
            if (Date.now() - Passwords.answeredAt < 1500)
                island.hold(3000);
            island.close();
        }
    }
    Component.onCompleted: if (asksHere) island.open("password", "")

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
        objectName: "islandCanvas"
        property bool drawn: false
        anchors.fill: parent
        opacity: drawn && !win.away ? 1.0 : 0.0
        enabled: !win.away
        Component.onCompleted: WallpaperFade.chassisArriving = true
        onDrawnChanged: arrived.start()
        Behavior on opacity { NumberAnimation { duration: canvas.drawn && !arrived.running ? Motion.durFast : Motion.durShellFade; easing.type: Motion.easeStandard } }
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

        // A track's moment waits for its cover, half a second at most: players name the cover
        // after the title, and can name its file before they have written it
        Item {
            id: coverWait
            objectName: "coverWait"
            visible: false
            property var pending: null
            property string lastArt: ""
            property string art: MediaState.artUrl     // set by the tests
            property int limit: 500
            function start(data: var): void {
                pending = data;
                deadline.interval = limit;
                deadline.restart();
                check();
            }
            function check(): void {
                if (pending && art !== "" && art !== lastArt && probe.status === Image.Ready)
                    finish();
            }
            function finish(): void {
                const data = pending;
                pending = null;
                deadline.stop();
                lastArt = art;
                if (data)
                    island.show("track", data);
            }
            onArtChanged: check()
            // Loads the new cover, as the moment will show it (so it comes from the cache there)
            Image {
                id: probe
                asynchronous: true
                sourceSize.width: 96
                source: coverWait.pending && coverWait.art !== coverWait.lastArt ? coverWait.art : ""
                onStatusChanged: {
                    if (status === Image.Ready)
                        coverWait.check();
                    else if (status === Image.Error)
                        probeRetry.restart();
                }
            }
            Timer {
                id: probeRetry
                interval: 100
                onTriggered: {
                    probe.source = "";
                    probe.source = Qt.binding(() => coverWait.pending && coverWait.art !== coverWait.lastArt ? coverWait.art : "");
                }
            }
            Timer {
                id: deadline
                onTriggered: coverWait.finish()
            }
        }
        // A click beside the open island closes it
        MouseArea {
            anchors.fill: parent
            enabled: island.opened !== ""
            onClicked: island.opened === "password" ? Passwords.cancel() : island.close()
        }

        CardShadow { target: mainShape.body }
        WallpaperGlass {
            target: mainShape.body
            source: win.glassSource
        }
        IslandShape {
            id: mainShape
            edge: win.edge
            // the panel comes away from the edge: a card of its own
            // What opens (the panel, the launcher) leaves the edge and floats
            // and a moment pops out the same way, then goes back into the notch
            notch: win.notch && island.opened === "" && island.view !== "moment"
            margin: win.margin
            radius: win.islandRadius
            color: win.islandColor
            borderColor: win.edgeColor
            readonly property Item current: ({ rest: restView, moment: momentView, hover: hoverView, panel: panelView,
                                                launcher: launcherView, power: powerView, password: passwordView })[island.view] ?? restView
            contentWidth: current.implicitWidth
            // At rest, the rest bubble's height always (the time and the music alike)
            contentHeight: island.view === "rest" ? win.restContent : current.implicitHeight
            // A notification or a track has two lines: it gets a card's room; a level or a key, a pill's
            readonly property bool roomy: island.view === "moment" && ["notification", "track"].includes(island.moment?.kind ?? "")
            padding: roomy ? 14 : island.view === "rest" || island.view === "moment" ? win.restPadding : 24
            // a pill at rest, for a level and on hover; what opens is a card, as deep as it is wide
            verticalPadding: island.opened !== "" ? padding : roomy ? 14 : padding / 2
            centerX: win.width / 2

            // A click opens the panel (a notification's moment: on the notifications); the
            // wallpapers and what plays are its tabs
            onHoveredChanged: island.hovered = hovered
            onClicked: button => {
                if (button === Qt.RightButton || island.opened !== "")
                    return;
                else if (island.view === "moment" && island.moment?.kind === "notification")
                    island.open("panel", "notifications");
                else
                    island.open("panel", "");
            }

            // At rest: one thing only, the time or what plays
            RestView {
                id: restView
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property bool active: island.view === "rest"
                // Leaves at once, shrinking a little; comes back once the island is nearly its size
                opacity: restIn.k
                scale: 0.92 + 0.08 * restIn.k
                visible: opacity > 0.01
                Stagger { id: restIn; shown: restView.active; delay: 120 }
                height: win.restContent
                theme: win.themeData
            }
            MomentView {
                id: momentView
                outerRadius: win.islandRadius
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "moment"
                moment: island.moment
                theme: win.themeData
                expanded: island.hovered && island.view === "moment"
                onDismissed: island.endMoment()
            }
            HoverCard {
                id: hoverView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "hover"
                theme: win.themeData
                screenName: win.screen?.name ?? ""
                onMediaRequested: island.open("panel", "media")
            }
            ControlPanel {
                id: panelView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "panel"
                page: island.page
                tab: island.tab
                onTabRequested: t => { island.tab = t; island.page = ""; }
                theme: win.themeData
                screen: win.screen
                onPageRequested: p => island.page = p
                onDone: island.close()
                // Everything fades, then Settings comes
                onSettingsRequested: {
                    win.settingsAsked = true;
                    win.away = true;
                    island.close();
                    settingsAfterFade.restart();
                }
                onPowerRequested: island.open("power", "")
            }
            PowerView {
                id: powerView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "power"
                theme: win.themeData
                power: win.power
                onDone: island.close()
            }
            PasswordView {
                id: passwordView
                anchors.horizontalCenter: parent.horizontalCenter
                active: island.view === "password"
                theme: win.themeData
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
        }
    }
    // LineDebug: the line's debug window, on the first screen (see LineDebug.qml)
    // LineDebug {
    //     rest: restView
    //     screen: win.screen
    //     visible: AudioSpectrum.debugView && Quickshell.screens[0] === win.screen
    // }
}
