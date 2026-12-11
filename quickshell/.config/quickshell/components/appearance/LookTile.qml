import QtQuick
import ".."

// A small desktop in one base and color step: the frame and side bar, a window with a few
// lines of text, and a card with a level and a button. The colors are those theme/palette.py would write;
// the level takes the support color.
Rectangle {
    id: tile
    required property var theme
    required property string baseKey
    required property string step
    property string accent: Defaults.accent
    property string support: "off"
    property var hues: []
    property bool selected: false
    signal clicked()

    readonly property var look: ThemePalette.apply(baseKey, accent, step)
    readonly property string supportColor: ThemePalette.support(look.accent, support, hues)
    readonly property real corner: (theme.border_radius ?? 16) === 0 ? 0 : Math.min(10, Math.round((theme.border_radius ?? 16) * 0.5))

    radius: corner
    color: look.base.background
    border.width: selected ? 2 : 1
    border.color: selected ? (theme.accent ?? Defaults.accent) : mouse.containsMouse ? (theme.foreground_muted ?? Defaults.foregroundMuted) : (theme.border ?? Defaults.border)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

    component Part: Rectangle {
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }

    // the side bar, with the current workspace
    Part {
        x: tile.width * 0.05; y: tile.height * 0.14
        width: Math.max(2, tile.width * 0.025); height: tile.height * 0.16
        radius: width / 2
        color: tile.look.accent
    }
    // a window
    Part {
        id: win
        x: tile.width * 0.13; y: tile.height * 0.12
        width: tile.width * 0.5; height: tile.height * 0.76
        radius: Math.max(2, tile.corner * 0.5)
        color: tile.look.base.background
        border.width: 1
        border.color: tile.look.base.border
        Column {
            x: win.width * 0.12; y: win.height * 0.16
            spacing: win.height * 0.1
            Part { width: win.width * 0.5; height: Math.max(2, win.height * 0.06); radius: height / 2; color: tile.look.accent }
            Part { width: win.width * 0.7; height: Math.max(2, win.height * 0.06); radius: height / 2; color: tile.look.base.foreground }
            Part { width: win.width * 0.6; height: Math.max(2, win.height * 0.06); radius: height / 2; color: tile.look.base.foreground_muted }
        }
    }
    // a card
    Part {
        id: card
        x: tile.width * 0.68; y: tile.height * 0.34
        width: tile.width * 0.26; height: tile.height * 0.54
        radius: Math.max(2, tile.corner * 0.5)
        color: tile.look.base.surface_variant
        border.width: 1
        border.color: tile.look.base.border
        Part { x: card.width * 0.15; y: card.height * 0.22; width: card.width * 0.55; height: Math.max(2, card.height * 0.1); radius: height / 2; color: tile.look.base.foreground }
        Part { x: card.width * 0.15; y: card.height * 0.42; width: card.width * 0.5; height: Math.max(2, card.height * 0.07); radius: height / 2; color: tile.supportColor }
        Part { x: card.width * 0.15; y: card.height * 0.62; width: card.width * 0.7; height: card.height * 0.2; radius: height / 2; color: tile.look.accent }
    }

    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.clicked() }
}
