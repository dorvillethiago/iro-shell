import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Darkens the picture of a screen whose hardware brightness can't be set. Clicks go through.
PanelWindow {
    id: dim
    required property var screenTarget
    readonly property real amount: BrightnessState.dimOf(screenTarget?.name ?? "")

    screen: screenTarget
    visible: shade.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-dim"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {}

    Rectangle {
        id: shade
        anchors.fill: parent
        color: "black"
        opacity: dim.amount
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }
}
