import QtQuick
import ".."

Rectangle {
    id: badge
    required property var theme
    property string text: ""
    property string face: "sans"
    property bool highlighted: false
    readonly property color accent: theme.accent ?? Defaults.accent
    width: label.implicitWidth + 12
    height: 18
    radius: (theme.border_radius ?? 16) === 0 ? 0 : 5
    color: highlighted ? Qt.rgba(accent.r, accent.g, accent.b, 0.16) : Qt.alpha(theme.foreground ?? Defaults.foreground, 0.10)
    Label { id: label; theme: badge.theme; role: "badge"; face: badge.face; text: badge.text; anchors.centerIn: parent; color: badge.highlighted ? badge.accent : (badge.theme.foreground ?? Defaults.foreground) }
}
