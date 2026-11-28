pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Section 3: Corner Radius Presets
Column {
    id: root

    property var themeData: ({})
    property string fontFamily: ""
    property int selectedRadius: 16

    signal radiusSelected(int radius)

    width: parent ? parent.width : 500
    spacing: 8

    Item {
        width: parent.width
        height: 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "CORNER RADIUS"
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.8
            color: root.themeData.foreground_muted ?? Defaults.foregroundMuted

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.selectedRadius + "px"
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: root.themeData.accent ?? Defaults.accent

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    Row {
        width: parent.width
        spacing: 8

        readonly property var radii: [0, 8, 12, 16, 20, 24]

        Repeater {
            model: parent.radii

            Rectangle {
                id: radiusPill
                required property int modelData
                width: Math.floor((root.width - (5 * 8)) / 6)
                height: 34
                radius: Math.min(modelData, 8)
                color: isActive ? (root.themeData.surface_variant ?? Defaults.surfaceVariant) : (radiusMouse.containsMouse ? (root.themeData.background ?? Defaults.background) : "transparent")

                readonly property bool isActive: root.selectedRadius === modelData
                border.color: isActive ? (root.themeData.accent ?? Defaults.accent) : (radiusMouse.containsMouse ? (root.themeData.foreground_muted ?? Defaults.foregroundMuted) : (root.themeData.border ?? Defaults.border))
                border.width: isActive ? 2 : 1

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Text {
                    anchors.centerIn: parent
                    text: radiusPill.modelData + "px"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.bold: radiusPill.isActive
                    color: radiusPill.isActive ? (root.themeData.foreground ?? Defaults.foreground) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                MouseArea {
                    id: radiusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.radiusSelected(radiusPill.modelData)
                }
            }
        }
    }
}
