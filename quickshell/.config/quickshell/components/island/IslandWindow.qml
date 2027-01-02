pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "."

// The desktop island: one bubble at the top (or bottom) edge of each screen that grows into what
// is wanted. At rest it shows the time, and a line for what plays (RestView); something that
// happens shows for a moment (MomentView); resting the pointer on it shows the hover card; a
// click opens the panel; the launcher, the clipboard, power and passwords open in it too.
PanelWindow {
    id: win

    property var screenTarget
    property var themeData: ({})
    property var settings: null     // SettingsApp
    screen: screenTarget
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

    // Options (Settings > Island)
    readonly property string edge: UserSettings.values.island_edge ?? "top"
    readonly property bool notch: (UserSettings.values.island_shape ?? "notch") === "notch"
    readonly property var shows: ({
        volume: UserSettings.values.island_moment_volume ?? true,
        brightness: UserSettings.values.island_moment_brightness ?? true,
        notification: UserSettings.values.island_moment_notification ?? true,
        track: UserSettings.values.island_moment_track ?? true,
        capslock: UserSettings.values.island_moment_capslock ?? true
    })

    // Geometry: the theme's, as everywhere
    readonly property int gaps: Defaults.windowGaps
    readonly property int cornerR: themeData.container_radius ?? 16
    readonly property int islandRadius: cornerR === 0 ? 0 : Math.max(10, Math.min(28, cornerR + 6))   // square with the theme
    readonly property color islandColor: themeData.background ?? Defaults.background
    readonly property color edgeColor: themeData.border ?? Defaults.border
    readonly property int margin: Math.round(gaps * 0.6)    // floating: from the screen's edge
    readonly property int restContent: 20
    readonly property int restPadding: 14
    // A moment's room grows with the corner, so nothing sits in its curve: a card's (a notification,
    // a track) up to 20 px, and the sides of a pill (a level, a key) up to 18
    readonly property int cardPadding: Math.round(14 + Math.max(0, islandRadius - 14) * 3 / 7)
    readonly property int pillPadding: Math.max(restPadding, Math.min(18, islandRadius - 4))
    // How far the resting island reaches into the screen: what windows keep clear of (niri adds
    // the gaps after it). Fixed: what grows over it (moments, hover, what opens) never moves them.
    readonly property int restReach: (notch ? 0 : margin) + restContent + restPadding

    readonly property alias islandState: island    // for the tests
    readonly property int settingsWidth: 600
    readonly property int settingsHeight: 500
    // What windows keep clear of (Spacers.qml) and where Settings opens on this screen
    readonly property var insets: win.edge === "top" ? ({ left: 0, top: win.restReach, right: 0, bottom: 0 })
                                                      : ({ left: 0, top: 0, right: 0, bottom: win.restReach })
    readonly property var settingsArea: [Math.round(win.width / 2 - win.settingsWidth / 2),
        win.edge === "top" ? win.margin : win.height - win.margin - win.settingsHeight,
        win.settingsWidth, win.settingsHeight]

    function closePanels(): void {
        if (island.opened !== "password")
            island.close();
    }
    function handle(target: string, action: string): bool {
        const where = { hub: ["panel", ""], launcher: ["launcher", ""], clipboard: ["clipboard", ""], wallpapers: ["wallpaper", ""],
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
    // While Settings is out on this screen the island is away: it fades, then Settings comes in
    // its place. Closing, the island takes over: the same empty card under Settings while that
    // fades, then home to rest as from the panel
    readonly property bool settingsHere: (win.settings?.panelOut ?? false) && win.settings?.panelScreen === (win.screen?.name ?? "")
    property bool settingsAsked: false      // from the panel, before Settings is out
    property string settingsTab: ""         // the page asked for
    property bool away: false
    onSettingsHereChanged: {
        if (settingsHere) {
            settingsAsked = false;
            backTimer.stop();
            handOver.stop();
            settingsHold = fromSettings = false;
            away = true;
            // opened from elsewhere (the launcher, a key): what showed doesn't come back with it
            if (island.opened !== "" && island.opened !== "password") island.close();
        } else if (!settingsAsked) {
            if (island.view === "rest")
                takeOver();
            else
                backTimer.restart();
        }
    }
    // Something opened here while Settings is out (the launcher's key, a password asked): Settings lies
    // over the island and has the keys, so it goes, and the island comes back with what opened
    readonly property bool opensOver: settingsHere && island.opened !== ""
    onOpensOverChanged: Qt.callLater(() => { if (win.opensOver) win.settings.close(); })
    property bool settingsHold: false       // it is Settings' empty card
    property bool fromSettings: false       // until it is home
    // The inbox open: what it holds is seen, also what came meanwhile
    readonly property bool reading: island.opened === "panel" && island.tab === "inbox"
    onReadingChanged: Calls.seen()
    readonly property bool landing: fromSettings && island.view === "rest"
    onLandingChanged: island.hovered = mainShape.hovered && !landing
    function takeOver(): void {
        settingsHold = true;
        mainShape.snap();
        away = false;
        fromSettings = true;
        handOver.restart();
    }
    SequentialAnimation {
        id: handOver
        // Settings' own shadow goes as this one comes
        NumberAnimation { target: islandShadow; property: "strengthIn"; from: 0; to: 1; duration: Motion.settingsPagesOut }
        ScriptAction { script: win.settingsHold = false }
        onStopped: islandShadow.strengthIn = 1
    }
    // Landed, and a moment more
    Timer {
        running: win.fromSettings && !win.settingsHold && !mainShape.resizing
        interval: Motion.durInstant
        onTriggered: win.fromSettings = false
    }
    // Settings' corners are the theme's, the island's a little rounder
    property real shapeRadius: settingsHold ? cornerR : islandRadius
    Behavior on shapeRadius {
        enabled: win.fromSettings
        NumberAnimation { duration: Motion.durHome; easing.type: Motion.easeStandard }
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
            win.settings?.open(win.screen, win.settingsTab);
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
    // Under a full-screen window: the island slides into its edge and fades while the window
    // grows, and springs back out as it shrinks, a few pixels too far first. Left to niri it would lie over the video until the
    // window has settled, then be gone from one frame to the next. What is open stays.
    readonly property bool tucked: Compositor.fullscreenOn(win.screen) && island.opened === ""
    property real tuck: tucked ? 1 : 0
    Behavior on tuck {
        id: tuckMove
        NumberAnimation {
            readonly property bool out: tuckMove.targetValue === 0
            duration: out ? Motion.durSlow + 100 : Motion.durNormal
            easing.type: out ? Motion.easeSpring : Motion.easeStandard
            easing.overshoot: Motion.overshootReturn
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
    // Caps Lock is read only while Moments shows it
    Binding {
        target: Moments
        property: "watchCapsLock"
        value: win.shows.capslock
    }

    // The pointer: only the island at rest; the whole screen while something is open, so a click
    // beside it closes it
    Region {
        id: restRegion
        item: mainShape.body
    }
    Region {
        id: openRegion
        item: win.contentItem       // not the canvas, which moves (tuck)
    }
    // Coming home from Settings, nothing: the pointer is still where Settings was, over the card as
    // it shrinks, and would count as resting on the island. Nor while tucked or on the way: a Region
    // follows its item's own size and place, not what moves the canvas around it, so one worked out
    // there (music starting under a full-screen video) would stay beyond the screen's edge. Back in
    // place, setting the mask anew works it out again.
    Region {
        id: noRegion
    }
    mask: island.opened !== "" ? openRegion : landing || tuck !== 0 ? noRegion : restRegion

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

    Item {
        id: canvas
        objectName: "islandCanvas"
        property bool drawn: false
        anchors.fill: parent
        property real shown: drawn && !win.away ? 1.0 : 0.0
        opacity: shown * Math.min(1, 1 - win.tuck)
        transform: Translate { y: (win.edge === "top" ? -1 : 1) * win.restReach * win.tuck }
        enabled: !win.away && !win.landing
        Component.onCompleted: WallpaperFade.chassisArriving = true
        onDrawnChanged: arrived.start()
        Behavior on shown { enabled: !win.settingsHold; NumberAnimation { duration: canvas.drawn && !arrived.running ? Motion.durFast : Motion.durShellFade; easing.type: Motion.easeStandard } }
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
                // asked for here: only its cover is remembered, for the next one
                if (data && !data.asked)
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

        CardShadow {
            id: islandShadow
            property real strengthIn: 1
            target: mainShape.body
            opacity: mainShape.body.opacity * strengthIn
        }
        IslandShape {
            id: mainShape
            readonly property bool held: win.settingsHold && island.view === "rest"
            edge: win.edge
            // the panel comes away from the edge: a card of its own
            // What opens (the panel, the launcher) leaves the edge and floats
            // and a moment pops out the same way, then goes back into the notch
            notch: win.notch && island.opened === "" && island.view !== "moment" && !held
            margin: win.margin
            radius: win.shapeRadius
            color: win.islandColor
            borderColor: win.edgeColor
            litTheme: win.themeData
            fading: canvas.opacity < 1
            readonly property Item current: ({ rest: restView, moment: momentView, hover: hoverView, panel: panelView,
                                                launcher: launcherView, clipboard: clipboardView, power: powerView, password: passwordView })[island.view] ?? restView
            contentWidth: held ? win.settingsWidth - 2 * padding : current.implicitWidth
            // At rest, the rest bubble's height always
            contentHeight: held ? win.settingsHeight - 2 * verticalPadding : island.view === "rest" ? win.restContent : current.implicitHeight
            // A notification or a track has two lines: it gets a card's room; a level or a key, a pill's
            readonly property bool roomy: island.view === "moment" && ["notification", "track"].includes(island.moment?.kind ?? "")
            padding: roomy ? win.cardPadding : island.view === "moment" ? win.pillPadding : island.view === "rest" ? win.restPadding : 24
            // a pill at rest, for a level and on hover; what opens is a card, as deep as it is wide
            verticalPadding: island.opened !== "" || roomy ? padding : island.view === "moment" ? win.restPadding / 2 : padding / 2
            centerX: win.width / 2
            resting: island.view === "rest" && !held
            page: island.opened === "panel" ? "panel " + panelView.shownTab + " " + panelView.shownPage
                : island.view === "moment" ? "moment " + momentView.kind : island.opened
            follows: (panelView.active && panelView.folding) || (launcherView.active && launcherView.folding) || (clipboardView.active && clipboardView.folding)

            // A click opens the panel (a notification's moment: on the notifications); the
            // wallpapers and what plays are its tabs
            onHoveredChanged: island.hovered = hovered && !win.landing
            onClicked: button => {
                if (button === Qt.RightButton || island.opened !== "")
                    return;
                else if (island.view === "moment" && island.moment?.kind === "notification")
                    island.open("panel", "notifications");
                else
                    island.open("panel", "");
            }

            // Each view keeps its own distance to the screen's edge, also one that leaves while the
            // next has another height
            function standing(view: Item): real {
                return win.edge === "bottom" ? view.parent.height - view.height : 0;
            }

            // At rest: the time, and the line of what plays
            RestView {
                id: restView
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                readonly property bool active: mainShape.resting
                // Leaves at once, shrinking a little; comes back as the island lands
                opacity: mainShape.held ? 0 : restIn.k     // Settings' empty card shows none of it
                scale: 0.96 + 0.04 * restIn.k
                visible: opacity > 0.01
                Stagger { id: restIn; shown: restView.active; delay: 200 }
                height: win.restContent
                theme: win.themeData
                screenName: win.screen?.name ?? ""
            }
            MomentView {
                id: momentView
                outerRadius: win.islandRadius
                pad: win.cardPadding
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "moment"
                moment: island.moment
                theme: win.themeData
                expanded: island.hovered && island.view === "moment"
                timeLeft: island.timeLeft
                counting: island.counting
                onDismissed: island.endMoment()
            }
            HoverCard {
                id: hoverView
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "hover"
                toPanel: island.view === "panel"
                theme: win.themeData
                screenName: win.screen?.name ?? ""
                onMediaRequested: island.open("panel", "media")
            }
            ControlPanel {
                id: panelView
                bubble: mainShape
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "panel"
                room: mainShape.body.width - 2 * mainShape.padding
                atBottom: win.edge === "bottom"
                // The island's own edge, for its header: at the bottom it moves, and the header with it
                edgeNow: win.edge === "bottom" ? height + 2 * mainShape.paddingNow - mainShape.body.shows : 0
                fromHover: island.fromHover
                hoverClock: hoverView.clock
                resizing: mainShape.resizing
                page: island.page
                tab: island.tab
                onTabRequested: t => { island.tab = t; island.page = ""; }
                theme: win.themeData
                screen: win.screen
                onPageRequested: p => island.page = p
                onDone: island.close()
                // Everything fades, then Settings comes
                onSettingsRequested: tab => {
                    win.settingsTab = tab;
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
                y: mainShape.standing(this)
                active: island.view === "power"
                theme: win.themeData
                onDone: island.close()
            }
            PasswordView {
                id: passwordView
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "password"
                theme: win.themeData
            }
            LauncherView {
                id: launcherView
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "launcher"
                theme: win.themeData
                screen: win.screen
                onDone: island.close()
            }
            ClipboardView {
                id: clipboardView
                anchors.horizontalCenter: parent.horizontalCenter
                y: mainShape.standing(this)
                active: island.view === "clipboard"
                theme: win.themeData
                onDone: island.close()
            }
        }
    }
}
