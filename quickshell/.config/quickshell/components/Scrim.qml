import QtQuick

// Dims everything behind a modal surface and catches clicks outside it.
// The owner sets how dark it is, fades it and decides what a click does. Blur is separate: a
// window that wants it adds `BackgroundEffect.blurRegion: Region { item: <its scrim> }` and
// a niri layer rule.
Rectangle {
    id: scrim
    property real dim: 0.4   // 0 is clear, 1 is black
    signal clicked()

    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, dim)

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onClicked: scrim.clicked()
    }
}
