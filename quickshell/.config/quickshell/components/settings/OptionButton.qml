import QtQuick
import ".."

// One choice in a row of choices. Selected is always an outline.
Rectangle {
    id: option
    required property var theme
    property string text: ""
    property bool selected: false
    signal clicked()
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property int themeRadius: theme.border_radius ?? 16

    height: 34
    radius: themeRadius === 0 ? 0 : Math.min(10, Math.round(themeRadius * 0.5))
    color: selected || mouse.containsMouse ? (theme.surface_variant ?? Defaults.surfaceVariant) : "transparent"
    border.width: selected ? 2 : 1
    border.color: selected ? accent : (theme.border ?? Defaults.border)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
    Label { theme: option.theme; anchors.centerIn: parent; text: option.text; font.bold: option.selected; muted: !option.selected && !mouse.containsMouse }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: option.clicked() }
}
