import QtQuick
import ".."

// Text in one of the Type roles.
Text {
    required property var theme
    property string role: "body"
    property string face: "sans"   // sans, mono or glyphs
    property bool muted: role === "caption"
    font.family: Type.family(face)
    font.pixelSize: Type[role]
    font.weight: role === "title" || role === "heading" || role === "badge" ? Type.strong : Font.Normal
    color: muted ? (theme.foreground_muted ?? Defaults.foregroundMuted) : (theme.foreground ?? Defaults.foreground)
    elide: Text.ElideRight
}
