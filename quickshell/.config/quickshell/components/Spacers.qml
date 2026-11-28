pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: scope
    required property var screenTarget
    property int sidebarWidth: root.themeData.sidebar_width ?? 50
    property int outerPadding: root.themeData.outer_padding ?? 14

    component Spacer: PanelWindow {
        screen: scope.screenTarget
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "frame-spacer"
    }

    Spacer {
        anchors { left: true; top: true; bottom: true }
        implicitWidth: scope.sidebarWidth + scope.outerPadding
        exclusiveZone: implicitWidth
    }
    Spacer {
        anchors { right: true; top: true; bottom: true }
        implicitWidth: scope.outerPadding
        exclusiveZone: implicitWidth
    }
    Spacer {
        anchors { top: true; left: true; right: true }
        implicitHeight: scope.outerPadding
        exclusiveZone: implicitHeight
    }
    Spacer {
        anchors { bottom: true; left: true; right: true }
        implicitHeight: scope.outerPadding
        exclusiveZone: implicitHeight
    }
}
