pragma ComponentBehavior: Bound

import QtQuick
import "../../components"

// The island layout in small, for Settings > Layout, as its options set it: the island at the
// top or bottom edge, a notch or floating, split or not; a window clear of it.
Item {
    id: p
    property var theme: ({})
    property var options: ({})
    property string wallpaper: ""   // a path; the theme's color where there is none
    readonly property real k: width / 1920
    readonly property bool atTop: (options.edge ?? "top") === "top"
    readonly property bool notch: (options.shape ?? "notch") === "notch"
    readonly property bool split: options.split ?? false
    readonly property bool slot: (options.slot ?? "time") !== "none"
    readonly property real gaps: Math.max(3, (UserSettings.values.gaps ?? 16) * k)
    readonly property real r: Math.max(2, (theme.container_radius ?? 16) * k)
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
        radius: p.r * 0.8; color: Qt.alpha(p.theme.accent ?? Defaults.accent, 0.22); border.width: 1.5; border.color: p.theme.accent ?? Defaults.accent
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }

    // the island: the workspaces, and the slot beside them or in a bubble of its own
    Row {
        id: island
        spacing: 3
        x: (p.width - width) / 2
        y: p.atTop ? (p.notch ? -p.h : p.margin) : p.height - p.h - p.margin
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Repeater {
            model: p.split && p.slot ? [0, 1] : [0]
            Rectangle {
                id: bubble
                required property int modelData
                readonly property bool main: modelData === 0
                width: main ? (p.split || !p.slot ? p.h * 2.4 : p.h * 3.6) : p.h * 1.4
                height: p.h * (p.notch ? 2 : 1)
                y: p.notch && !p.atTop ? 0 : 0
                radius: p.h / 2
                color: p.theme.background ?? Defaults.background
                border.width: 1
                border.color: p.theme.border ?? Defaults.border
                Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                // dots, the focused one long
                Row {
                    visible: bubble.main
                    spacing: 2
                    x: p.h * 0.45
                    y: (p.notch && p.atTop ? p.h : 0) + p.h / 2 - 1.5
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            width: index === 1 ? 7 : 3; height: 3; radius: 1.5
                            color: index === 1 ? (p.theme.accent ?? Defaults.accent) : (p.theme.foreground_muted ?? Defaults.foregroundMuted)
                        }
                    }
                }
                // the slot
                Rectangle {
                    visible: p.slot && (!bubble.main || !p.split)
                    width: p.h * 0.7; height: 3; radius: 1.5
                    x: bubble.width - width - p.h * 0.4
                    y: (p.notch && p.atTop ? p.h : 0) + p.h / 2 - 1.5
                    color: p.theme.foreground ?? Defaults.foreground
                    opacity: 0.8
                }
            }
        }
    }
    Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: p.theme.border ?? Defaults.border; radius: 3 }
}
