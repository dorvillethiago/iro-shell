import QtQuick
import Quickshell
import "."

Item {
    id: clockRoot

    signal calendarRequested(real centerY)
    property bool isOpen: false

    property color fgColor: "#e0e0e0"
    property color mutedColor: "#777777"
    property color accentColor: "#90d5ff"
    property color bgColor: "#141414"
    property color borderColor: "#2a2a2a"
    property int cornerRadius: 14
    property string fontFamily: ""

    property string hh: "00"
    property string mm: "00"

    implicitWidth: Math.max(hhText.implicitWidth, mmText.implicitWidth) + 8
    implicitHeight: clockCol.implicitHeight + 4

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            let d = new Date();
            clockRoot.hh = Qt.formatDateTime(d, "hh");
            clockRoot.mm = Qt.formatDateTime(d, "mm");
        }
    }

    // Subtle rounded pill background on hover or active popover
    Rectangle {
        id: hoverBg
        anchors.fill: parent
        radius: 6
        color: (clockMouse.containsMouse || clockRoot.isOpen) ? Qt.rgba(clockRoot.fgColor.r, clockRoot.fgColor.g, clockRoot.fgColor.b, 0.08) : "transparent"

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
    }

    Column {
        id: clockCol
        anchors.centerIn: parent
        spacing: 2

        Text {
            id: hhText
            anchors.horizontalCenter: parent.horizontalCenter
            text: clockRoot.hh
            color: (clockMouse.containsMouse || clockRoot.isOpen) ? clockRoot.accentColor : clockRoot.fgColor
            font.pixelSize: 14
            font.bold: true
            font.family: clockRoot.fontFamily

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        Text {
            id: mmText
            anchors.horizontalCenter: parent.horizontalCenter
            text: clockRoot.mm
            color: (clockMouse.containsMouse || clockRoot.isOpen) ? clockRoot.fgColor : clockRoot.mutedColor
            font.pixelSize: 14
            font.bold: true
            font.family: clockRoot.fontFamily

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            let pt = clockRoot.mapToItem(null, 0, 0);
            clockRoot.calendarRequested(pt.y + clockRoot.height / 2);
        }
    }
}
