import QtQuick
import ".."

// An on/off switch.
Rectangle {
    id: toggle
    required property var theme
    property bool on: false
    signal clicked()
    readonly property bool square: (theme.border_radius ?? 16) === 0

    width: 36
    height: 20
    radius: square ? 0 : 10
    color: on ? (theme.accent ?? Defaults.accent) : Qt.alpha(theme.foreground ?? Defaults.foreground, mouse.containsMouse ? 0.14 : 0.07)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }

    Rectangle {
        width: 14
        height: 14
        radius: toggle.square ? 0 : 7
        anchors.verticalCenter: parent.verticalCenter
        x: toggle.on ? toggle.width - width - 3 : 3
        color: toggle.on ? (toggle.theme.accent_text ?? Defaults.accentText) : (toggle.theme.foreground_muted ?? Defaults.foregroundMuted)
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce } }
    }
    MouseArea { id: mouse; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: toggle.clicked() }
}
