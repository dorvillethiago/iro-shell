pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// Folder icons: each choice shows its folder in the base and accent being drafted.
SettingsSection {
    id: section
    property string current: "muted"
    property color gray
    property color light
    property color accent
    readonly property var choices: [{ label: "Gray", value: "neutral" }, { label: "Muted", value: "muted" }, { label: "Accent", value: "accent" }, { label: "Off", value: "original" }]
    signal chosen(string value)
    title: "Folder icons"
    description: "In Files and other GTK apps"

    Row {
        width: parent.width
        spacing: 8
        Repeater {
            model: section.choices
            OptionButton {
                id: option
                required property var modelData
                theme: section.theme
                width: (section.width - 8 * (section.choices.length - 1)) / section.choices.length
                height: 92
                text: modelData.label
                textOffset: 24
                selected: modelData.value === section.current
                onClicked: section.chosen(modelData.value)

                FolderPreview {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 14
                    look: option.modelData.value
                    gray: section.gray
                    light: section.light
                    accent: section.accent
                }
            }
        }
    }
}
