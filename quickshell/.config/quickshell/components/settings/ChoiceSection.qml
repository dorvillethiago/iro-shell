pragma ComponentBehavior: Bound

import QtQuick
import ".."

// A section with one row of choices: [{ label, value, corner?, fill? }].
SettingsSection {
    id: section
    property var choices: []
    property var current
    property string face: "sans"
    signal chosen(var value)

    Row {
        width: parent.width
        spacing: 8
        Repeater {
            model: section.choices
            OptionButton {
                required property var modelData
                theme: section.theme
                width: (section.width - 8 * (section.choices.length - 1)) / section.choices.length
                text: modelData.label
                face: section.face
                corner: modelData.corner ?? -1
                fill: modelData.fill ?? "transparent"
                selected: modelData.value === section.current
                onClicked: section.chosen(modelData.value)
            }
        }
    }
}
