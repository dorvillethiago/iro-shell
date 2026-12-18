pragma ComponentBehavior: Bound

import QtQuick
import "../../components"

// The frame layout in small, for Settings > Layout: the frame round the desktop, the side bar,
// a window. Drawn a little wider than true scale, or at this size it couldn't be told from others.
Item {
    id: p
    property var theme: ({})
    property var options: ({})
    property string wallpaper: ""   // a path; the theme's color where there is none
    readonly property real k: width / 1920
    readonly property real pad: Math.max(6, (theme.outer_padding ?? 14) * k * 2)
    readonly property real side: Math.max(10, (theme.sidebar_width ?? 50) * k * 1.4)
    readonly property real r: Math.max(2, (theme.container_radius ?? 16) * k)
    readonly property color frameColor: theme.background ?? Defaults.background
    height: Math.round(width * 9 / 16)
    clip: true

    Rectangle { anchors.fill: parent; color: p.theme.surface_variant ?? Defaults.surfaceVariant }
    Image {
        anchors.fill: parent
        source: p.wallpaper !== "" ? "file://" + p.wallpaper : ""
        sourceSize.width: 640   // small, and the same for every preview, so they share one copy
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    // the frame: everything but the opening
    Rectangle { x: 0; y: 0; width: p.side + p.pad; height: parent.height; color: p.frameColor }
    Rectangle { x: 0; y: 0; width: parent.width; height: p.pad; color: p.frameColor }
    Rectangle { x: 0; y: parent.height - p.pad; width: parent.width; height: p.pad; color: p.frameColor }
    Rectangle { x: parent.width - p.pad; y: 0; width: p.pad; height: parent.height; color: p.frameColor }
    // the opening's rounded corners
    Rectangle {
        x: p.side + p.pad - p.r; y: p.pad - p.r
        width: parent.width - p.side - 2 * p.pad + 2 * p.r; height: parent.height - 2 * p.pad + 2 * p.r
        radius: 2 * p.r; color: "transparent"; border.width: p.r; border.color: p.frameColor
    }
    Rectangle {
        x: p.side + p.pad; y: p.pad; width: parent.width - p.side - 2 * p.pad; height: parent.height - 2 * p.pad
        radius: p.r; color: "transparent"; border.width: 1; border.color: p.theme.border ?? Defaults.border
    }
    // a window
    Rectangle {
        readonly property real g: Math.max(3, 16 * p.k)
        x: p.side + p.pad + g; y: p.pad + g; width: (parent.width - p.side - 2 * p.pad) / 2 - 1.5 * g; height: parent.height - 2 * p.pad - 2 * g
        radius: p.r * 0.8; color: Qt.alpha(p.theme.accent ?? Defaults.accent, 0.22); border.width: 1.5; border.color: p.theme.accent ?? Defaults.accent
    }
    // the side bar: the mark, the workspace, the buttons
    Rectangle { x: (p.side + p.pad) / 2 - 2; y: p.pad + 4; width: 4; height: 4; radius: 2; color: p.theme.accent ?? Defaults.accent }
    Rectangle { x: (p.side + p.pad) / 2 - 1.5; y: parent.height / 2 - 6; width: 3; height: 12; radius: 1.5; color: p.theme.accent ?? Defaults.accent }
    Column {
        x: (p.side + p.pad) / 2 - 1.5; y: parent.height - p.pad - 4 - 3 * 7; spacing: 4
        Repeater { model: 4; Rectangle { width: 3; height: 3; radius: 1.5; color: p.theme.foreground_muted ?? Defaults.foregroundMuted } }
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: p.theme.border ?? Defaults.border; radius: 3 }
}
