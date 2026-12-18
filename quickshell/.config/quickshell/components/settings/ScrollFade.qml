import QtQuick
import QtQuick.Effects
import ".."

// Fades the edges of a scrolling list, to say there is more there: the list's own pixels
// go clear over `depth` px, so whatever is behind it (a card, the glass) shows through.
// An edge fades only while content is hidden past it, and eases in and out as that changes.
// Use it as the list's layer effect, only while the list can scroll:
//     layer.enabled: list.visibleArea.heightRatio < 1.0
//     layer.effect: ScrollFade { view: list }
// A list that scrolls sideways sets `horizontal`: its left and right edges fade.
MultiEffect {
    id: fade

    required property Flickable view
    property int depth: 24
    property bool horizontal: false
    // 0 shows the edge whole, 1 fades it fully (top or left, bottom or right).
    property real topFade: (horizontal ? view.atXBeginning : view.atYBeginning) ? 0 : 1
    property real bottomFade: (horizontal ? view.atXEnd : view.atYEnd) ? 0 : 1

    Behavior on topFade { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    Behavior on bottomFade { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

    // A soft mask, not a cut: thresholds at 0.5 with full spread follow the gradient's alpha.
    maskEnabled: true
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
    maskSource: mask

    Item {
        id: mask
        width: fade.width
        height: fade.height
        visible: false
        layer.enabled: true
        Rectangle {
            id: ramp
            anchors.fill: parent
            readonly property real edge: Math.min(0.5, fade.depth / Math.max(1, fade.horizontal ? width : height))
            gradient: Gradient {
                orientation: fade.horizontal ? Gradient.Horizontal : Gradient.Vertical
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 1 - fade.topFade) }
                GradientStop { position: ramp.edge; color: "white" }
                GradientStop { position: 1 - ramp.edge; color: "white" }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 1 - fade.bottomFade) }
            }
        }
    }
}
