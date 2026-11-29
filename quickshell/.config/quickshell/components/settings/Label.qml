import QtQuick
import ".."

// Text in one of the Type roles.
Text {
    required property var theme
    property string role: "body"
    property bool muted: role === "caption"
    font.family: Type.family
    font.pixelSize: Type[role]
    font.bold: role === "title" || role === "heading" || role === "badge"
    color: muted ? (theme.foreground_muted ?? Defaults.foregroundMuted) : (theme.foreground ?? Defaults.foreground)
    elide: Text.ElideRight
}
