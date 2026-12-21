pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../pages"

// The pointer rests on the island: the time large, the date, and on the other side what plays
// (with how far along) and the workspaces.
Item {
    id: card

    property bool active: false
    signal mediaRequested()         // what plays was clicked: the media center
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property string screenName: ""

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.support_color ?? theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color warning: theme.warning ?? Defaults.warning

    // Its parts arrive one after another while the island grows into it, and leave together
    visible: active || dotsIn.k > 0
    Stagger { id: clockIn; shown: card.active; delay: 110 }
    Stagger { id: dateIn; shown: card.active; delay: 150 }
    Stagger { id: trackIn; shown: card.active; delay: 190 }
    Stagger { id: progressIn; shown: card.active; delay: 225 }
    Stagger { id: dotsIn; shown: card.active; delay: 260 }

    implicitWidth: 480
    implicitHeight: 84

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        // On a laptop, the battery above the clock, small: the accent on the charger, red when low
        Row {
            objectName: "hoverBattery"
            visible: BatteryState.present
            spacing: 4
            opacity: clockIn.k
            transform: Translate { x: card.active ? 0 : (1 - clockIn.k) * 14; y: clockIn.rise }
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: BatteryState.glyph
                color: BatteryState.plugged ? card.accent : BatteryState.low ? card.urgent : BatteryState.runningLow ? card.warning : card.muted
                font.family: Type.glyphs
                font.pixelSize: Type.caption
            }
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: BatteryState.percent + "%"
                color: BatteryState.low ? card.urgent : BatteryState.runningLow ? card.warning : card.muted
                font.family: Type.sans
                font.pixelSize: Type.badge
                font.features: { "tnum": 1 }
            }
        }
        Text {
            textFormat: Text.PlainText
            opacity: clockIn.k
            // leaving, it drifts right, toward where the control center's time comes in
            transform: Translate { x: card.active ? 0 : (1 - clockIn.k) * 14; y: clockIn.rise }
            text: Qt.formatTime(clock.date, "hh:mm")
            color: card.fg
            font.family: Type.sans
            font.weight: Type.strong      // the owner's choice: Geist SemiBold for the large clock
            font.pixelSize: 30
        }
        Text {
            textFormat: Text.PlainText
            opacity: dateIn.k
            transform: Translate { x: card.active ? 0 : (1 - dateIn.k) * 14; y: dateIn.rise }
            text: Qt.formatDate(clock.date, "dddd, d MMMM")
            color: card.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }

    // What plays: a click opens the media center (the bar under it seeks)
    MouseArea {
        x: side.x + trackRow.x
        y: side.y + trackRow.y
        width: trackRow.width
        height: trackRow.height
        visible: trackRow.visible
        cursorShape: Qt.PointingHandCursor
        onClicked: card.mediaRequested()
    }

    Column {
        id: side
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        Row {
            id: trackRow
            opacity: trackIn.k
            transform: Translate { y: trackIn.rise }
            visible: MediaState.hasMedia && MediaState.title !== ""
            anchors.right: parent.right
            spacing: 12
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    text: MediaState.title
                    color: card.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 180)
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    visible: text !== ""
                    text: MediaState.artist
                    color: card.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 180)
                    horizontalAlignment: Text.AlignRight
                }
            }
            RoundedPicture {
                width: 32
                height: 32
                radius: card.rr(7)
                color: card.surface
                tint: card.accent
                source: MediaState.artUrl
            }
        }
        // How far along: read while shown (players don't announce the position). Where the
        // player allows it, a click or a drag on it seeks: it thickens under the pointer, and the
        // time it points at shows beside it
        Item {
            id: progress
            opacity: progressIn.k
            transform: Translate { y: progressIn.rise }
            visible: MediaState.hasMedia && MediaState.length > 0
            anchors.right: parent.right
            width: 170
            height: 3
            property real at: 0
            // A seek, until the player reports it (it takes a moment): the bar keeps the time chosen
            property real sought: -1
            property double soughtAt: 0
            readonly property bool canSeek: MediaState.player?.canSeek ?? false
            readonly property bool touched: canSeek && (seekArea.containsMouse || seekArea.pressed)
            // Thin, and thicker under the pointer: two bars on whole pixels, one fading into the
            // other (a height easing between them shimmers on the half pixels)
            Repeater {
                model: [3, 5]
                Rectangle {
                    required property int modelData
                    y: Math.round((progress.height - modelData) / 2)
                    width: progress.width
                    height: modelData
                    radius: card.rr(modelData / 2)
                    color: Qt.rgba(card.muted.r, card.muted.g, card.muted.b, 0.3)
                    opacity: (modelData === 5) === progress.touched ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, progress.at))
                        height: parent.height
                        radius: parent.radius
                        color: card.accent
                    }
                }
            }
            Text {
                textFormat: Text.PlainText
                anchors.right: parent.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                opacity: progress.touched ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                text: {
                    const t = Math.max(0, Math.round(progress.at * MediaState.length));
                    return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0");
                }
                color: card.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
                font.features: { "tnum": 1 }
            }
            MouseArea {
                id: seekArea
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 16
                enabled: progress.canSeek
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function to(x: real): real { return Math.max(0, Math.min(1, x / width)); }
                onPressed: mouse => progress.at = to(mouse.x)
                onPositionChanged: mouse => { if (pressed) progress.at = to(mouse.x); }
                onReleased: {
                    progress.sought = progress.at;
                    progress.soughtAt = Date.now();
                    send.restart();
                }
            }
            // Clicks in quick succession make one seek, to the last: a player handed seeks faster
            // than it makes them drops some, and answers the rest out of order
            Timer {
                id: send
                interval: 250
                onTriggered: {
                    if (MediaState.player && progress.sought >= 0) {
                        MediaState.player.position = progress.sought * MediaState.length;
                        progress.soughtAt = Date.now();
                    }
                }
            }
            Timer {
                interval: 1000
                repeat: true
                triggeredOnStart: true
                running: card.active && progress.visible && !seekArea.pressed && !send.running
                onTriggered: {
                    const now = MediaState.length > 0 ? Math.max(0, Math.min(1, MediaState.position() / MediaState.length)) : 0;
                    if (progress.sought >= 0) {
                        // a second of music either way counts as arrived
                        if (Math.abs(now - progress.sought) * MediaState.length > 1.5 && Date.now() - progress.soughtAt < 3000)
                            return;
                        progress.sought = -1;
                    }
                    progress.at = now;
                }
            }
        }
        IslandDots {
            opacity: dotsIn.k
            transform: Translate { y: dotsIn.rise }
            anchors.right: parent.right
            screenName: card.screenName
            theme: card.theme
        }
    }
}
