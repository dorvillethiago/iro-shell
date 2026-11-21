import QtQuick
import Quickshell

// Icon + vertical name of the app selected on this screen's visible workspace.
// Shows the app name (from its .desktop entry); the window title appears on hover.
//
// App changes use a "focus pull": nothing moves. The outgoing icon defocuses
// (blurs) and fades while the incoming one sharpens into the same spot, like a
// camera racking focus. Names only crossfade (blurred text smears), and the
// outgoing tile fades faster so the two names barely overlap. This stays calm
// next to niri's own workspace/column scrolling instead of echoing it.
// Empty workspace -> outgoing defocus only.
Item {
    id: appRoot

    required property string screenName
    property string fontFamily: ""
    property color fgColor: root.themeData.foreground ?? "#e0e0e0"
    property color mutedColor: root.themeData.foreground_muted ?? "#888888"
    property color accentColor: root.themeData.accent ?? "#90d5ff"
    property color bgColor: root.themeData.background ?? "#111111"
    property color borderColor: root.themeData.border ?? "#2a2a2a"
    property int radius: root.themeData.container_radius ?? 16

    // Longest the rotated name may get before eliding (in px, along the sidebar).
    property int maxNameLength: 220
    property int iconSize: 26
    // Corner radius applied to app icons (~22% of size, like a squircle app tile).
    property int iconRadius: Math.round(iconSize * 0.22)

    // --- motion -------------------------------------------------------------
    property int enterDuration: Motion.speedFactor === 0 ? 0 : Math.round(Motion.durSlow * 0.9)     // incoming: sharpen + fade in
    property int exitDuration: Motion.speedFactor === 0 ? 0 : Math.round(Motion.durExit * 0.9)      // outgoing: defocus + fade out (faster)
    property real defocus: Motion.speedFactor === 0 ? 0.0 : 1.0          // blur amount at the out-of-focus end (0..1)

    // --- data ---------------------------------------------------------------
    readonly property var window: Niri.activeWindowByOutput[screenName] ?? null
    readonly property string appId: window?.app_id ?? ""

    // Touch DesktopEntries.applications so the lookup re-runs once entries finish loading.
    readonly property var entry: (DesktopEntries.applications.values, appId ? DesktopEntries.heuristicLookup(appId) : null)

    property string shownTitle: ""
    property var shownId: null          // niri window id currently on screen
    property bool initialized: false

    property Item activeTile: tileA

    function _fill(tile) {
        tile.name = entry?.name || appId || "?";
        tile.iconSource = entry?.icon ? Quickshell.iconPath(entry.icon, true) : "";
    }

    // Window + entry changes can arrive as separate binding updates from one niri
    // event; Qt.callLater coalesces them so we act on the final state once.
    function _sync() {
        const w = window;

        if (!initialized) {
            initialized = true;
            if (w) {
                _fill(activeTile);
                activeTile.opacity = 1;
            }
        } else if (w && w.id === shownId) {
            _fill(activeTile);          // same window: title/entry refresh, no motion
        } else if (w || shownId !== null) {
            _transition(w);             // different window, or window -> empty
        }

        if (w) shownTitle = w.title ?? "";
        shownId = w?.id ?? null;
    }

    function _transition(w) {
        // Every tile that isn't the incoming one leaves - including one that was
        // already mid-exit from an interrupted transition. (Only fading the active
        // tile left a stale tile frozen at partial opacity when switching very fast
        // onto an empty workspace.) Each tile continues from its current state.
        let incoming = null;
        if (w) {
            // Reuse whichever tile is less visible, to minimise any snap.
            incoming = tileA.opacity <= tileB.opacity ? tileA : tileB;
            if (incoming === activeTile && tileA.opacity === tileB.opacity)
                incoming = activeTile === tileA ? tileB : tileA;
        }

        for (const t of [tileA, tileB])
            if (t !== incoming) t.leave();

        if (incoming) {
            _fill(incoming);
            incoming.enter();
            activeTile = incoming;
        }
    }

    onWindowChanged: Qt.callLater(_sync)
    onEntryChanged: Qt.callLater(_sync)
    Component.onCompleted: Qt.callLater(_sync)

    // --- layout -------------------------------------------------------------
    implicitWidth: activeTile.implicitWidth
    implicitHeight: activeTile.implicitHeight

    component Tile: AppTile {
        id: t
        anchors.centerIn: parent
        opacity: 0

        // Focus pull, owned per tile so interrupting one transition never strands
        // the other tile mid-animation.
        function enter() {
            exitAnim.stop();
            if (appRoot.enterDuration === 0) {
                blur = 0;
                opacity = 1;
                return;
            }
            opacity = 0;
            blur = appRoot.defocus;
            enterAnim.restart();
        }
        function leave() {
            enterAnim.stop();
            if (appRoot.exitDuration === 0) {
                blur = 0;
                opacity = 0;
                return;
            }
            if (opacity > 0) exitAnim.restart();
        }

        ParallelAnimation {
            id: enterAnim
            NumberAnimation {
                target: t; property: "opacity"; to: 1
                duration: appRoot.enterDuration * 0.8; easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: t; property: "blur"; to: 0
                duration: appRoot.enterDuration; easing.type: Easing.OutQuart
            }
        }
        ParallelAnimation {
            id: exitAnim
            NumberAnimation {
                target: t; property: "opacity"; to: 0
                duration: appRoot.exitDuration; easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: t; property: "blur"; to: appRoot.defocus
                duration: appRoot.exitDuration; easing.type: Easing.OutQuad
            }
        }
        hovered: hover.containsMouse
        fontFamily: appRoot.fontFamily
        fgColor: appRoot.fgColor
        mutedColor: appRoot.mutedColor
        accentColor: appRoot.accentColor
        iconSize: appRoot.iconSize
        iconRadius: appRoot.iconRadius
        maxNameLength: appRoot.maxNameLength
    }

    Tile { id: tileA }
    Tile { id: tileB }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        enabled: appRoot.window !== null
    }

    // Window title tooltip, popping out to the right of the sidebar.
    PopupWindow {
        visible: hover.containsMouse && appRoot.shownTitle !== "" && appRoot.window !== null
        color: "transparent"
        implicitWidth: tip.implicitWidth
        implicitHeight: tip.implicitHeight

        // Anchor to the full-width widget so the tip starts just past the sidebar edge.
        anchor.item: appRoot
        anchor.rect.x: appRoot.width + 10
        anchor.rect.y: appRoot.height / 2
        anchor.gravity: Edges.Right
        anchor.edges: Edges.Left

        Rectangle {
            id: tip
            implicitWidth: Math.min(tipText.implicitWidth, 480) + 20
            implicitHeight: tipText.implicitHeight + 12
            radius: Math.min(appRoot.radius, height / 2)
            color: appRoot.bgColor
            border.width: 1
            border.color: appRoot.borderColor

            Text {
                id: tipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 480)
                text: appRoot.shownTitle
                color: appRoot.fgColor
                font.family: appRoot.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }
}
