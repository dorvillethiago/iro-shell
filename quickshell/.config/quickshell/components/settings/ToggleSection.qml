import QtQuick
import ".."

// A section that is one on/off switch.
SettingsSection {
    id: section
    property bool on: false
    signal toggled(bool on)

    action: Toggle {
        theme: section.theme
        on: section.on
        onClicked: section.toggled(!section.on)
    }
}
