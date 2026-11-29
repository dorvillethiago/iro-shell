pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Who sent notifications and how many. Never what they say: anyone can see this screen.
Row {
    id: notices
    required property var themeData
    property var list: []
    readonly property color fg: themeData.foreground ?? Defaults.foreground
    spacing: 8
    layoutDirection: Qt.RightToLeft

    Repeater {
        model: notices.list
        Rectangle {
            id: chip
            required property var modelData
            width: line.width + 28
            height: 36
            radius: (notices.themeData.border_radius ?? 16) === 0 ? 0 : 12
            color: Qt.rgba(0, 0, 0, 0.42)
            border.width: 1
            border.color: Qt.alpha(notices.fg, 0.16)
            Row {
                id: line
                anchors.centerIn: parent
                spacing: 10
                Text {
                    width: Math.min(implicitWidth, 140)
                    text: chip.modelData.app
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: notices.fg
                    font.family: Type.sans
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }
                Text {
                    text: chip.modelData.count
                    color: notices.themeData.accent ?? Defaults.accent
                    font.family: Type.mono
                    font.pixelSize: 14
                    font.bold: true
                }
            }
        }
    }
}
