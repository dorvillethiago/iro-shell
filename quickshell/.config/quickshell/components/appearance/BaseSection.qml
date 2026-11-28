pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Section 1: Dark Base Variant Cards (OLED Black, Minimal, Grayish)
Column {
    id: root

    property var themeData: ({})
    property string fontFamily: ""
    property string selectedBase: "minimal"

    signal baseSelected(string key)

    width: parent ? parent.width : 500
    spacing: 8

    Item {
        width: parent.width
        height: 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "THEME BASE"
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
            text: {
                if (root.selectedBase === "oled") return "OLED Black";
                if (root.selectedBase === "grayish") return "Grayish";
                return "Minimal";
            }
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
        spacing: 12

        readonly property var bases: [
            { key: "oled", name: "OLED Black", bg: "#000000" },
            { key: "minimal", name: "Minimal", bg: "#111111" },
            { key: "grayish", name: "Grayish", bg: "#1a1b1e" }
        ]

        Repeater {
            model: parent.bases

            Rectangle {
                id: baseCard
                required property var modelData
                width: Math.floor((root.width - 24) / 3)
                height: 44
                radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.max(4, Math.round((root.themeData.border_radius ?? 16) * 0.65))

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                color: modelData.bg

                readonly property bool isActive: root.selectedBase === modelData.key
                border.color: isActive ? (root.themeData.accent ?? Defaults.accent) : (baseMouse.containsMouse ? (root.themeData.foreground_muted ?? Defaults.foregroundMuted) : (root.themeData.border ?? Defaults.border))
                border.width: isActive ? 2 : 1

                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    Rectangle {
                        width: baseCard.isActive ? 12 : 6
                        height: 6
                        radius: 3
                        color: baseCard.isActive ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on width {
                            NumberAnimation {
                                duration: Motion.durNormal
                                easing.type: Motion.easeSpring
                                easing.overshoot: Motion.overshootBounce
                            }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    Text {
                        text: baseCard.modelData.name
                        font.family: root.fontFamily
                        font.pixelSize: 12
                        font.bold: baseCard.isActive
                        color: baseCard.isActive ? (root.themeData.foreground ?? Defaults.foreground) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }
                }

                MouseArea {
                    id: baseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.baseSelected(baseCard.modelData.key)
                }
            }
        }
    }
}
