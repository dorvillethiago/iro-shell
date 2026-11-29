import QtQuick
import ".."

// A section with one slider.
SettingsSection {
    id: section
    property alias from: slider.from
    property alias to: slider.to
    property alias origin: slider.origin
    property alias step: slider.step
    property alias current: slider.value
    readonly property real shown: slider.shown
    signal chosen(real value)

    Slider {
        id: slider
        theme: section.theme
        onChosen: value => section.chosen(value)
    }
}
