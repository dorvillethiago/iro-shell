pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Section 4: Animation Speed Presets & Live Motion Preview
Column {
    id: root

    property var themeData: ({})
    property string fontFamily: ""
    property real selectedSpeed: 1.0

    signal speedSelected(real speed)

    width: parent ? parent.width : 500
    spacing: 8

    Item {
        width: parent.width
        height: 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "ANIMATION SPEED"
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
                const cur = root.selectedSpeed;
                if (cur === 0.0) return "Instant (0ms)";
                if (cur <= 0.6) return "Snappy (" + Math.round(240 * cur) + "ms)";
                if (cur >= 1.4) return "Smooth (" + Math.round(240 * cur) + "ms)";
                return "Default (" + Math.round(240 * cur) + "ms)";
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

    // Interactive Live Motion Preview Track (visually glides on speed change)
    Rectangle {
        width: parent.width
        height: 18
        radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : 9
        color: root.themeData.surface ?? Defaults.surface
        border.color: root.themeData.border ?? Defaults.border
        border.width: 1

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        Rectangle {
            id: previewSlider
            width: 28
            height: 12
            radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : 6
            anchors.verticalCenter: parent.verticalCenter
            color: root.themeData.accent ?? Defaults.accent

            property bool movedRight: false
            x: movedRight ? (parent.width - width - 3) : 3

            Behavior on x {
                NumberAnimation {
                    duration: root.selectedSpeed === 0 ? 0 : Math.max(1, Math.round(240 * root.selectedSpeed))
                    easing.type: root.selectedSpeed === 0 ? Easing.Linear : Motion.easeStandard
                }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        Text {
            anchors.centerIn: parent
            text: root.selectedSpeed === 0 ? "Zero animation delay" : "Live timing test track"
            font.family: root.fontFamily
            font.pixelSize: 9
            color: root.themeData.foreground_muted ?? Defaults.foregroundMuted
            opacity: 0.55
        }
    }

    Row {
        width: parent.width
        spacing: 8

        readonly property var speeds: [
            { label: "Off", value: 0.0, desc: "0x" },
            { label: "Fast", value: 0.6, desc: "0.6x" },
            { label: "Normal", value: 1.0, desc: "1.0x" },
            { label: "Smooth", value: 1.4, desc: "1.4x" }
        ]

        Repeater {
            model: parent.speeds

            Rectangle {
                id: speedPill
                required property var modelData
                width: Math.floor((root.width - (3 * 8)) / 4)
                height: 34
                radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(8, Math.round((root.themeData.border_radius ?? 16) * 0.5))
                color: isActive ? (root.themeData.surface_variant ?? Defaults.surfaceVariant) : (speedMouse.containsMouse ? (root.themeData.background ?? Defaults.background) : "transparent")

                readonly property bool isActive: Math.abs(root.selectedSpeed - modelData.value) < 0.05
                border.color: isActive ? (root.themeData.accent ?? Defaults.accent) : (speedMouse.containsMouse ? (root.themeData.foreground_muted ?? Defaults.foregroundMuted) : (root.themeData.border ?? Defaults.border))
                border.width: isActive ? 2 : 1

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: speedPill.modelData.label
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.bold: speedPill.isActive
                        color: speedPill.isActive ? (root.themeData.foreground ?? Defaults.foreground) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    Text {
                        text: speedPill.modelData.desc
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: speedPill.isActive ? (root.themeData.accent ?? Defaults.accent) : Qt.rgba(1, 1, 1, 0.3)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }
                }

                MouseArea {
                    id: speedMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.speedSelected(speedPill.modelData.value);
                        previewSlider.movedRight = !previewSlider.movedRight;
                    }
                }
            }
        }
    }
}
