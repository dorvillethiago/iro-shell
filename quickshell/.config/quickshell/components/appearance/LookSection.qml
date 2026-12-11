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
    signal chosen(string base, string step)

    readonly property var bases: [{ label: "OLED", value: "oled" }, { label: "Charcoal", value: "minimal" }, { label: "Gray", value: "grayish" }]
    readonly property var steps: [{ label: "None", value: "none" }, { label: "Accent", value: "accent" }, { label: "Soft", value: "soft" }, { label: "Rich", value: "rich" }]
    readonly property int labelWidth: 62
    readonly property int gap: 10
    readonly property real tileWidth: (width - labelWidth - gap * (steps.length - 1)) / steps.length

    title: "Look"
    description: "How dark the desktop is, and how far the accent's color spreads"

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
                    selected: row.modelData.value === section.base && modelData.value === section.step
                    onClicked: section.chosen(row.modelData.value, modelData.value)
                }
            }
        }
    }
}
