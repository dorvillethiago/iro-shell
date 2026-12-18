pragma ComponentBehavior: Bound

import QtQuick
import "."
import "settings"

// A slider for each screen. State is in BrightnessState.
Item {
    id: popover

    signal requestClose()
    property alias cardItem: card
    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color supportColor: accentColor   // the level
    property color urgentColor: Defaults.urgent
    property int cornerRadius: 16
    property int internalPadding: 12
    readonly property var theme: ({ accent: accentColor, foreground: fgColor, foreground_muted: mutedColor,
                                    urgent: urgentColor, border_radius: cornerRadius })
    readonly property var levelTheme: Object.assign({}, theme, { accent: supportColor })   // the sliders
    readonly property bool animating: openAnim.running || closeAnim.running

    width: card.width
    height: card.height

    component Words: Text {
        textFormat: Text.PlainText   // a monitor names itself
        font.family: Type.sans
        font.pixelSize: Type.caption
        color: popover.mutedColor
    }

    // Asking the monitors (DDC) can take most of a second and hold up the graphics driver: a
    // surface that grows into this page asks once it has grown
    property int lookAfter: 0

    function open(): void {
        closeAnim.stop();
        BrightnessState.error = "";
        if (lookAfter > 0) lookTimer.restart();
        else BrightnessState.refresh();
        visible = true;
        card.opacity = 0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) card.opacity = 1;
        else openAnim.restart();
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        openAnim.stop();
        if (Motion.speedFactor === 0) visible = false;
        else closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        visible = false;
    }

    Timer {
        id: lookTimer
        interval: popover.lookAfter
        onTriggered: BrightnessState.refresh()
    }
    NumberAnimation { id: openAnim; target: card; property: "opacity"; from: 0; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
    NumberAnimation {
        id: closeAnim
        target: card
        property: "opacity"
        to: 0
        duration: Motion.durFast
        easing.type: Motion.easeStandard
        onFinished: popover.visible = false
    }

    CardShadow { target: card }
    WallpaperGlass { target: card; source: popover.glassSource; originX: popover.x; originY: popover.y }
    Rectangle {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the hub's card)
        width: 320
        height: col.implicitHeight + popover.internalPadding * 2
        radius: popover.cornerRadius
        color: Qt.alpha(popover.bgColor, popover.bgOpacity)
        border.color: popover.borderColor
        border.width: 1
        clip: true
        Keys.onEscapePressed: popover.requestClose()

        MouseArea { anchors.fill: parent }   // or a click on the card closes it

        Column {
            id: col
            x: popover.internalPadding
            y: popover.internalPadding
            width: parent.width - popover.internalPadding * 2

            Row {
                height: 24
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰃠"
                    font.family: Type.glyphs
                    font.pixelSize: 16
                    color: popover.accentColor
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Brightness"
                    font.family: Type.sans
                    font.pixelSize: Type.heading
                    font.weight: Type.strong
                    color: popover.fgColor
                }
            }

            Repeater {
                // A count, so a change of value doesn't rebuild the slider under the mouse.
                model: BrightnessState.screens.length
                delegate: Item {
                    id: row
                    required property int index
                    readonly property var entry: BrightnessState.screens[index] ?? ({ output: "", name: "", value: 100, dims: false })
                    width: col.width
                    height: 58
                    Words {
                        id: label
                        y: 10
                        width: Math.min(implicitWidth, parent.width - percent.width - (row.entry.dims ? note.width + 8 : 0) - 8)
                        text: row.entry.name
                        elide: Text.ElideRight
                        color: popover.fgColor
                    }
                    Words {
                        id: note
                        y: 10
                        anchors.left: label.right
                        anchors.leftMargin: 8
                        visible: row.entry.dims
                        text: "Dims the picture"
                    }
                    Words {
                        id: percent
                        y: 10
                        anchors.right: parent.right
                        text: Math.round(slider.shown) + "%"
                        font.family: Type.mono
                    }
                    Slider {
                        id: slider
                        y: 30
                        theme: popover.levelTheme
                        from: row.entry.dims ? BrightnessState.lowestDim : BrightnessState.lowest
                        to: 100
                        step: 1
                        value: row.entry.value
                        onMoved: value => BrightnessState.set(row.entry.output, value)
                    }
                }
            }

            Unfold {
                open: !BrightnessState.looked
                Words { text: "Looking for screens…" }
            }
            Unfold {
                open: BrightnessState.error !== ""
                Words { width: parent?.width ?? 0; wrapMode: Text.Wrap; text: BrightnessState.error; color: popover.urgentColor }
            }
        }
    }
}
