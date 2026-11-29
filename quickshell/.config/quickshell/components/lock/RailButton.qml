import QtQuick
import ".."

// An icon to click in the lock screen's side bar.
Item {
    id: button
    property string icon: ""
    property color color: "white"
    property color hoverColor: "white"
    signal clicked()
    width: 28
    height: 28

    Text {
        anchors.centerIn: parent
        text: button.icon
        color: mouse.containsMouse ? button.hoverColor : button.color
        font.family: Type.glyphs
        font.pixelSize: 20
        scale: mouse.pressed ? Motion.scalePress : 1
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
