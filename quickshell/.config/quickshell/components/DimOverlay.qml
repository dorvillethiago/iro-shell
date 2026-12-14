pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Darkens the picture of a screen whose hardware brightness can't be set. Clicks go through.
// What opens later lies on top of it and would stay bright, so there are two layers: the other
// one is put on top while still clear, then they swap, and the old one goes.
Scope {
    id: dim
    required property var screenTarget
    readonly property real amount: BrightnessState.dimOf(screenTarget?.name ?? "")
    property real shown: amount   // what the front layer shows
    property int front: 0
    property bool both: false     // the other layer is there as well, and clear
    property bool again: false
    readonly property var layers: [first, second]
    readonly property bool visible: first.visible || second.visible

    Behavior on shown { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    // Not dimmed: the layer is mapped anew, and on top, when it is needed.
    function raise(): void {
        if (shown <= 0) return;
        if (both) {
            again = true;
            return;
        }
        both = true;
        swap.restart();
    }

    Connections {
        target: BrightnessState
        function onSurfaceOpened() { Qt.callLater(dim.raise); }   // once it has been mapped
    }
    Timer {
        id: swap
        interval: 50   // the new layer has drawn by then
        onTriggered: {
            dim.front = 1 - dim.front;
            drop.restart();
        }
    }
    Timer {
        id: drop
        interval: 50
        onTriggered: {
            dim.both = false;
            if (!dim.again) return;
            dim.again = false;
            Qt.callLater(dim.raise);
        }
    }

    component Layer: PanelWindow {
        id: dimLayer
        required property int index
        readonly property real level: index === dim.front ? dim.shown : 0

        screen: dim.screenTarget
        visible: dim.shown > 0 && (index === dim.front || dim.both)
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
            anchors.fill: parent
            color: "black"
            opacity: dimLayer.level
        }
    }
    Layer { id: first; index: 0 }
    Layer { id: second; index: 1 }
}
