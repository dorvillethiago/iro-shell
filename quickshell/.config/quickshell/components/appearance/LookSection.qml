pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// Darkness down the side, how much of the accent's color across: one choice for both.
SettingsSection {
    id: section
    property string base: "minimal"
    property string step: "accent"
    property string accent: Defaults.accent
    // The wallpaper chooses: the grid shows its pick, and saving makes a new one.
    property bool isAuto: false
    property string support: "off"   // the support color's mode, and the wallpaper's hues for it
    property var hues: []
    signal chosen(string base, string step)
    signal toggleAuto()

    readonly property var bases: [{ label: "OLED", value: "oled" }, { label: "Charcoal", value: "minimal" }, { label: "Gray", value: "grayish" }]
    readonly property var steps: [{ label: "Accent", value: "accent" }, { label: "Soft", value: "soft" }, { label: "Rich", value: "rich" }]
    readonly property int labelWidth: 62
    readonly property int gap: 10
    readonly property real tileWidth: (width - labelWidth - gap * (steps.length - 1)) / steps.length

    title: "Look"
    description: isAuto ? "Follows the wallpaper" : "How dark the desktop is, and how far the accent's color spreads"
    action: Row {
        spacing: 10
        Label { theme: section.theme; text: "Match wallpaper"; anchors.verticalCenter: parent.verticalCenter }
        Toggle { theme: section.theme; on: section.isAuto; onClicked: section.toggleAuto(); anchors.verticalCenter: parent.verticalCenter }
    }

    Row {
        x: section.labelWidth
        spacing: section.gap
        Repeater {
            model: section.steps
            Label {
                required property var modelData
                theme: section.theme
                width: section.tileWidth
                horizontalAlignment: Text.AlignHCenter
                text: modelData.label
                muted: modelData.value !== section.step
                font.weight: modelData.value === section.step ? Type.strong : Font.Normal
            }
        }
    }

    Repeater {
        model: section.bases
        Row {
            id: row
            required property var modelData
            spacing: section.gap
            Label {
                theme: section.theme
                width: section.labelWidth - section.gap
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.label
                muted: row.modelData.value !== section.base
                font.weight: row.modelData.value === section.base ? Type.strong : Font.Normal
            }
            Repeater {
                model: section.steps
                LookTile {
                    required property var modelData
                    theme: section.theme
                    width: section.tileWidth
                    height: Math.round(section.tileWidth * 0.6)
                    baseKey: row.modelData.value
                    step: modelData.value
                    accent: section.accent
                    support: section.support
                    hues: section.hues
                    selected: row.modelData.value === section.base && modelData.value === section.step
                    enabled: !section.isAuto
                    opacity: section.isAuto && !selected ? 0.35 : 1.0
                    Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    onClicked: section.chosen(row.modelData.value, modelData.value)
                }
            }
        }
    }
}
