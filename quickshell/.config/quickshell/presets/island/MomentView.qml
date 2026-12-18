pragma ComponentBehavior: Bound

import QtQuick
import "../../components"

// What just happened, for a moment (IslandState.moment): a level, a notification, a new track,
// Caps Lock. Its size is the island's while it shows.
Item {
    id: view

    property bool active: false
    property var moment: null
    property var theme: ({})

    // What shows: kept while it fades out, so the island doesn't empty as it shrinks
    property var shown: null
    onMomentChanged: if (moment) shown = moment
    readonly property string kind: shown?.kind ?? ""
    readonly property var info: shown?.data ?? ({})

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    readonly property Item current: ({ volume: level, brightness: level, notification: note, track: track, capslock: caps })[kind] ?? level
    implicitWidth: current.implicitWidth
    implicitHeight: current.implicitHeight

    // Volume or brightness: an icon, the level, the number
    Row {
        id: level
        visible: view.kind === "volume" || view.kind === "brightness"
        spacing: 12
        height: 22
        readonly property real value: view.kind === "volume" ? (view.info.value ?? 0) : (view.info.value ?? 0) / 100
        readonly property bool muted: view.kind === "volume" && (view.info.muted ?? false)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.kind === "brightness" ? "󰃠" : level.muted ? "󰝟" : "󰕾"
            color: view.fg
            font.family: Type.glyphs
            font.pixelSize: Type.icon
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 140
            height: 4
            radius: 2
            color: Qt.rgba(view.muted.r, view.muted.g, view.muted.b, 0.3)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, level.value))
                height: parent.height
                radius: 2
                color: level.muted ? view.muted : view.accent
                Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 26
            horizontalAlignment: Text.AlignRight
            text: level.muted ? "off" : String(Math.round(level.value * 100))
            color: view.muted
            font.family: Type.mono
            font.pixelSize: Type.caption
        }
    }

    // A notification: its app's picture, who, the app, one line
    Row {
        id: note
        visible: view.kind === "notification"
        readonly property var notif: view.info.notification ?? null
        spacing: 14
        Rectangle {
            width: 40
            height: 40
            radius: 9
            color: view.surface
            clip: true
            Image {
                id: noteIcon
                anchors.fill: parent
                anchors.margins: (note.notif?.image ?? "") !== "" ? 0 : 5   // an app icon sits inside, a picture fills it
                source: Notifications.resolveIcon(note.notif?.appIcon ?? "", note.notif?.image ?? "")
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 96
                asynchronous: true
            }
            Text {
                visible: noteIcon.status !== Image.Ready
                anchors.centerIn: parent
                text: "󰂚"
                color: view.muted
                font.family: Type.glyphs
                font.pixelSize: Type.icon
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Row {
                spacing: 6
                Text {
                    text: note.notif?.summary ?? ""
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 180)
                }
                Text {
                    text: note.notif?.appName ?? ""
                    color: view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    anchors.baseline: parent.children[0].baseline
                }
            }
            Text {
                text: (note.notif?.body ?? "").replace(/<[^>]*>/g, "").split("\n")[0]
                visible: text !== ""
                color: view.fg
                font.family: Type.sans
                font.pixelSize: Type.caption
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 260)
            }
        }
    }

    // A new track: the cover, the title, the artist
    Row {
        id: track
        visible: view.kind === "track"
        spacing: 14
        Rectangle {
            width: 40
            height: 40
            radius: 7
            color: view.surface
            clip: true
            Image {
                anchors.fill: parent
                source: view.info.artUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 96
                asynchronous: true
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text {
                text: view.info.title ?? ""
                color: view.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 220)
            }
            Text {
                text: view.info.artist ?? ""
                visible: text !== ""
                color: view.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 220)
            }
        }
    }

    Row {
        id: caps
        visible: view.kind === "capslock"
        spacing: 10
        height: 22
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰘲"
            color: view.info.on ? view.accent : view.muted
            font.family: Type.glyphs
            font.pixelSize: Type.icon
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: view.info.on ? "Caps Lock on" : "Caps Lock off"
            color: view.fg
            font.family: Type.sans
            font.pixelSize: Type.body
        }
    }
}
