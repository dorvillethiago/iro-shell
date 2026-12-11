pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// The support color: a second color beside the accent, for the media player. Each choice
// shows the accent and the color it would give beside it.
SettingsSection {
    id: section
    property string current: "off"
    property string accent: Defaults.accent
    property var hues: []      // the wallpaper's, for "wallpaper"
    signal chosen(string mode)

    readonly property var choices: [{ label: "Off", value: "off" }, { label: "Neighbor", value: "neighbor" },
                                    { label: "Quiet", value: "quiet" }, { label: "Wallpaper", value: "wallpaper" }]

    title: "Support color"
    description: "A second color beside the accent, for the media player"

    Row {
        width: parent.width
        spacing: 8
        Repeater {
            model: section.choices
            OptionButton {
                id: option
                required property var modelData
                readonly property string supportColor: ThemePalette.support(section.accent, modelData.value, section.hues)
                theme: section.theme
                width: (section.width - 8 * (section.choices.length - 1)) / section.choices.length
                text: modelData.label
                selected: modelData.value === section.current
                onClicked: section.chosen(modelData.value)

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: -3
                    Repeater {
                        model: [section.accent, option.supportColor]
                        Rectangle {
                            required property string modelData
                            width: 10
                            height: 10
                            radius: 5
                            color: modelData
                            border.width: 1
                            border.color: section.theme.surface ?? Defaults.surface
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        }
                    }
                }
            }
        }
    }
}
