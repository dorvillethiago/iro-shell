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
        Text {
            opacity: clockIn.k
            transform: Translate { y: clockIn.rise }
            text: Qt.formatTime(clock.date, "hh:mm")
            color: card.fg
            font.family: Type.mono
            font.weight: Font.ExtraBold   // the owner's choice: the font's heaviest (it has no Black), for the large clock
            font.pixelSize: 30
        }
        Text {
            opacity: dateIn.k
            transform: Translate { y: dateIn.rise }
            text: Qt.formatDate(clock.date, "dddd, d MMMM")
            color: card.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }

    Column {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        Row {
            opacity: trackIn.k
            transform: Translate { y: trackIn.rise }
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
            opacity: progressIn.k
            transform: Translate { y: progressIn.rise }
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
            opacity: dotsIn.k
            transform: Translate { y: dotsIn.rise }
            anchors.right: parent.right
            screenName: card.screenName
            theme: card.theme
        }
    }
}
