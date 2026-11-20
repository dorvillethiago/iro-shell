import QtQuick

Column {
    id: clockRoot
    spacing: 2

    property color fgColor: root.themeData.foreground ?? "#e0e0e0"
    property color mutedColor: root.themeData.foreground_muted ?? "#777777"

    property string hh: "00"
    property string mm: "00"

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

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: clockRoot.hh
        color: clockRoot.fgColor
        font.pixelSize: 14
        font.bold: true
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: clockRoot.mm
        color: clockRoot.mutedColor
        font.pixelSize: 14
        font.bold: true
    }
}
