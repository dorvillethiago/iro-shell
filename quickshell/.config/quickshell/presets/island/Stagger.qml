import QtQuick
import "../../components"

// One part's arrival, for views whose parts come one after another: `k` eases from 0 to 1
// after `delay` once `shown`, and back to 0 at once (no delay, quickly) when not. A part reads it for its
// opacity and a small rise:
//     Stagger { id: a; shown: view.active; delay: 60 }
//     Text { opacity: a.k; transform: Translate { y: a.rise } }
Item {
    id: st
    visible: false
    property bool shown: false
    property int delay: 0
    property real k: 0
    // rises as it arrives; leaving, it only fades (sinking, it would cross what comes next)
    readonly property real rise: shown ? (1 - k) * 6 : 0

    onShownChanged: {
        arrive.stop();
        leave.stop();
        (shown ? arrive : leave).start();
    }
    Component.onCompleted: k = shown ? 1 : 0
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: Motion.speedFactor === 0 ? 0 : st.delay }
        NumberAnimation { target: st; property: "k"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
    }
    NumberAnimation { id: leave; target: st; property: "k"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
}
