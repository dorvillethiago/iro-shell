pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "."

// Active window icon on this screen's visible workspace (raw, no container, no label).
//
// App changes use a "focus pull": nothing moves. The outgoing icon defocuses
// (blurs) and fades while the incoming one sharpens into the same spot, like a
// camera racking focus. Empty workspace -> outgoing defocus only.
Item {
    id: appRoot

    required property string screenName
    property string fontFamily: ""
    property color fgColor: root.themeData.foreground ?? Defaults.foreground
    property color mutedColor: root.themeData.foreground_muted ?? Defaults.foregroundMuted
    property color accentColor: root.themeData.accent ?? Defaults.accent
    property color bgColor: root.themeData.background ?? Defaults.background
    property color borderColor: root.themeData.border ?? Defaults.border
    property int radius: root.themeData.container_radius ?? 16

    property int iconSize: 26
    property int iconRadius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.round(iconSize * 0.22)

    // --- motion -------------------------------------------------------------
    property int enterDuration: Motion.speedFactor === 0 ? 0 : Math.round(Motion.durSlow * 0.9)     // incoming: sharpen + fade in
    property int exitDuration: Motion.speedFactor === 0 ? 0 : Math.round(Motion.durExit * 0.9)      // outgoing: defocus + fade out (faster)
    property real defocus: Motion.speedFactor === 0 ? 0.0 : 1.0          // blur amount at the out-of-focus end (0..1)

    // --- data ---------------------------------------------------------------
    readonly property var window: Niri.activeWindowByOutput[screenName] ?? null
    readonly property string appId: window?.app_id ?? ""

    // Touch DesktopEntries.applications so the lookup re-runs once entries finish loading.
    readonly property var entry: (DesktopEntries.applications.values, appId ? DesktopEntries.heuristicLookup(appId) : null) // qmllint disable comma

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
        let incoming = null;
        if (w) {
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
    width: parent ? parent.width : iconSize
    height: iconSize

    component Tile: AppTile {
        id: t
        anchors.centerIn: parent
        opacity: 0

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
    }

    Tile { id: tileA }
    Tile { id: tileB }

    MouseArea {
        id: hover
        width: appRoot.iconSize
        height: appRoot.iconSize
        anchors.centerIn: parent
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
            radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(appRoot.radius, height / 2)
            color: appRoot.bgColor
            border.width: 1
            border.color: appRoot.borderColor

            Text {
                id: tipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 480)
                text: appRoot.shownTitle
                textFormat: Text.PlainText
                color: appRoot.fgColor
                font.family: appRoot.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }
}
