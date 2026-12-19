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
    property real padding: 14                     // at the sides
    property real verticalPadding: padding / 2    // above and below: half, for a pill; the same, for a card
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
    // How far it has come away from the edge, 0 (a notch) to 1 (floating): it moves there through
    // Motion when it changes, while it takes its new size
    property real detach: notch ? 0 : 1
    Behavior on detach { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeEmphasized } }
    readonly property real liftNow: radius * (1 - detach)
    readonly property real visibleHeight: contentHeight + 2 * verticalPadding
    readonly property real outer: (notch ? 0 : margin) + visibleHeight   // from the edge to its far side

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Rectangle {
        id: card
        readonly property real targetW: shape.shown ? shape.contentWidth + 2 * shape.padding : 0
        readonly property real targetH: shape.visibleHeight + shape.lift
        // Sized only by `resize`, once what it holds has settled (a binding would put it at its
        // new size before the animation starts): width and height together, about its middle,
        // which never moves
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
                // a slight give past its size, and back: more when it grows than when it shrinks
                a.duration = growing ? Motion.durSlow + 100 : Motion.durNormal + 60;
                a.easing.type = Motion.easeSpring;
                a.easing.overshoot = growing ? Motion.overshootShape : Motion.overshootShape / 2;
            }
            sizeW.to = targetW;
            sizeH.to = targetH;
            sizeW.start();
            sizeH.start();
        }
        NumberAnimation { id: sizeW; target: card; property: "width" }
        NumberAnimation { id: sizeH; target: card; property: "height" }
        // Both edges move smoothly while it resizes (one on whole pixels and one not made the
        // middle wobble by half a pixel a frame); on whole pixels once it rests, for a crisp border
        x: sizeW.running ? shape.centerX - width / 2 : Math.round(shape.centerX - width / 2)
        y: shape.edge === "top" ? -shape.liftNow + shape.margin * shape.detach
                                : shape.height - height + shape.liftNow - shape.margin * shape.detach
        // Corners at most half the part that shows: a pill at most
        readonly property real shows: height - shape.liftNow
        radius: Math.min(shape.radius, shows / 2)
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
        // As wide as the whole shape and still while the card morphs: views centre themselves in it,
        // and centring rounds to whole pixels, so in a holder as wide as the card (a new width every
        // frame) they flicked a pixel sideways back and forth while it changed shape
        Item {
            id: holder
            width: shape.width
            x: Math.round(shape.centerX - width / 2) - card.x
            // against the screen's edge: the card grows away from it
            y: shape.edge === "top" ? shape.liftNow + shape.verticalPadding
                                    : card.height - shape.liftNow - shape.verticalPadding - height
            height: shape.contentHeight
        }
    }
}
