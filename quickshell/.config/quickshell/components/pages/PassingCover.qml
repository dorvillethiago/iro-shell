import QtQuick
import ".."

// A cover that changes as in a row of them: the old one leaves to one side, fading, while the
// new one comes in from the other. It waits for the new picture to load, but not long.
Item {
    id: passing

    property string source
    property string shown: ""        // the one in view, or coming in
    property bool back: false        // the new one comes from the left, or above (else from the right, or below)
    property bool upright: false     // up and down instead: the next comes from below
    property real travel: 18
    readonly property string axis: upright ? "y" : "x"
    readonly property int side: back ? -1 : 1     // where the new one comes from
    property bool instant: false     // change at once (while it isn't seen)
    property real radius: 0
    property color color             // the plain tile, while there is no cover
    property color tint
    property int sourceWidth: 256
    property int limit: 600          // how long it waits for the new picture

    property RoundedPicture here: one
    readonly property RoundedPicture spare: here === one ? two : one

    Component.onCompleted: settle()
    onSourceChanged: {
        if (instant) {
            settle();
        } else if (source === shown) {
            deadline.stop();         // back to the one in view before the other came
        } else {
            // the spare one may still be leaving: it is nearly gone, and is needed
            move.stop();
            here.opacity = shown === "" ? 0 : 1;
            here[axis] = 0;
            spare.opacity = 0;
            spare.source = source;
            deadline.restart();
            check();
        }
    }
    function check(): void {
        if (deadline.running && (source === "" || spare.status === Image.Ready))
            pass();
    }
    function pass(): void {
        deadline.stop();
        const old = here;
        here = spare;
        shown = source;
        here[axis] = side * travel;
        leaveFade.target = leaveSlide.target = old;
        leaveSlide.to = -side * travel;
        comeFade.target = comeSlide.target = here;
        comeFade.to = shown === "" ? 0 : 1;
        move.start();
    }
    function settle(): void {
        deadline.stop();
        move.stop();
        shown = source;
        here.source = source;
        here[axis] = 0;
        here.opacity = source === "" ? 0 : 1;
        spare.opacity = 0;
    }
    Timer {
        id: deadline
        interval: passing.limit
        onTriggered: passing.pass()
    }
    ParallelAnimation {
        id: move
        NumberAnimation { id: leaveFade; property: "opacity"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        NumberAnimation { id: leaveSlide; property: passing.axis; duration: Motion.durSlow; easing.type: Motion.easeStandard }
        NumberAnimation { id: comeFade; property: "opacity"; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        NumberAnimation { id: comeSlide; property: passing.axis; to: 0; duration: Motion.durSlow; easing.type: Motion.easeStandard }
    }

    Rectangle {
        anchors.fill: parent
        radius: passing.radius
        color: passing.color
        opacity: passing.shown === "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    }
    RoundedPicture {
        id: one
        width: passing.width
        height: passing.height
        radius: passing.radius
        tint: passing.tint
        sourceWidth: passing.sourceWidth
        onStatusChanged: passing.check()
    }
    RoundedPicture {
        id: two
        opacity: 0
        width: passing.width
        height: passing.height
        radius: passing.radius
        tint: passing.tint
        sourceWidth: passing.sourceWidth
        onStatusChanged: passing.check()
    }
}
