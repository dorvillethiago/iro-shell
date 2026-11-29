import QtQuick
import ".."

// Icon and title of an audio panel, with room for one control on the right.
Item {
    id: header

    required property AudioPopover page
    property string icon: ""
    property string title: ""
    default property alias control: slot.data

    width: parent?.width ?? 0
    height: 24

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: header.icon
            font.family: Type.glyphs
            font.pixelSize: 16
            color: header.page.accentColor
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

    Item {
        id: slot
        anchors.fill: parent
    }
}
