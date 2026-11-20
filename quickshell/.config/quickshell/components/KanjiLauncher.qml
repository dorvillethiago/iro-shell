import QtQuick
import Quickshell.Io

Item {
    id: kanjiRoot
    property string fontFamily: ""
    property color accentColor: root.themeData.accent ?? "#e0e0e0"
    property color fgColor: root.themeData.foreground ?? "#e0e0e0"

    Process {
        id: launcherProc
        command: ["fuzzel"]
    }

    Text {
        id: kanjiText
        anchors.centerIn: parent
        text: "道"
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
            launcherProc.running = false;
            launcherProc.running = true;
        }
    }
}
