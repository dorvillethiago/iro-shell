import QtQuick
import ".."
import "../settings"

// One filter of the Search tab. Outlined in the accent when it narrows the search;
// `menu` adds the arrow of the small menu it opens.
Rectangle {
    id: chip

    required property var theme
    property string text: ""
    property bool active: false
    property bool menu: true
    property bool open: false
    property color dot: "transparent"   // a color shown before the text
    signal clicked()

    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property bool hasDot: dot.a > 0
    readonly property color hoverFill: theme.surface_variant ?? Defaults.surfaceVariant

    height: 30
    width: label.implicitWidth + 24 + (hasDot ? 18 : 0) + (menu ? 14 : 0)
    radius: (theme.border_radius ?? 16) === 0 ? 0 : height / 2
    color: active ? Qt.rgba(accent.r, accent.g, accent.b, 0.14)
                  : (mouse.containsMouse || open ? hoverFill : Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0))   // not "transparent": black, it darkens midway
    border.width: 1
    border.color: active || open ? accent : (theme.border ?? Defaults.border)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

    Rectangle {
        visible: chip.hasDot
        x: 11
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        radius: 6
        color: chip.dot
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.15)
    }

    Label {
        id: label
        theme: chip.theme
        x: chip.hasDot ? 29 : 12
        anchors.verticalCenter: parent.verticalCenter
        text: chip.text
        muted: !chip.active && !mouse.containsMouse
        font.weight: chip.active ? Type.strong : Font.Normal
    }

    Label {
        visible: chip.menu
        theme: chip.theme
        muted: true
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: "▾"
        rotation: chip.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
