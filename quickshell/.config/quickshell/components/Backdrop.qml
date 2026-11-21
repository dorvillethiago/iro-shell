import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: backdropWin

    required property var screenTarget
    screen: screenTarget
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "niri-overview-backdrop"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Blurred wallpaper backdrop image
    Image {
        id: bgImage
        anchors.fill: parent
        source: root.backdropSource
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }

    // Subtle dark scrim so workspace thumbnails and active windows pop in overview
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.25)
    }
}
