pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Section 2: Accent Color Swatches & Auto-Accent Mode
Column {
    id: root

    property var themeData: ({})
    property string fontFamily: ""
    property bool isAuto: false
    property string selectedAccent: Defaults.accent

    signal toggleAuto()
    signal accentSelected(string color)

    width: parent ? parent.width : 500
    spacing: 10

    Item {
        width: parent.width
        height: 14

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "DYNAMIC ACCENT"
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
            text: root.isAuto ? "AUTO (WALLPAPER)" : "MANUAL"
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: root.isAuto ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    // Auto-Accent from Wallpaper Toggle Card
    Rectangle {
        id: autoAccentCard
        width: parent.width
        height: 44
        radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.max(4, Math.round((root.themeData.border_radius ?? 16) * 0.65))
        color: root.isAuto ? (root.themeData.surface_variant ?? Defaults.surfaceVariant) : (cardMouse.containsMouse ? (root.themeData.surface ?? Defaults.surface) : "transparent")
        border.color: root.isAuto ? (root.themeData.accent ?? Defaults.accent) : (cardMouse.containsMouse ? (root.themeData.foreground_muted ?? Defaults.foregroundMuted) : (root.themeData.border ?? Defaults.border))
        border.width: root.isAuto ? 2 : 1

        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Text {
                text: "󰸉"
                font.family: root.fontFamily
                font.pixelSize: 18
                color: root.isAuto ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: "Auto Accent from Wallpaper"
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.bold: root.isAuto
                    color: root.isAuto ? (root.themeData.foreground ?? Defaults.foreground) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)

                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }

                Text {
                    text: root.isAuto ? "Harmonizes accent color with active wallpaper" : "Extracts dominant accent color on wallpaper change"
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    color: root.themeData.foreground_muted ?? Defaults.foregroundMuted

                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
            }
        }

        // Switch Toggle on the right
        Item {
            width: 36
            height: 20
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                id: switchTrack
                anchors.fill: parent
                radius: 10
                color: root.isAuto ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.surface ?? Defaults.surface)
                border.color: root.isAuto ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.border ?? Defaults.border)
                border.width: 1

                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                Rectangle {
                    id: switchThumb
                    width: 14
                    height: 14
                    radius: 7
                    color: root.isAuto ? Defaults.accentText : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.isAuto ? (parent.width - width - 3) : 3

                    Behavior on x {
                        NumberAnimation {
                            duration: Motion.durNormal
                            easing.type: Motion.easeSpring
                            easing.overshoot: Motion.overshootBounce
                        }
                    }
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
            }
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleAuto()
        }
    }

    // Manual Accent Color Swatches (muted & disabled when Auto Accent is active)
    Row {
        id: swatchesRow
        width: parent.width
        spacing: Math.floor((root.width - (8 * 32)) / 7)
        enabled: !root.isAuto
        opacity: root.isAuto ? 0.35 : 1.0

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.durNormal
                easing.type: Motion.easeStandard
            }
        }

        readonly property var accents: [
            "#e0e0e0",
            "#90d5ff",
            "#4ade80",
            "#f472b6",
            "#fbbf24",
            "#e06c75",
            "#c678dd",
            "#ffffff"
        ]

        Repeater {
            model: parent.accents

            Item {
                id: swatchItem
                required property string modelData
                width: 32
                height: 32

                readonly property bool isActive: !root.isAuto && ((root.selectedAccent ?? "").toLowerCase() === modelData.toLowerCase())

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: "transparent"
                    border.color: swatchItem.modelData
                    border.width: 2

                    opacity: swatchItem.isActive ? 1.0 : (swatchMouse.containsMouse ? 0.6 : 0.0)
                    scale: swatchItem.isActive ? 1.0 : (swatchMouse.containsMouse ? 0.96 : 0.6)

                    Behavior on opacity {
                        NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Motion.durFast
                            easing.type: Motion.easeSpring
                            easing.overshoot: Motion.overshootBounce
                        }
                    }
                }

                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    anchors.centerIn: parent
                    color: swatchItem.modelData

                    scale: !swatchesRow.enabled ? 1.0 : (swatchMouse.pressed ? Motion.scalePress : (swatchMouse.containsMouse ? 1.15 : (swatchItem.isActive ? 1.05 : 1.0)))
                    Behavior on scale {
                        NumberAnimation {
                            duration: Motion.durFast
                            easing.type: Motion.easeSpring
                            easing.overshoot: Motion.overshootBounce
                        }
                    }
                }

                MouseArea {
                    id: swatchMouse
                    anchors.fill: parent
                    hoverEnabled: swatchesRow.enabled
                    cursorShape: swatchesRow.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.accentSelected(swatchItem.modelData)
                }
            }
        }
    }
}
