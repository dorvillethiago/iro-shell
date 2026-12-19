pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../components"

// The island at rest: one thing only. The time; while music plays, what plays instead (its
// cover, its title, the sound's bars). One leaves at once, the other comes in once the island
// has nearly taken its size.
Item {
    id: rest

    property var theme: ({})

    property bool playing: MediaState.isPlaying     // set by the tests
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.support_color ?? theme.accent ?? Defaults.accent
    readonly property Item current: playing ? music : time

    implicitWidth: current.implicitWidth
    implicitHeight: 20

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Text {
        id: time
        anchors.centerIn: parent
        opacity: timeIn.k
        visible: opacity > 0.01
        Stagger { id: timeIn; shown: !rest.playing; delay: 120 }
        text: Qt.formatTime(clock.date, "hh:mm")
        color: rest.fg
        font.family: Type.mono
        font.pixelSize: Type.body
    }

    Row {
        id: music
        anchors.centerIn: parent
        opacity: musicIn.k
        visible: opacity > 0.01
        Stagger { id: musicIn; shown: rest.playing; delay: 120 }
        spacing: 8
        RoundedPicture {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: 5
            color: Qt.rgba(rest.muted.r, rest.muted.g, rest.muted.b, 0.25)
            source: MediaState.artUrl
            sourceWidth: 64
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 180)
            elide: Text.ElideRight
            text: MediaState.title
            color: rest.fg
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        // The sound's bars, each in a slot of its own of a fixed height: a row as tall as its
        // tallest bar would move every bar on each reading (25 a second)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            height: 14
            spacing: 2
            Repeater {
                model: 4
                Item {
                    id: barSlot
                    required property int index
                    width: 3
                    height: 14
                    Rectangle {
                        width: 3
                        height: Math.max(3, Math.min(14, 3 + 11 * (AudioSpectrum.levels[barSlot.index] ?? 0)))
                        y: Math.round((parent.height - height) / 2)
                        radius: 1.5
                        color: rest.accent
                        Behavior on height { NumberAnimation { duration: 65; easing.type: Easing.OutQuad } }
                    }
                }
            }
        }
    }
}
