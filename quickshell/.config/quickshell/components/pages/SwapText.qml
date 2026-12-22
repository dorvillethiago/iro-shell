import QtQuick
import ".."

// Text that changes with a little motion: the old fades out, the new drops in (the panel's
// states, the inbox's)
Text {
    textFormat: Text.PlainText
    id: swapText
    font.family: Type.sans
    property string value
    property int delay: 0            // how long the new waits, for one part after another
    property real from: 4            // how far above its place it starts (below 0: under it)
    property real away: 0            // how far below it the old one goes (below 0: above it)
    property bool instant: false     // put the new text in at once (while it isn't seen)
    Component.onCompleted: text = value
    onValueChanged: {
        if (value === "" || text === value)
            return;                  // nothing to say: keep the last, as it goes
        if (instant) {
            swap.stop();
            text = value;
            opacity = 1;
            drop.y = 0;
        } else {
            swap.restart();
        }
    }
    transform: Translate { id: drop }
    SequentialAnimation {
        id: swap
        ParallelAnimation {
            NumberAnimation { target: swapText; property: "opacity"; to: 0; duration: swapText.away !== 0 ? Motion.durFast : Motion.durInstant; easing.type: Motion.easeExit }
            NumberAnimation { target: drop; property: "y"; to: swapText.away; duration: swapText.away !== 0 ? Motion.durFast : Motion.durInstant; easing.type: Motion.easeExit }
        }
        ScriptAction { script: { swapText.text = swapText.value; drop.y = -swapText.from; } }
        PauseAnimation { duration: Motion.speedFactor === 0 ? 0 : swapText.delay }
        ParallelAnimation {
            NumberAnimation { target: swapText; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: drop; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
}
