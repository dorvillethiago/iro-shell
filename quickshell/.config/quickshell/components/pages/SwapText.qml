import QtQuick
import ".."

// Text that changes with a little motion: the old fades out, the new drops in (the panel's
// states, the inbox's)
Text {
    textFormat: Text.PlainText
    id: swapText
    font.family: Type.sans
    property string value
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
        NumberAnimation { target: swapText; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        ScriptAction { script: { swapText.text = swapText.value; drop.y = -4; } }
        ParallelAnimation {
            NumberAnimation { target: swapText; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: drop; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
}
