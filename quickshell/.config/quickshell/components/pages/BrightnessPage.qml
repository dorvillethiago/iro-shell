pragma ComponentBehavior: Bound
import QtQuick
import ".."

// The screens' brightness, in one card: each screen's name, then its level. Asking the monitors
// (DDC) can take most of a second and hold up the graphics driver, so it asks each time it shows,
// `lookAfter` ms late where the surface grows into it first (the island). State is in
// BrightnessState.
Item {
    id: page

    required property var host
    property int lookAfter: 0
    readonly property Item cardColumn: cards

    implicitWidth: host.contentWidth
    implicitHeight: cards.implicitHeight
    width: implicitWidth
    height: implicitHeight

    // Each opening starts afresh: here as it is built (the island builds it each time), beside
    // the side bar each time the popover opens
    Component.onCompleted: if (host.active) look()
    Connections {
        target: page.host
        ignoreUnknownSignals: true
        function onOpened() { page.look(); }
    }
    function look(): void {
        BrightnessState.error = "";
        if (lookAfter > 0) lookTimer.restart();
        else BrightnessState.refresh();
    }
    Timer { id: lookTimer; interval: page.lookAfter; onTriggered: BrightnessState.refresh() }

    Column {
        id: cards
        width: parent.width
        spacing: page.host.gap

        PageCard {
            host: page.host
            title: "Brightness"
            Repeater {
                // A count, so a change of value doesn't rebuild the level under the mouse
                model: BrightnessState.screens.length
                Column {
                    id: row
                    required property int index
                    readonly property var entry: BrightnessState.screens[index] ?? ({ output: "", name: "", value: 100, dims: false })
                    width: parent?.width ?? 0
                    spacing: 6
                    Row {
                        spacing: 8
                        Text {
                            text: row.entry.name
                            textFormat: Text.PlainText   // a monitor names itself
                            width: Math.min(implicitWidth, row.width - (row.entry.dims ? dims.width + 8 : 0))
                            elide: Text.ElideRight
                            color: page.host.fg
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                        }
                        Text {
                            textFormat: Text.PlainText
                            id: dims
                            visible: row.entry.dims
                            text: "Dims the picture"
                            color: page.host.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                        }
                    }
                    LevelPill {
                        host: page.host
                        value: row.entry.value
                        from: row.entry.dims ? BrightnessState.lowestDim : BrightnessState.lowest
                        to: 100
                        full: 100
                        glyph: BrightnessState.glyph(row.entry.output)
                        onMoved: value => BrightnessState.set(row.entry.output, Math.round(value))
                    }
                }
            }
            Text {
                textFormat: Text.PlainText
                visible: !BrightnessState.looked
                text: "Looking for screens…"
                color: page.host.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
            }
            Text {
                textFormat: Text.PlainText
                visible: BrightnessState.error !== ""
                width: parent?.width ?? 0
                wrapMode: Text.Wrap
                text: BrightnessState.error
                color: page.host.theme.urgent ?? Defaults.urgent
                font.family: Type.sans
                font.pixelSize: Type.caption
            }
        }
    }
}
