import QtQuick
import QtQuick.Effects

// A card's glass: the blurred wallpaper, cut to where the card is on the screen. niri's blur
// can't fade, so a card that faded in showed its blur first; this is a picture, so it fades
// and moves with the card. It shows the wallpaper, never the windows under the card, and
// fills the screen as the overview backdrop does, so the two line up.
// Put it just before the card, as a sibling, in a window that fills the screen.
Item {
    id: glass

    required property Item target
    property string source: ""
    property real radius: 0

    x: target.x
    y: target.y
    width: target.width
    height: target.height
    opacity: target.opacity
    visible: target.visible && target.opacity > 0 && source !== ""

    Rectangle {
        id: shape
        anchors.fill: parent
        radius: glass.radius
        visible: false
        layer.enabled: true
    }

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Image {
            objectName: "glassImage"
            x: -glass.x
            y: -glass.y
            width: glass.parent ? glass.parent.width : 0
            height: glass.parent ? glass.parent.height : 0
            source: glass.source
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            retainWhileLoading: true    // a new wallpaper replaces the old one, never a blank
        }
    }
}
