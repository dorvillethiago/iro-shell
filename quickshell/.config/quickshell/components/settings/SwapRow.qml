import QtQuick
import ".."

// One of two rows that take turns in the same place (a card's buttons, and its "are you sure"):
// the one shown goes, then the other comes. Hidden, it takes no clicks.
Row {
    id: swap
    property bool shown: false
    spacing: 8
    enabled: shown
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        // By where it goes: `shown` may not have reached these yet when it starts
        SequentialAnimation {
            PauseAnimation { duration: fade.targetValue === 0 ? 0 : Motion.durInstant }
            NumberAnimation { duration: fade.targetValue === 0 ? Motion.durInstant : Motion.durFast; easing.type: Motion.easeStandard }
        }
    }
}
