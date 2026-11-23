import QtQuick
import Quickshell
import "."

Item {
    id: clockRoot

    signal calendarRequested()
    property bool isOpen: false

    property color fgColor: "#e0e0e0"
    property color mutedColor: "#777777"
    property color accentColor: "#90d5ff"
    property string fontFamily: ""

    property string hh: "00"
    property string mm: "00"
    property string weekday: "MON"
    property string day: "01"

    implicitWidth: Math.max(timeCol.implicitWidth, dateCol.implicitWidth) + 8
    implicitHeight: contentCol.implicitHeight + 4
    width: implicitWidth
    height: implicitHeight

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            let d = new Date();
            clockRoot.hh = Qt.formatDateTime(d, "hh");
            clockRoot.mm = Qt.formatDateTime(d, "mm");
            clockRoot.weekday = Qt.formatDateTime(d, "ddd").toUpperCase();
            clockRoot.day = Qt.formatDateTime(d, "dd");
        }
    }

    Column {
        id: contentCol
        anchors.centerIn: parent
        spacing: 0

        // 1. Time Group (HH over MM)
        Column {
            id: timeCol
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2

            Text {
                id: hhText
                anchors.horizontalCenter: parent.horizontalCenter
                text: clockRoot.hh
                color: clockRoot.isOpen ? clockRoot.accentColor : clockRoot.fgColor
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
                color: clockRoot.isOpen ? clockRoot.fgColor : clockRoot.mutedColor
                font.pixelSize: 14
                font.bold: true
                font.family: clockRoot.fontFamily

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }
        }

        // 2. Spacing between Time and Date
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            height: 10
        }

        // 3. Date Group (Weekday name over Day of month)
        Column {
            id: dateCol
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2

            Text {
                id: weekdayText
                anchors.horizontalCenter: parent.horizontalCenter
                text: clockRoot.weekday
                color: clockRoot.mutedColor
                font.pixelSize: 10
                font.bold: true
                font.family: clockRoot.fontFamily

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            Text {
                id: dayText
                anchors.horizontalCenter: parent.horizontalCenter
                text: clockRoot.day
                color: clockRoot.isOpen ? clockRoot.accentColor : clockRoot.fgColor
                font.pixelSize: 14
                font.bold: true
                font.family: clockRoot.fontFamily

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }
        }
    }

    MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            clockRoot.calendarRequested();
        }
    }
}
