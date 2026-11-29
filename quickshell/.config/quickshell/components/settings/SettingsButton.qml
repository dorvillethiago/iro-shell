import QtQuick
import ".."

// A button with an icon, a label or both.
Rectangle {
    id: button
    required property var theme
    property string icon: ""
    property string text: ""
    property string face: "sans"     // of the text
    property string kind: "normal"   // normal, primary (a page's main action) or danger
    signal clicked()
    readonly property int themeRadius: theme.border_radius ?? 16

    height: 28
    opacity: enabled ? 1.0 : 0.45
    width: text === "" ? height : row.implicitWidth + 20
    radius: themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.5))
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color fill: kind === "primary" ? (theme.accent ?? Defaults.accent) : (theme.urgent ?? Defaults.urgent)
    readonly property color ink: kind === "normal" ? fg : Defaults.accentText
    color: kind === "normal" ? Qt.alpha(fg, mouse.pressed ? 0.20 : mouse.containsMouse ? 0.14 : 0.07)
                             : mouse.pressed ? Qt.darker(fill, 1.1) : mouse.containsMouse ? Qt.lighter(fill, 1.1) : fill
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Label { theme: button.theme; face: "glyphs"; text: button.icon; visible: text !== ""; color: button.ink }
        Label { theme: button.theme; face: button.face; text: button.text; visible: text !== ""; color: button.ink; font.weight: button.kind !== "normal" ? Type.strong : Font.Normal }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
}
