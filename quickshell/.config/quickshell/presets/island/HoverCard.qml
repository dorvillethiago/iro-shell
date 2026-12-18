pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../components"

// The pointer rests on the island: the time large, the date, and on the other side what plays
// (with how far along) and the workspaces.
Item {
    id: card

    property bool active: false
    property var theme: ({})
    property string screenName: ""

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.support_color ?? theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    implicitWidth: 420
    implicitHeight: 64

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Text {
            text: Qt.formatTime(clock.date, "hh:mm")
            color: card.fg
            font.family: Type.mono
            font.pixelSize: 28
        }
        Text {
            text: Qt.formatDate(clock.date, "dddd, d MMMM")
            color: card.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }

    Column {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Row {
            visible: MediaState.hasMedia && MediaState.title !== ""
            anchors.right: parent.right
            spacing: 12
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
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
            Rectangle {
                width: 32
                height: 32
                radius: 7
                color: card.surface
                clip: true
                Image {
                    anchors.fill: parent
                    source: MediaState.artUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 96
                    asynchronous: true
                }
            }
        }
        // How far along: read while shown (players don't announce the position)
        Rectangle {
            id: progress
            visible: MediaState.hasMedia && MediaState.length > 0
            anchors.right: parent.right
            width: 170
            height: 3
            radius: 1.5
            color: Qt.rgba(card.muted.r, card.muted.g, card.muted.b, 0.3)
            property real at: 0
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, progress.at))
                height: parent.height
                radius: 1.5
                color: card.accent
            }
            Timer {
                interval: 1000
                repeat: true
                triggeredOnStart: true
                running: card.active && progress.visible
                onTriggered: progress.at = MediaState.length > 0 ? MediaState.position() / MediaState.length : 0
            }
        }
        IslandDots {
            anchors.right: parent.right
            screenName: card.screenName
            theme: card.theme
        }
    }
}
