pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// Accent color: taken from the wallpaper, or one of the swatches.
SettingsSection {
    id: section
    property bool isAuto: false
    property string selectedAccent: Defaults.accent
    signal toggleAuto()
    signal accentSelected(string color)

    title: "Accent color"
    description: isAuto ? "Follows the wallpaper" : "Choose a color, or follow the wallpaper"
    action: Row {
        spacing: 10
        Label { theme: section.theme; text: "Match wallpaper"; anchors.verticalCenter: parent.verticalCenter }
        Toggle { theme: section.theme; on: section.isAuto; onClicked: section.toggleAuto(); anchors.verticalCenter: parent.verticalCenter }
    }

    Row {
        id: swatches
        width: parent.width
        spacing: (width - 8 * 32) / 7
        enabled: !section.isAuto
        opacity: section.isAuto ? 0.35 : 1.0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        Repeater {
            model: [
                "#e0e0e0",
                "#90d5ff",
                "#4ade80",
                "#f472b6",
                "#fbbf24",
                "#e06c75",
                "#c678dd",
                "#ffffff"
            ]

            Item {
                id: swatch
                required property string modelData
                readonly property bool active: !section.isAuto && section.selectedAccent.toLowerCase() === modelData
                width: 32
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: "transparent"
                    border.color: swatch.modelData
                    border.width: 2
                    opacity: swatch.active ? 1.0 : (mouse.containsMouse ? 0.6 : 0.0)
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    radius: 12
                    color: swatch.modelData
                    scale: mouse.pressed ? Motion.scalePress : 1.0
                    Behavior on scale { NumberAnimation { duration: Motion.durFast } }
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: swatches.enabled; cursorShape: Qt.PointingHandCursor; onClicked: section.accentSelected(swatch.modelData) }
            }
        }
    }
}
