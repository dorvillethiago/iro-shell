pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Who sent notifications and how many. Never what they say: anyone can see this screen.
Row {
    id: notices
    required property var themeData
    property var list: []
    property real maxWidth: 320
    readonly property real share: (maxWidth - spacing * (list.length - 1)) / Math.max(1, list.length)   // of each
    spacing: 16
    layoutDirection: Qt.RightToLeft

    Repeater {
        model: notices.list
        Row {
            id: chip
            required property var modelData
            spacing: 6
            Text {
                width: Math.min(implicitWidth, Math.max(0, notices.share - count.width - chip.spacing))
                text: chip.modelData.app
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: notices.themeData.foreground_muted ?? Defaults.foregroundMuted
                font.family: Type.sans
                font.pixelSize: Type.heading
            }
            Text {
                id: count
                text: chip.modelData.count
                textFormat: Text.PlainText
                color: notices.themeData.foreground ?? Defaults.foreground
                font.family: Type.sans
                font.pixelSize: Type.heading
                font.weight: Type.strong
                font.features: { "tnum": 1 }
            }
        }
    }
}
