import QtQuick
import QtQuick.Shapes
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
    property real padding: 14                     // at the sides
    property real verticalPadding: padding / 2    // above and below: half, for a pill; the same, for a card
    property real radius: 18
    property real flare: 0                // on a notch: where it meets the screen's edge, it flares into it
    property color color: Defaults.background
    property color borderColor: Defaults.border
    property real centerX: 0             // where its middle sits, in the parent
    // It grows and shrinks about its middle: only the middle itself moves (split, beside the
    // slot's bubble), never the card by its side
    Behavior on centerX { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeSpring; easing.overshoot: 1.2 } }
    property bool shown: true
    // Bouncy: it grows past its size and settles back, and shrinks with a lighter settle
    property bool springy: true
    default property alias content: holder.data
    readonly property alias body: card
    readonly property bool hovered: hover.hovered
    signal clicked(int button)

    // The part off the screen, on a notch
    readonly property real lift: notch ? radius : 0
    readonly property real visibleHeight: contentHeight + 2 * verticalPadding
    readonly property real outer: (notch ? 0 : margin) + visibleHeight   // from the edge to its far side

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Rectangle {
        id: card
        readonly property real targetW: shape.shown ? shape.contentWidth + 2 * shape.padding : 0
        readonly property real targetH: shape.visibleHeight + shape.lift
        // Sized only by `resize`, once what it holds has settled (a binding would put it at its
        // new size before the animation starts): width and height together, about its middle
        Component.onCompleted: {
            width = targetW;
            height = targetH;
        }
        onTargetWChanged: Qt.callLater(card.resize)
        onTargetHChanged: Qt.callLater(card.resize)
        function resize(): void {
            const growing = targetW * targetH > width * height;
            for (const a of [sizeW, sizeH]) {
                a.stop();
                a.duration = growing ? Motion.durSlow + 70 * Motion.speedFactor : Motion.durSlow;
                a.easing.type = shape.springy ? Motion.easeSpring : growing ? Motion.easeEmphasized : Motion.easeStandard;
                a.easing.overshoot = growing ? 1.5 : 0.9;
            }
            sizeW.to = targetW;
            sizeH.to = targetH;
            sizeW.start();
            sizeH.start();
        }
        NumberAnimation { id: sizeW; target: card; property: "width" }
        NumberAnimation { id: sizeH; target: card; property: "height" }
        x: Math.round(shape.centerX - width / 2)
        y: shape.edge === "top" ? (shape.notch ? -shape.lift : shape.margin)
                                : shape.height - height + (shape.notch ? shape.lift : -shape.margin)
        // A notch: corners at most half the part that shows, and clear of the flares above them;
        // floating: a pill at most
        readonly property real shows: height - shape.lift
        radius: shape.notch ? Math.max(0, Math.min(shape.radius, shows / 2, shows - shape.flare))
                            : Math.min(shape.radius, shows / 2)
        color: shape.color
        border.width: 1
        border.color: shape.borderColor
        opacity: shape.shown ? 1 : 0
        clip: true

        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        HoverHandler {
            id: hover
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (point, button) => shape.clicked(button)
        }

        // What it holds, across the card: each view centres itself in it (anchors.horizontalCenter),
        // so it stays put while the card grows or shrinks around it, and one leaving doesn't move
        Item {
            id: holder
            width: card.width
            // against the screen's edge: the card grows away from it
            y: shape.edge === "top" ? shape.lift + shape.verticalPadding
                                    : card.height - shape.lift - shape.verticalPadding - height
            height: shape.contentHeight
        }
    }

    // The flares: a concave corner each side, joining the card to the screen's edge, over the
    // card's edge line there so there is no seam
    component Flare: Shape {
        id: fl
        property bool leftSide: true
        property real size: 10
        property color fill: Defaults.background
        property color line: Defaults.border
        width: size + 1
        height: size
        preferredRendererType: Shape.CurveRenderer
        // drawn for the left side at the top edge; mirrored for the right, flipped for the bottom
        transform: Scale {
            origin.x: fl.width / 2
            origin.y: fl.height / 2
            xScale: fl.leftSide ? 1 : -1
            yScale: shape.edge === "top" ? 1 : -1
        }
        ShapePath {
            fillColor: fl.fill
            strokeWidth: -1
            startX: 0; startY: 0
            PathLine { x: fl.size + 1; y: 0 }
            PathLine { x: fl.size + 1; y: fl.size }
            PathLine { x: fl.size; y: fl.size }
            PathArc { x: 0; y: 0; radiusX: fl.size; radiusY: fl.size; direction: PathArc.Counterclockwise }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: fl.line
            strokeWidth: 1
            startX: fl.size; startY: fl.size
            PathArc { x: 0; y: 0; radiusX: fl.size; radiusY: fl.size; direction: PathArc.Counterclockwise }
        }
    }
    Flare {
        visible: shape.notch && shape.flare > 0 && card.width > 2 * shape.flare
        leftSide: true
        size: shape.flare
        fill: shape.color
        line: shape.borderColor
        opacity: card.opacity
        x: card.x - shape.flare
        y: shape.edge === "top" ? 0 : shape.height - height
    }
    Flare {
        visible: shape.notch && shape.flare > 0 && card.width > 2 * shape.flare
        leftSide: false
        size: shape.flare
        fill: shape.color
        line: shape.borderColor
        opacity: card.opacity
        x: card.x + card.width - 1
        y: shape.edge === "top" ? 0 : shape.height - height
    }
}
