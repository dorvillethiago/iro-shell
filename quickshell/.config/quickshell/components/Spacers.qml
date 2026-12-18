pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: scope
    required property var screenTarget
    // What windows keep clear of on this screen, as the layout says (Frame)
    readonly property var insets: Frame.insets(screenTarget?.name ?? "")
    readonly property var zones: [leftZone.implicitWidth, topZone.implicitHeight, rightZone.implicitWidth, bottomZone.implicitHeight]   // for the tests

    component Spacer: PanelWindow {
        screen: scope.screenTarget
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "frame-spacer"
    }

    Spacer {
        id: leftZone
        anchors { left: true; top: true; bottom: true }
        implicitWidth: scope.insets.left
        exclusiveZone: implicitWidth
    }
    Spacer {
        id: rightZone
        anchors { right: true; top: true; bottom: true }
        implicitWidth: scope.insets.right
        exclusiveZone: implicitWidth
    }
    Spacer {
        id: topZone
        anchors { top: true; left: true; right: true }
        implicitHeight: scope.insets.top
        exclusiveZone: implicitHeight
    }
    Spacer {
        id: bottomZone
        anchors { bottom: true; left: true; right: true }
        implicitHeight: scope.insets.bottom
        exclusiveZone: implicitHeight
    }
}
