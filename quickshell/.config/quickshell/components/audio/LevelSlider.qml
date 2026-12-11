import QtQuick
import ".."
import "../settings"

// An audio level on the brightness popover's slider, with its percentage beside it on one line.
// Muted shows as a gray slider.
Item {
    id: level

    required property AudioPopover page
    property real value: 0
    property real to: 1
    property real mark: NaN
    property bool muted: false
    property alias dragging: slider.dragging
    signal moved(real value)
    signal stepped(real delta)

    width: parent?.width ?? 0
    height: 28

    Text {
        id: percent
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        horizontalAlignment: Text.AlignRight
        text: Math.round(slider.shown * 100) + "%"
        font.family: Type.mono
        font.pixelSize: Type.caption
        color: level.muted ? level.page.mutedColor : level.page.fgColor
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }
    Slider {
        id: slider
        width: parent.width - percent.width - 8
        theme: ({
            accent: level.page.supportColor,
            foreground: level.page.fgColor,
            foreground_muted: level.page.mutedColor,
            border_radius: level.page.cornerRadius
        })
        to: level.to
        step: 0.01
        value: level.value
        mark: level.mark
        muted: level.muted
        wheelStep: 0.05
        onMoved: value => level.moved(value)
        onStepped: delta => level.stepped(delta)
    }
}
