pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../components"

// A screen's workspaces as a row of dots, the focused one long, in the accent; a click goes
// there. Niri's state, as the side bar's Workspaces reads it.
Row {
    id: dots

    property string screenName: ""
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property real size: 8

    readonly property var workspaces: Object.values(Niri.workspaces)
        .filter(w => w.output === dots.screenName)
        .sort((a, b) => a.idx - b.idx)
    // Dots by number, each reading its own workspace: niri's state comes as new objects on every
    // change, and a model of them would replace every dot, so nothing would animate
    readonly property int count: workspaces.length
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    // Idle dots: a fifth of the way from the surface to muted text, as the side bar's
    readonly property color idle: Qt.rgba(surface.r + (muted.r - surface.r) * 0.21, surface.g + (muted.g - surface.g) * 0.21,
                                          surface.b + (muted.b - surface.b) * 0.21, 1)

    spacing: 5
    height: size

    Repeater {
        model: dots.count
        Rectangle {
            id: dot
            required property int index
            readonly property var modelData: dots.workspaces[index] ?? ({})
            readonly property bool active: modelData.is_active ?? false
            width: active ? dots.size * 2.5 : dots.size
            height: dots.size
            radius: dots.rr(dots.size / 2)
            color: modelData.is_urgent ?? false ? dots.urgent : active ? dots.accent : hover.containsMouse ? dots.muted : dots.idle
            anchors.verticalCenter: parent.verticalCenter
            Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            MouseArea {
                id: hover
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    go.command = ["sh", "-c", "niri msg action focus-monitor \"$1\" && niri msg action focus-workspace \"$2\"", "sh", dots.screenName, String(dot.modelData.idx)];
                    go.running = false;
                    go.running = true;
                }
            }
        }
    }
    Process {
        id: go
    }
}
