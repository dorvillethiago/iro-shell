import QtQuick
import ".."

// A folder in the colors that theme/folder_icons.py gives the real icons (`palette` there).
Item {
    id: folder
    property string look: "original"
    readonly property real tint: look === "muted" ? 0.2 : 0
    property color gray
    property color light
    property color accent
    readonly property color dark: "#111111"
    readonly property color tab: look === "original" ? "#438de6" : look === "accent" ? mix(accent, dark, 0.25) : mix(mix(gray, light, 0.18), accent, tint)
    readonly property color front: look === "original" ? "#a4caee" : look === "accent" ? mix(accent, "#ffffff", 0.28) : mix(mix(gray, light, 0.3), accent, tint)
    readonly property color symbol: look === "original" ? "#438de6" : look === "accent" ? mix(accent, dark, 0.35) : accent
    readonly property real corner: width * 0.09
    width: 46
    height: width * 0.86

    function mix(a: color, b: color, share: real): color {
        return Qt.rgba(a.r + (b.r - a.r) * share, a.g + (b.g - a.g) * share, a.b + (b.b - a.b) * share, 1);
    }

    component Part: Rectangle {
        antialiasing: true
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }
    Part { width: folder.width * 0.46; height: folder.height * 0.5; radius: folder.corner; color: folder.tab }
    Part { y: folder.height * 0.13; width: folder.width; height: folder.height * 0.6; radius: folder.corner; color: folder.tab }
    Part { y: folder.height * 0.25; width: folder.width; height: folder.height * 0.75; radius: folder.corner; color: folder.front }

    // A download arrow
    Item {
        id: mark
        readonly property real line: Math.max(1.5, folder.width * 0.055)
        anchors.horizontalCenter: parent.horizontalCenter
        y: folder.height * 0.38
        width: folder.width * 0.34
        height: width
        Part { anchors.horizontalCenter: parent.horizontalCenter; width: mark.line; height: mark.height * 0.7; color: folder.symbol }
        Part { x: mark.width * 0.12; y: mark.height * 0.46; width: mark.width * 0.5; height: mark.line; rotation: 45; color: folder.symbol }
        Part { x: mark.width * 0.38; y: mark.height * 0.46; width: mark.width * 0.5; height: mark.line; rotation: -45; color: folder.symbol }
        Part { y: mark.height - mark.line; width: mark.width; height: mark.line; color: folder.symbol }
    }
}
