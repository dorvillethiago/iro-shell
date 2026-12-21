import QtQuick
import ".."

// A text that fades out, changes, and fades back in, never a cut: set `shown`, not `text`
Text {
    id: ft
    property string shown: ""
    textFormat: Text.PlainText
    font.family: Type.sans
    Component.onCompleted: text = shown
    onShownChanged: swap.restart()
    SequentialAnimation {
        id: swap
        NumberAnimation { target: ft; property: "opacity"; to: 0; duration: Motion.durInstant }
        ScriptAction { script: ft.text = ft.shown }
        NumberAnimation { target: ft; property: "opacity"; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
    }
}
