pragma ComponentBehavior: Bound

import QtQuick
import "../../components"

// The tab layout in small, for Settings > Layout, in the shape its options choose: the tab, a
// window right of it, the screen's rounded corners.
Item {
    id: p
    property var theme: ({})
    property var options: ({})
    property string wallpaper: ""   // a path; the theme's color where there is none
    readonly property real k: width / 1920
    readonly property string shape: options.shape ?? "short"
    readonly property bool floating: shape === "floating"
    readonly property real gaps: Math.max(3, (UserSettings.values.gaps ?? 16) * k)   // the windows' (Settings > Windows)
    readonly property real tabW: Math.max(12, ((theme.sidebar_width ?? 50) + 8) * k * 1.4)
    readonly property real r: Math.max(2, (theme.container_radius ?? 16) * k)
    readonly property real tabX: floating ? gaps * 0.75 : 0
    readonly property real margin: shape === "short" ? height * 0.09 : gaps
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

    // a window, right of the tab
    Rectangle {
        readonly property real g: p.gaps
        x: p.tabX + p.tabW + (p.floating ? g * 0.75 : g); y: g; width: (parent.width - x) / 2 - 1.5 * g; height: parent.height - 2 * g
        radius: p.r * 0.8; color: Qt.alpha(p.theme.accent ?? Defaults.accent, 0.22); border.width: 1.5; border.color: p.theme.accent ?? Defaults.accent
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }
    // the tab
    Item {
        x: p.tabX; y: p.margin; width: p.tabW; height: p.height - 2 * p.margin
        clip: !p.floating
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Rectangle {
            x: p.floating ? 0 : -p.r; width: parent.width + (p.floating ? 0 : p.r); height: parent.height
            radius: p.r; color: p.theme.background ?? Defaults.background; border.width: 1; border.color: p.theme.border ?? Defaults.border
        }
        Rectangle { x: parent.width / 2 - 2; y: 5; width: 4; height: 4; radius: 2; color: p.theme.accent ?? Defaults.accent }
        Rectangle { x: parent.width / 2 - 1.5; y: parent.height / 2 - 6; width: 3; height: 12; radius: 1.5; color: p.theme.accent ?? Defaults.accent }
        Column {
            x: parent.width / 2 - 1.5; y: parent.height - 5 - 3 * 7 - 3; spacing: 4
            Repeater { model: 4; Rectangle { width: 3; height: 3; radius: 1.5; color: p.theme.foreground_muted ?? Defaults.foregroundMuted } }
        }
    }
    // the screen's corners
    Repeater {
        model: 4
        ScreenCorner {
            required property int index
            radius: p.r * 1.5
            corner: index
            x: index % 2 ? p.width - width : 0
            y: index > 1 ? p.height - height : 0
        }
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: p.theme.border ?? Defaults.border; radius: 3 }
}
