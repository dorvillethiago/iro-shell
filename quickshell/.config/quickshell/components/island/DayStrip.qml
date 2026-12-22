pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Today and the six days after it, today on a tile of its own, the rest fading out
Row {
    id: strip

    property date today
    property color fg: Defaults.foreground
    property color muted: Defaults.foregroundMuted
    property color accent: Defaults.accent
    property color surface: Defaults.surfaceVariant
    property real radius: 9

    Repeater {
        model: 7
        Item {
            id: day
            required property int index
            readonly property bool now: index === 0
            readonly property date date: new Date(strip.today.getFullYear(), strip.today.getMonth(), strip.today.getDate() + index)
            readonly property string name: Qt.formatDate(date, "ddd")
            width: 28
            height: 36
            opacity: [1, 1, 0.9, 0.75, 0.55, 0.38, 0.2][index]
            Rectangle {
                visible: day.now
                anchors.fill: parent
                radius: strip.radius
                color: strip.surface
            }
            Text {
                textFormat: Text.PlainText
                objectName: "dayName"
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                text: day.now ? day.name.slice(0, 3) : day.name.charAt(0).toUpperCase()
                color: day.now ? strip.fg : strip.muted
                font.family: Type.sans
                font.pixelSize: Type.badge
                font.weight: day.now ? Type.strong : Font.Normal
            }
            Text {
                textFormat: Text.PlainText
                objectName: "dayNumber"
                anchors.horizontalCenter: parent.horizontalCenter
                y: day.now ? 15 : 17
                text: day.date.getDate()
                color: day.now ? strip.accent : strip.muted
                font.family: Type.sans
                font.pixelSize: day.now ? 14 : Type.body
                font.weight: day.now ? Type.strong : Font.Normal
                font.features: { "tnum": 1 }
            }
        }
    }
}
