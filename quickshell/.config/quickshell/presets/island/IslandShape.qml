import QtQuick
import "../../components"

// One bubble of the island, sized by what it holds (contentWidth, contentHeight) and moved,
// grown and shrunk through Motion. On a notch it is flush with the screen's edge, its corners on
// that side off the screen; floating, it keeps `margin` from the edge. `body` is the part that
// shows, for the glass, the shadow and the pointer.
Item {
    id: shape

    property string edge: "top"          // "top" | "bottom"
    property bool notch: true
    property real margin: 10             // floating: from the edge
    property real contentWidth: 0
    property real contentHeight: 0
    property real padding: 14
    property real radius: 18
    property color color: Defaults.background
    property color borderColor: Defaults.border
    property real centerX: 0             // where its middle sits, in the parent
    property bool shown: true
    default property alias content: holder.data
    readonly property alias body: card
    readonly property bool hovered: hover.hovered
    signal clicked(int button)

    // The part off the screen, on a notch
    readonly property real lift: notch ? radius : 0
    readonly property real visibleHeight: contentHeight + padding   // half the padding above and below
    readonly property real outer: (notch ? 0 : margin) + visibleHeight   // from the edge to its far side

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Rectangle {
        id: card
        readonly property real targetW: shape.shown ? shape.contentWidth + 2 * shape.padding : 0
        readonly property real targetH: shape.visibleHeight + shape.lift
        width: targetW
        height: targetH
        x: Math.round(shape.centerX - width / 2)
        y: shape.edge === "top" ? (shape.notch ? -shape.lift : shape.margin)
                                : shape.height - height + (shape.notch ? shape.lift : -shape.margin)
        radius: Math.min(shape.radius, (shape.visibleHeight) / 2 + (shape.notch ? shape.lift : 0))
        color: shape.color
        border.width: 1
        border.color: shape.borderColor
        opacity: shape.shown ? 1 : 0
        clip: true

        Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        HoverHandler {
            id: hover
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (point, button) => shape.clicked(button)
        }

        // What it holds, on the part that shows, centred
        Item {
            id: holder
            x: shape.padding
            y: (shape.edge === "top" ? shape.lift : 0) + shape.padding * 0.5
            width: Math.max(0, card.width - 2 * shape.padding)
            height: shape.contentHeight
        }
    }
}
