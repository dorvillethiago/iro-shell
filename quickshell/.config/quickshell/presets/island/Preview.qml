pragma ComponentBehavior: Bound

import QtQuick
import "../../components"

// The island layout in small, for Settings > Layout, as its options set it: the island at the
// top or bottom edge, a notch or floating; a window clear of it.
Item {
    id: p
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property var options: ({})
    property string wallpaper: ""   // a path; the theme's color where there is none
    readonly property real k: width / 1920
    readonly property bool atTop: (options.edge ?? "top") === "top"
    readonly property bool notch: (options.shape ?? "notch") === "notch"
    readonly property real gaps: Math.max(3, Defaults.windowGaps * k)
    readonly property real r: square ? 0 : Math.max(2, (theme.container_radius ?? 16) * k)
    // The island, larger than to scale so it reads
    readonly property real h: Math.max(9, 34 * k * 2.2)
    readonly property real margin: notch ? 0 : Math.max(3, 10 * k * 2)
    readonly property real reach: margin + h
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

    // a window, clear of the island
    Rectangle {
        x: p.gaps; y: p.atTop ? p.reach + p.gaps : p.gaps
        width: parent.width / 2 - 1.5 * p.gaps; height: parent.height - p.reach - 2 * p.gaps
        radius: p.rr(p.r * 0.8); color: Qt.alpha(p.theme.accent ?? Defaults.accent, 0.22); border.width: 1.5; border.color: p.theme.accent ?? Defaults.accent
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }

    // the island: only the time
    Row {
        id: island
        spacing: 3
        x: (p.width - width) / 2
        y: p.atTop ? (p.notch ? -p.h : p.margin) : p.height - p.h - p.margin
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Repeater {
            model: [0]
            Rectangle {
                id: bubble
                required property int modelData
                readonly property bool main: modelData === 0
                width: p.h * 2.4
                height: p.h * (p.notch ? 2 : 1)
                y: p.notch && !p.atTop ? 0 : 0
                radius: p.rr(p.h / 2)
                color: p.theme.background ?? Defaults.background
                border.width: 1
                border.color: p.theme.border ?? Defaults.border
                Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                // the time
                Rectangle {
                    width: p.h * 1.1; height: 3; radius: p.rr(1.5)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (p.notch && p.atTop ? p.h : 0) + p.h / 2 - 1.5
                    color: p.theme.foreground ?? Defaults.foreground
                    opacity: 0.8
                }
            }
        }
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: p.theme.border ?? Defaults.border; radius: p.rr(3) }
}
