pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// One coordinate: a field with steppers and two shortcuts.
Column {
    id: axis
    required property var theme
    property string label: ""
    property int value: 0
    property string suggestionText: ""
    property int suggestion: 0
    signal moved(int value)
    spacing: 8

    Label { theme: axis.theme; role: "caption"; text: axis.label }
    Row {
        width: parent.width
        spacing: 6
        SettingsButton { theme: axis.theme; face: "mono"; text: "-50"; width: 40; onClicked: axis.moved(axis.value - 50) }
        SettingsButton { theme: axis.theme; icon: "󰍴"; onClicked: axis.moved(axis.value - 10) }
        Rectangle {
            width: parent.width - 2 * (40 + 28) - 24
            height: 28
            radius: (axis.theme.border_radius ?? 16) === 0 ? 0 : 8
            color: axis.theme.background ?? Defaults.background
            border.width: 1
            border.color: input.activeFocus ? (axis.theme.accent ?? Defaults.accent) : (axis.theme.border ?? Defaults.border)
            TextInput {
                id: input
                anchors.fill: parent
                anchors.margins: 4
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                text: String(axis.value)
                font.family: Type.mono
                font.pixelSize: Type.body
                color: axis.theme.foreground ?? Defaults.foreground
                selectByMouse: true
                onEditingFinished: {
                    const n = parseInt(text.trim(), 10);
                    if (!isNaN(n)) axis.moved(n); else text = String(axis.value);
                }
            }
            Connections {
                target: axis
                function onValueChanged() { if (!input.activeFocus) input.text = String(axis.value); }
            }
        }
        SettingsButton { theme: axis.theme; icon: "󰐕"; onClicked: axis.moved(axis.value + 10) }
        SettingsButton { theme: axis.theme; face: "mono"; text: "+50"; width: 40; onClicked: axis.moved(axis.value + 50) }
    }
    Row {
        width: parent.width
        spacing: 6
        OptionButton { theme: axis.theme; width: (parent.width - 6) / 2; text: "Origin"; selected: axis.value === 0; onClicked: axis.moved(0) }
        OptionButton { theme: axis.theme; width: (parent.width - 6) / 2; text: axis.suggestionText; selected: axis.suggestion > 0 && axis.value === axis.suggestion; onClicked: axis.moved(axis.suggestion) }
    }
}
