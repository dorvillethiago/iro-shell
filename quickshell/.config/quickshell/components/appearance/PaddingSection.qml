import QtQuick
import ".."

// Section: Internal Padding Presets
Column {
    id: root

    property var themeData: ({})
    property string fontFamily: ""
    property int selectedPadding: 12

    signal paddingSelected(int padding)

    width: parent ? parent.width : 500
    spacing: 8

    Item {
        width: parent.width
        height: 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "INTERNAL PADDING"
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.8
            color: root.themeData.foreground_muted ?? "#888888"

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.selectedPadding + "px"
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: root.themeData.accent ?? "#90d5ff"

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    Row {
        width: parent.width
        spacing: 8

        readonly property var paddings: [6, 8, 10, 12, 14, 16]

        Repeater {
            model: parent.paddings

            Rectangle {
                id: padPill
                required property int modelData
                width: Math.floor((root.width - (5 * 8)) / 6)
                height: 34
                radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(8, Math.round((root.themeData.border_radius ?? 16) * 0.5))
                color: isActive ? (root.themeData.surface_variant ?? "#222222") : (padMouse.containsMouse ? (root.themeData.background ?? "#141414") : "transparent")

                readonly property bool isActive: root.selectedPadding === modelData
                border.color: isActive ? (root.themeData.accent ?? "#90d5ff") : (padMouse.containsMouse ? (root.themeData.foreground_muted ?? "#555555") : (root.themeData.border ?? "#2a2a2a"))
                border.width: isActive ? 2 : 1

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Text {
                    anchors.centerIn: parent
                    text: padPill.modelData + "px"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.bold: padPill.isActive
                    color: padPill.isActive ? (root.themeData.foreground ?? "#ffffff") : (root.themeData.foreground_muted ?? "#888888")

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                MouseArea {
                    id: padMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.paddingSelected(padPill.modelData)
                }
            }
        }
    }
}
