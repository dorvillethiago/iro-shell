import QtQuick
import Quickshell
import "."

Item {
    id: clockRoot

    signal calendarRequested()
    property bool isOpen: false

    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color surfaceColor: Defaults.surfaceVariant
    property color borderColor: Defaults.border
    property int cornerRadius: 16
    property int capsuleWidth: 42
    property int verticalPad: 10

    property string hh: "00"
    property string mm: "00"
    property string half: ""    // AM or PM with a 12-hour clock
    property string weekday: "MON"
    property string day: "01"

    implicitWidth: capsuleWidth
    implicitHeight: capsuleCard.height
    width: implicitWidth
    height: implicitHeight

    Connections {
        target: UserSettings
        function onClock24Changed(): void { clockRoot.show(new Date()); }
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: clockRoot.show(new Date())
    }

    function show(d): void {
        const h = d.getHours();
        clockRoot.hh = String(UserSettings.clock24 ? h : h % 12 || 12).padStart(2, "0");
        clockRoot.half = UserSettings.clock24 ? "" : h < 12 ? "AM" : "PM";
        clockRoot.mm = Qt.formatDateTime(d, "mm");
        clockRoot.weekday = Qt.formatDateTime(d, "ddd").toUpperCase();
        clockRoot.day = Qt.formatDateTime(d, "dd");
    }

    Rectangle {
        id: capsuleCard
        width: clockRoot.capsuleWidth
        height: contentCol.implicitHeight + (clockRoot.verticalPad * 2)
        anchors.horizontalCenter: parent.horizontalCenter
        radius: clockRoot.cornerRadius === 0 ? 0 : Math.min(width / 2, clockRoot.cornerRadius)
        color: clockRoot.surfaceColor
        border.width: 1
        border.color: clockRoot.isOpen
                      ? clockRoot.accentColor
                      : (clockMouse.containsMouse
                         ? Qt.rgba(clockRoot.accentColor.r, clockRoot.accentColor.g, clockRoot.accentColor.b, 0.4)
                         : clockRoot.borderColor)

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        Column {
            id: contentCol
            anchors.centerIn: parent
            spacing: 6

            // 1. Time Group (HH over MM)
            Column {
                id: timeCol
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 1

                Text {
                    id: hhText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: clockRoot.hh
                    color: clockRoot.isOpen ? clockRoot.accentColor : clockRoot.fgColor
                    font.pixelSize: 13
                    font.bold: true
                    font.family: Type.mono

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                Text {
                    id: mmText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: clockRoot.mm
                    color: clockRoot.isOpen ? clockRoot.fgColor : clockRoot.mutedColor
                    font.pixelSize: 13
                    font.bold: true
                    font.family: Type.mono

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: text !== ""
                    text: clockRoot.half
                    color: clockRoot.mutedColor
                    font.pixelSize: 9
                    font.bold: true
                    font.family: Type.mono
                }
            }

            // Subtle divider between time and date
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 14
                height: 1
                color: clockRoot.borderColor
                opacity: 0.8
            }

            // 2. Date Group (Weekday name over Day of month)
            Column {
                id: dateCol
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 1

                Text {
                    id: weekdayText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: clockRoot.weekday
                    color: clockRoot.mutedColor
                    font.pixelSize: 9
                    font.bold: true
                    font.family: Type.mono

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                Text {
                    id: dayText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: clockRoot.day
                    color: clockRoot.isOpen ? clockRoot.accentColor : clockRoot.fgColor
                    font.pixelSize: 13
                    font.bold: true
                    font.family: Type.mono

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
            onClicked: clockRoot.calendarRequested()
        }
    }
}
