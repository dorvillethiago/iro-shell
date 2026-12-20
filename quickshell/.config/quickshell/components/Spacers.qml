pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// Transparent layer-shell spacers so tiled windows keep clear of the resting island.
Scope {
    id: scope
    required property var screenTarget
    property var insets: ({ left: 0, top: 0, right: 0, bottom: 0 })
    readonly property var zones: [0, topZone.implicitHeight, 0, bottomZone.implicitHeight]   // for the tests

    component Spacer: PanelWindow {
        screen: scope.screenTarget
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "frame-spacer"
    }

    Spacer {
        id: topZone
        anchors { top: true; left: true; right: true }
        implicitHeight: scope.insets?.top ?? 0
        exclusiveZone: implicitHeight
    }
    Spacer {
        id: bottomZone
        anchors { bottom: true; left: true; right: true }
        implicitHeight: scope.insets?.bottom ?? 0
        exclusiveZone: implicitHeight
    }
}
