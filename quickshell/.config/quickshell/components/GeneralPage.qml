import QtQuick

// General Settings Page: Theme Base Variants, Dynamic Accent Color Swatches, and Corner Radius Presets
Item {
    id: generalRoot

    property var themeData: ({})
    property string fontFamily: ""

    signal applyRequested(var args)

    Column {
        id: generalCol
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        spacing: 22

        // Section 1: Dark Base Variant Cards
        Column {
            width: parent.width
            spacing: 10

            Text {
                text: "THEME BASE"
                font.family: generalRoot.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: generalRoot.themeData.foreground_muted ?? "#888888"

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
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
                        width: Math.floor((generalCol.width - 24) / 3)
                        height: 48
                        radius: (generalRoot.themeData.border_radius ?? 16) === 0 ? 0 : Math.max(4, Math.round((generalRoot.themeData.border_radius ?? 16) * 0.65))

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        color: modelData.bg

                        readonly property bool isActive: (generalRoot.themeData.base ?? "minimal") === modelData.key
                        border.color: isActive ? (generalRoot.themeData.accent ?? "#90d5ff") : (baseMouse.containsMouse ? (generalRoot.themeData.foreground_muted ?? "#555555") : (generalRoot.themeData.border ?? "#2a2a2a"))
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
                                color: baseCard.isActive ? (generalRoot.themeData.accent ?? "#90d5ff") : (generalRoot.themeData.foreground_muted ?? "#666666")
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
                                font.family: generalRoot.fontFamily
                                font.pixelSize: 12
                                font.bold: baseCard.isActive
                                color: baseCard.isActive ? (generalRoot.themeData.foreground ?? "#ffffff") : (generalRoot.themeData.foreground_muted ?? "#aaaaaa")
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
                            onClicked: generalRoot.applyRequested(["--base", baseCard.modelData.key])
                        }
                    }
                }
            }
        }

        // Section 2: Accent Color Swatches & Auto-Accent Mode
        Column {
            width: parent.width
            spacing: 12

            Item {
                width: parent.width
                height: 14

                Text {
                    anchors.left: parent.left
                    text: "DYNAMIC ACCENT"
                    font.family: generalRoot.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: generalRoot.themeData.foreground_muted ?? "#888888"

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                Text {
                    anchors.right: parent.right
                    text: autoAccentCard.isAuto ? "AUTO (WALLPAPER)" : "MANUAL"
                    font.family: generalRoot.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: autoAccentCard.isAuto ? (generalRoot.themeData.accent ?? "#90d5ff") : (generalRoot.themeData.foreground_muted ?? "#666666")

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }
            }

            // Auto-Accent from Wallpaper Toggle Card
            Rectangle {
                id: autoAccentCard
                width: parent.width
                height: 48
                radius: (generalRoot.themeData.border_radius ?? 16) === 0 ? 0 : Math.max(4, Math.round((generalRoot.themeData.border_radius ?? 16) * 0.65))
                color: isAuto ? (generalRoot.themeData.surface_variant ?? "#222222") : (cardMouse.containsMouse ? (generalRoot.themeData.surface ?? "#181818") : "transparent")
                border.color: isAuto ? (generalRoot.themeData.accent ?? "#90d5ff") : (cardMouse.containsMouse ? (generalRoot.themeData.foreground_muted ?? "#555555") : (generalRoot.themeData.border ?? "#2a2a2a"))
                border.width: isAuto ? 2 : 1

                readonly property bool isAuto: Boolean(generalRoot.themeData.auto_accent)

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
                        font.family: generalRoot.fontFamily
                        font.pixelSize: 18
                        color: autoAccentCard.isAuto ? (generalRoot.themeData.accent ?? "#90d5ff") : (generalRoot.themeData.foreground_muted ?? "#888888")
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "Auto Accent from Wallpaper"
                            font.family: generalRoot.fontFamily
                            font.pixelSize: 12
                            font.bold: autoAccentCard.isAuto
                            color: autoAccentCard.isAuto ? (generalRoot.themeData.foreground ?? "#ffffff") : (generalRoot.themeData.foreground_muted ?? "#aaaaaa")

                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        }

                        Text {
                            text: autoAccentCard.isAuto ? "Harmonizes accent color with active wallpaper" : "Extracts dominant accent color on wallpaper change"
                            font.family: generalRoot.fontFamily
                            font.pixelSize: 10
                            color: generalRoot.themeData.foreground_muted ?? "#666666"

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
                        color: autoAccentCard.isAuto ? (generalRoot.themeData.accent ?? "#90d5ff") : (generalRoot.themeData.surface ?? "#1e1e1e")
                        border.color: autoAccentCard.isAuto ? (generalRoot.themeData.accent ?? "#90d5ff") : (generalRoot.themeData.border ?? "#3a3a3a")
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                        Rectangle {
                            id: switchThumb
                            width: 14
                            height: 14
                            radius: 7
                            color: autoAccentCard.isAuto ? "#111111" : (generalRoot.themeData.foreground_muted ?? "#888888")
                            anchors.verticalCenter: parent.verticalCenter
                            x: autoAccentCard.isAuto ? (parent.width - width - 3) : 3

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
                    onClicked: {
                        let nextState = autoAccentCard.isAuto ? "off" : "on";
                        generalRoot.applyRequested(["--auto-accent", nextState]);
                    }
                }
            }

            // Manual Accent Color Swatches (muted & disabled when Auto Accent is active)
            Row {
                id: swatchesRow
                width: parent.width
                spacing: Math.floor((generalCol.width - (8 * 32)) / 7)
                enabled: !autoAccentCard.isAuto
                opacity: autoAccentCard.isAuto ? 0.35 : 1.0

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

                        readonly property bool isActive: !autoAccentCard.isAuto && ((generalRoot.themeData.accent ?? "").toLowerCase() === modelData.toLowerCase())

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
                            onClicked: generalRoot.applyRequested(["--accent", swatchItem.modelData])
                        }
                    }
                }
            }
        }

        // Section 3: Corner Radius Presets
        Column {
            width: parent.width
            spacing: 10

            Item {
                width: parent.width
                height: 14

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "CORNER RADIUS"
                    font.family: generalRoot.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: generalRoot.themeData.foreground_muted ?? "#888888"

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: (generalRoot.themeData.border_radius ?? 16) + "px"
                    font.family: generalRoot.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: generalRoot.themeData.accent ?? "#90d5ff"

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
                        width: Math.floor((generalCol.width - (5 * 8)) / 6)
                        height: 36
                        radius: Math.min(modelData, 8)
                        color: isActive ? (generalRoot.themeData.surface_variant ?? "#222222") : (radiusMouse.containsMouse ? (generalRoot.themeData.background ?? "#141414") : "transparent")

                        readonly property bool isActive: (generalRoot.themeData.border_radius ?? 16) === modelData
                        border.color: isActive ? (generalRoot.themeData.accent ?? "#90d5ff") : (radiusMouse.containsMouse ? (generalRoot.themeData.foreground_muted ?? "#555555") : (generalRoot.themeData.border ?? "#2a2a2a"))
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
                            font.family: generalRoot.fontFamily
                            font.pixelSize: 11
                            font.bold: radiusPill.isActive
                            color: radiusPill.isActive ? (generalRoot.themeData.foreground ?? "#ffffff") : (generalRoot.themeData.foreground_muted ?? "#888888")

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        MouseArea {
                            id: radiusMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: generalRoot.applyRequested(["--radius", String(radiusPill.modelData)])
                        }
                    }
                }
            }
        }
    }
}
