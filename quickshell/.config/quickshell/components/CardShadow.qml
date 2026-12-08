import QtQuick
import QtQuick.Effects

// A floating card's shadow, as strong as the frame's (Appearance > Shadows), falling a little down
// as if lit from above, like the windows'. Put it just before the card, beside it: cards clip
// what is inside them. It follows the card's place, size, corners and fade; `via` is the item
// that holds the card when that is what moves (a column of panels).
RectangularShadow {
    id: shadow

    required property Item target
    property Item via: null
    readonly property var strength: Shadow.current ?? Shadow.last

    objectName: "cardShadow"
    x: target.x + (via ? via.x : 0)
    y: target.y + (via ? via.y : 0)
    width: target.width
    height: target.height
    radius: (target as Rectangle)?.radius ?? 0
    opacity: target.opacity * (via ? via.opacity : 1)
    visible: color.a > 0.001 && target.visible && (!via || via.visible) && opacity > 0.001

    blur: strength[0]
    spread: strength[2] / 2
    offset: Qt.vector2d(0, Math.round(strength[0] / 5))
    color: Qt.rgba(0, 0, 0, Shadow.current ? strength[1] : 0)
    Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
}
