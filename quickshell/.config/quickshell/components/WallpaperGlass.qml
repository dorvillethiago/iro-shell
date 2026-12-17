import QtQuick
import QtQuick.Effects

// A card's glass: the blurred wallpaper, cut to where the card is on the screen. niri's blur
// can't fade, so a card that faded in showed its blur first; this is a picture, so it fades
// and moves with the card. It shows the wallpaper, never the windows under the card, and
// fills the screen as the overview backdrop does, so the two line up.
// Put it just before the card, beside it, as CardShadow is: it follows the card's place, size,
// corners and fade; `via` is the item that holds the card when that is what moves (a column
// of panels). `originX`/`originY` say where its parent is on the screen; `screenWidth`/
// `screenHeight` are the screen's size, for a window smaller than the screen (the toasts).
// It stays inside the card's border: under a see-through border, or the soft pixels of the
// card's edge, the bright picture showed as a light ring.
Item {
    id: glass

    required property Item target
    property Item via: null
    property string source: ""
    property real originX: 0
    property real originY: 0
    property real screenWidth: Window.width
    property real screenHeight: Window.height
    readonly property real inset: (target as Rectangle)?.border.width ?? 0

    objectName: "wallpaperGlass"
    x: target.x + (via ? via.x : 0)
    y: target.y + (via ? via.y : 0)
    width: target.width
    height: target.height
    opacity: target.opacity * (via ? via.opacity : 1)
    visible: target.visible && (!via || via.visible) && opacity > 0.001 && source !== ""

    Rectangle {
        id: shape
        anchors.fill: parent
        anchors.margins: glass.inset
        radius: Math.max(0, ((glass.target as Rectangle)?.radius ?? 0) - glass.inset)
        visible: false
        layer.enabled: true
    }

    Item {
        objectName: "glassArea"
        anchors.fill: parent
        anchors.margins: glass.inset
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Image {
            objectName: "glassImage"
            x: -(glass.originX + glass.x + glass.inset)
            y: -(glass.originY + glass.y + glass.inset)
            width: glass.screenWidth
            height: glass.screenHeight
            source: glass.source
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            retainWhileLoading: true    // a new wallpaper replaces the old one, never a blank
        }
    }
}
