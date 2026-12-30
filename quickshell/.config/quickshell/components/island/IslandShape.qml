import QtQuick
import ".."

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
    // Lit (Lit.qml), given a theme, as strong as `light` says: from the top; joined to the screen's
    // edge, from its free edge instead, for the other one belongs to the screen. Without a theme,
    // a flat card with an even line.
    property var litTheme: null
    property real light: Lit.strength
    property real rimmed: litTheme ? 1 : 0
    property real glow: litTheme ? light : 0
    // Where the light ends: on a low card, at its other side
    readonly property real reach: Math.min(Lit.reach, card.shows)
    property bool fading: false          // what it is in fades
    Behavior on rimmed { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    Behavior on glow { NumberAnimation { duration: Motion.durOpen; easing.type: Motion.easeStandard } }
    property real centerX: 0             // where its middle sits, in the parent
    property bool shown: true
    property string page: ""             // what is open in it, "" for nothing: another one has its own motion (goOpen)
    property bool follows: false         // what it holds folds or unfolds by itself: the island keeps to it
    property bool resting: false         // at rest: coming to it has its own motion (goHome)
    property var lastLit: ({})           // the theme it was lit with, while the light goes
    onLitThemeChanged: if (litTheme) lastLit = litTheme
    default property alias content: holder.data
    readonly property alias body: card
    readonly property bool resizing: sizing.running || homing.running || opening.running     // on the way to a new size
    readonly property bool hovered: hover.hovered
    signal clicked(int button)
    function snap(): void { card.snap(); }
    // Its own colour behind an item in it, `down` px below that item's top
    function behind(item: Item, down: real): color {
        let y = down;
        for (let i = item; i && i !== card; i = i.parent) y += i.y;     // not mapToItem: this follows as they move
        return lighting.colorAt(y);
    }

    // How far it has come away from the edge, 0 (a notch) to 1 (floating): it moves there through
    // Motion when it changes, while it takes its new size
    property real detach: 1
    readonly property real detachTo: notch ? 0 : 1
    onDetachToChanged: Qt.callLater(card.resize)
    NumberAnimation { id: detaching; target: shape; property: "detach"; duration: Motion.durSlow; easing.type: Motion.easeEmphasized }
    // The part off the screen, on a notch
    readonly property real liftNow: radius * (1 - detach)
    readonly property real visibleHeight: contentHeight + 2 * verticalPadding
    // Coming home, what it held and what comes keep their place while the padding changes
    property real paddingNow: verticalPadding
    // Past its rest height, the bounce is shared above and below
    readonly property real squeeze: homing.running ? Math.min(0, card.shows - visibleHeight) / 2 : 0

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Rectangle {
        id: card
        readonly property real targetW: shape.shown ? shape.contentWidth + 2 * shape.padding : 0
        readonly property real targetH: shape.visibleHeight
        // The part that shows, of its height
        property real shows: 0
        height: shows + shape.liftNow
        // Sized only by `resize`, once what it holds has settled (a binding would put it at its
        // new size before the animation starts): width and height together, about its middle,
        // which never moves
        Component.onCompleted: {
            width = targetW;
            shows = targetH;
            shape.detach = shape.detachTo;
            wasResting = shape.resting;
            lastPage = shape.page;
        }
        property bool wasResting: false
        property string lastPage: ""
        onTargetWChanged: Qt.callLater(card.resize)
        onTargetHChanged: Qt.callLater(card.resize)
        function resize(): void {
            const home = shape.resting && !wasResting;
            const turned = shape.page !== "" && shape.page !== lastPage, first = lastPage === "";
            wasResting = shape.resting;
            lastPage = shape.page;
            if (home) {
                goHome();
                return;
            }
            if (turned || (shape.page !== "" && opening.running)) {
                goOpen(turned && first);
                return;
            }
            const there = Math.abs(targetW - width) < 0.5 && Math.abs(targetH - shows) < 0.5;     // the end of a fold
            if ((shape.follows || there) && !sizing.running && !homing.running && !opening.running && !detaching.running) {
                width = targetW;
                shows = targetH;
                shape.paddingNow = shape.verticalPadding;
                return;
            }
            opening.stop();
            if (shape.detach === shape.detachTo) {
                detaching.stop();
            } else if (!detaching.running || detaching.to !== shape.detachTo) {
                detaching.to = shape.detachTo;
                detaching.restart();
            }
            homing.stop();
            shape.paddingNow = shape.verticalPadding;
            const growing = targetW * targetH > width * shows;
            sizing.stop();
            for (const a of [sizeW, sizeH]) {
                a.stop();
                // a slight give past its size, and back: more when it grows than when it shrinks
                a.duration = growing ? Motion.durSlow + 100 : Motion.durNormal + 60;
                a.easing.type = Motion.easeSpring;
                a.easing.overshoot = growing ? Motion.overshootShape : Motion.overshootShape / 2;
            }
            sizeW.to = targetW;
            sizeH.to = targetH;
            sizing.start();
        }
        ParallelAnimation {
            id: sizing
            NumberAnimation { id: sizeW; target: card; property: "width" }
            NumberAnimation { id: sizeH; target: card; property: "shows" }
        }
        // At its new size and place at once
        function snap(): void {
            opening.stop();
            sizing.stop();
            homing.stop();
            detaching.stop();
            width = targetW;
            shows = targetH;
            shape.paddingNow = shape.verticalPadding;
            shape.detach = shape.detachTo;
            wasResting = shape.resting;
            lastPage = shape.page;
        }
        // To what was opened, or another tab: at once, the same few pixels too far as coming home
        function goOpen(first: bool): void {
            sizing.stop();
            homing.stop();
            detaching.stop();
            opening.stop();
            const way = (a, from, to, give) => {
                a.to = to;
                a.easing.bezierCurve = Motion.curveOpen(Math.abs(to - from) < 1 ? 0 : Math.min(0.06, give / Math.abs(to - from)));
            };
            // Getting narrower, its sides wait until what it held has nearly gone
            openLean.duration = first && targetW < width ? Math.round(0.75 * Motion.durInstant) : 0;
            openW.duration = Motion.durOpen - openLean.duration;
            way(openW, width, targetW, giveW);
            way(openH, shows, targetH, giveW);
            way(openPadding, shape.paddingNow, shape.verticalPadding, 0);
            way(openDetach, shape.detach, shape.detachTo, 0);
            opening.start();
        }
        ParallelAnimation {
            id: opening
            SequentialAnimation {
                PauseAnimation { id: openLean }
                NumberAnimation { id: openW; target: card; property: "width"; easing.type: Easing.BezierSpline }
            }
            NumberAnimation { id: openH; target: card; property: "shows"; duration: Motion.durOpen; easing.type: Easing.BezierSpline }
            NumberAnimation { id: openPadding; target: shape; property: "paddingNow"; duration: Motion.durOpen; easing.type: Easing.BezierSpline }
            NumberAnimation { id: openDetach; target: shape; property: "detach"; duration: Motion.durOpen; easing.type: Easing.BezierSpline }
        }
        // To rest, in one move: once what it held is nearly gone, it shrinks and joins the edge
        // together, goes a few pixels too far (its content staying in the middle), and settles
        readonly property real giveW: 6
        readonly property real giveH: 4
        function goHome(): void {
            opening.stop();
            sizing.stop();
            detaching.stop();
            const way = (a, from, to, give) => {
                a.to = to;
                // only when it shrinks, and never more than a tenth of the way
                a.easing.bezierCurve = Motion.curveHome(from > to ? Math.min(0.1, give / (from - to)) : 0);
            };
            way(homeW, width, targetW, giveW);
            way(homeH, shows, targetH, giveH);
            way(homePadding, shape.paddingNow, shape.verticalPadding, 0);
            way(homeDetach, shape.detach, shape.detachTo, 0);
            homing.restart();
        }
        SequentialAnimation {
            id: homing
            PauseAnimation { duration: Motion.homeLean }
            ParallelAnimation {
                NumberAnimation { id: homeW; target: card; property: "width"; duration: Motion.durHome; easing.type: Easing.BezierSpline }
                NumberAnimation { id: homeH; target: card; property: "shows"; duration: Motion.durHome; easing.type: Easing.BezierSpline }
                NumberAnimation { id: homePadding; target: shape; property: "paddingNow"; duration: Motion.durHome; easing.type: Easing.BezierSpline }
                NumberAnimation { id: homeDetach; target: shape; property: "detach"; duration: Motion.durHome; easing.type: Easing.BezierSpline }
            }
        }
        // Both edges move smoothly while it resizes (one on whole pixels and one not made the
        // middle wobble by half a pixel a frame); on whole pixels once it rests, for a crisp border
        x: shape.resizing ? shape.centerX - width / 2 : Math.round(shape.centerX - width / 2)
        y: shape.edge === "top" ? -shape.liftNow + shape.margin * shape.detach
                                : shape.height - height + shape.liftNow - shape.margin * shape.detach
        // Corners at most half the part that shows: a pill at most
        radius: Math.min(shape.radius, shows / 2)
        color: shape.color
        border.width: 1
        border.color: shape.borderColor
        opacity: shape.shown ? 1 : 0
        layer.enabled: shape.litTheme !== null && (shape.fading || opacity < 1)     // fades as one: LitCard
        clip: true

        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        LitCard {
            id: lighting
            theme: shape.litTheme ?? shape.lastLit
            anchors.fill: parent
            radius: parent.radius
            opacity: shape.rimmed
            base: shape.color
            line: shape.borderColor
            glow: shape.glow
            // The edge that is free: the top one floating, the lower one on a notch at the top
            above: shape.edge === "top" ? shape.detach : 1
            reach: shape.reach
        }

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
            // against the screen's edge: the card grows away from it. On the bottom edge its bottom
            // stays put while its height changes at once, so views stand on it (IslandWindow.standing)
            y: shape.edge === "top" ? shape.liftNow + shape.paddingNow + shape.squeeze
                                    : card.shows - shape.paddingNow - shape.squeeze - height
            height: shape.contentHeight
        }
    }
}
