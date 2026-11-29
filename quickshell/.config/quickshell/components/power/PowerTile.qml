import QtQuick
import ".."

// One choice of the power dialog: an icon, its name and its key.
Item {
    id: tile
    required property var theme
    required property var modelData     // { id, name, icon, key, asks }
    property bool current: false
    property bool armed: false          // asked once; the next time it happens
    signal hovered()
    signal clicked()
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color ink: armed ? urgent : current ? accent : (theme.foreground_muted ?? Defaults.foregroundMuted)

    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }

    Text {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        y: 34
        text: tile.modelData.icon
        color: tile.ink
        font.family: Type.glyphs
        font.pixelSize: 40
        scale: tile.current ? 1.08 : 1
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        Behavior on scale { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce } }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: icon.bottom
        anchors.topMargin: 16
        text: tile.modelData.name
        color: tile.armed ? tile.urgent : tile.current ? tile.fg : (tile.theme.foreground_muted ?? Defaults.foregroundMuted)
        font.family: Type.sans
        font.pixelSize: Type.heading
        font.weight: tile.current ? Type.strong : Font.Medium
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }
    Text {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        text: tile.modelData.key
        color: Qt.alpha(tile.fg, tile.current ? 0.55 : 0.25)
        font.family: Type.mono
        font.pixelSize: Type.caption
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: tile.hovered()   // not onEntered: the dialog may open under the pointer
        onClicked: tile.clicked()
    }
}
