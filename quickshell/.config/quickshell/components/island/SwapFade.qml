import QtQuick
import ".."

// What it holds changes with a fade, as SwapText's words do: it goes, `shown` takes the new
// value, it comes back. Its contents read `shown`, not `value`.
Item {
    id: swap

    property var value
    property var shown: null
    property bool instant: false     // take the new value at once (while it isn't seen)
    readonly property string key: JSON.stringify(value ?? null)
    Component.onCompleted: shown = value
    onKeyChanged: {
        change.stop();
        if (instant) {
            shown = value;
            opacity = 1;
        } else {
            change.start();
        }
    }
    SequentialAnimation {
        id: change
        NumberAnimation { target: swap; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        ScriptAction { script: swap.shown = swap.value }
        NumberAnimation { target: swap; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }
}
