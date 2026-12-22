pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Back, play or pause, on: for what plays (MediaState). The hover card's and the control panel's.
Row {
    id: buttons

    property color fg: Defaults.foreground
    property color accent: Defaults.accent
    property int size: 32            // each button's room; the icons are smaller
    property int iconSize: 18        // play and pause a third larger

    Repeater {
        model: [["󰒮", "previous"], ["", "toggle"], ["󰒭", "next"]]
        Item {
            id: button
            required property var modelData
            readonly property string what: modelData[1]
            objectName: "media-" + what
            width: buttons.size
            height: buttons.size
            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: button.what === "toggle" ? (MediaState.isPlaying ? "󰏤" : "󰐊") : button.modelData[0]
                color: area.containsMouse ? buttons.accent : buttons.fg
                opacity: (button.what === "previous" && !MediaState.canPrevious)
                         || (button.what === "next" && !MediaState.canNext) ? 0.35 : 1
                font.family: Type.glyphs
                font.pixelSize: button.what === "toggle" ? Math.round(buttons.iconSize * 4 / 3) : buttons.iconSize
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (button.what === "previous") MediaState.previous();
                    else if (button.what === "next") MediaState.next();
                    else MediaState.togglePlaying();
                }
            }
        }
    }
}
