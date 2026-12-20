import QtQuick
import ".."

// Where the keys are: an outline in the accent just around its parent, fading in and out
Rectangle {
    property bool shown: false
    property real around: 3
    property color ringColor: Defaults.accent
    anchors.fill: parent
    anchors.margins: -around
    color: "transparent"
    border.width: 2
    border.color: ringColor
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
}
