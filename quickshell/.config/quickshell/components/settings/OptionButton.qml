import QtQuick
import ".."

// One choice in a row of choices. Selected is always an outline.
Rectangle {
    id: option
    required property var theme
    property string text: ""
    property string face: "sans"
    property bool selected: false
    property int corner: -1              // shows this corner radius instead of the theme's
    property color fill: "transparent"   // a color to show behind the label
    property int textOffset: 0           // moves the label down, to leave room for a picture
    signal clicked()
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property int themeRadius: theme.border_radius ?? 16

    height: 34
    radius: corner >= 0 ? Math.min(corner, height / 2) : themeRadius === 0 ? 0 : Math.min(10, Math.round(themeRadius * 0.5))
    readonly property color hoverFill: theme.surface_variant ?? Defaults.surfaceVariant
    // No fill of its own: the hover fades from the same gray, clear; "transparent" is black and darkens midway.
    color: fill.a !== 0 ? fill : selected || mouse.containsMouse ? hoverFill : Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0)
    border.width: selected ? 2 : 1
    border.color: selected ? accent : (theme.border ?? Defaults.border)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
    Label { theme: option.theme; anchors.centerIn: parent; anchors.verticalCenterOffset: option.textOffset; face: option.face; text: option.text; font.weight: option.selected ? Type.strong : Font.Normal; muted: !option.selected && !mouse.containsMouse }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: option.clicked() }
}
