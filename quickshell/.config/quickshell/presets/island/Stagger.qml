import QtQuick
import "../../components"

// One part's arrival, for views whose parts come one after another: `k` springs from 0 to 1
// (a little past it, and back) after `delay` once `shown`, and back to 0 at once (no delay, quickly) when not. A part reads it for its
// opacity and a small rise:
//     Stagger { id: a; shown: view.active; delay: 60 }
//     Text { opacity: a.k; transform: Translate { y: a.rise } }
Item {
    id: st
    visible: false
    property bool shown: false
    property int delay: 0
    property real k: 0
    readonly property real rise: (1 - k) * 6

    onShownChanged: {
        arrive.stop();
        leave.stop();
        (shown ? arrive : leave).start();
    }
    Component.onCompleted: k = shown ? 1 : 0
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: Motion.speedFactor === 0 ? 0 : st.delay }
        NumberAnimation { target: st; property: "k"; to: 1; duration: Motion.durSlow; easing.type: Motion.easeSpring; easing.overshoot: 1.6 }
    }
    NumberAnimation { id: leave; target: st; property: "k"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
}
