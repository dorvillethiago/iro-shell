import QtQuick
import "."

Item {
    id: kanjiRoot
    property string fontFamily: ""
    property color accentColor: root.themeData.accent ?? Defaults.accent
    property color fgColor: root.themeData.foreground ?? Defaults.foreground

    signal requested()

    Text {
        id: kanjiText
        anchors.centerIn: parent
        text: "色"
        color: kanjiMouse.containsMouse ? kanjiRoot.fgColor : kanjiRoot.accentColor
        font.family: kanjiRoot.fontFamily
        font.pixelSize: 22
        font.weight: Font.Normal

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
    }

    MouseArea {
        id: kanjiMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            kanjiRoot.requested();
        }
    }
}
