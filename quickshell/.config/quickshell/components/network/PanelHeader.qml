import QtQuick
import ".."
import "../settings"

// A card's icon and title, with its switch on the right.
Item {
    id: header
    required property NetworkPopover page
    property string icon
    property string title
    property bool switchable: true
    property bool on: false
    signal clicked()

    width: parent?.width ?? 0
    height: 24

    Row {
        height: parent.height
        spacing: 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: header.icon
            font.family: Type.glyphs
            font.pixelSize: 16
            color: header.on ? header.page.accentColor : header.page.mutedColor
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: header.title
            font.family: Type.sans
            font.pixelSize: Type.heading
            font.weight: Type.strong
            color: header.page.fgColor
        }
    }
    Toggle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: header.switchable
        theme: header.page.theme
        on: header.on
        onClicked: header.clicked()
    }
}
