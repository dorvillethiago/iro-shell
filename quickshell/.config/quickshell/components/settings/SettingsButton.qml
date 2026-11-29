import QtQuick
import ".."

// A button with an icon, a label or both.
Rectangle {
    id: button
    required property var theme
    property string icon: ""
    property string text: ""
    signal clicked()
    readonly property int themeRadius: theme.border_radius ?? 16

    height: 28
    width: text === "" ? height : row.implicitWidth + 20
    radius: themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.5))
    readonly property color fg: theme.foreground ?? Defaults.foreground
    color: Qt.alpha(fg, mouse.pressed ? 0.20 : mouse.containsMouse ? 0.14 : 0.07)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Label { theme: button.theme; text: button.icon; visible: text !== "" }
        Label { theme: button.theme; text: button.text; visible: text !== "" }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
}
