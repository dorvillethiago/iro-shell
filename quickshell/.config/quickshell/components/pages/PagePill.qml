import QtQuick
import ".."

// A small round button of an island page: Disconnect, Connect, a card's chip. Lit: in the accent
// (what is on, or the one to press); warn: solid in the urgent colour (what can't be undone); plain:
// only its word (Cancel); a glyph and no word: a round icon button that reddens with warn (Forget).
Rectangle {
    id: pill

    required property var host
    property string text
    property bool lit: false
    property bool warn: false
    property bool plain: false
    property string glyph: ""
    signal clicked()

    readonly property color red: host.theme.urgent ?? Defaults.urgent
    readonly property bool round: glyph !== "" && text === ""
    readonly property bool solid: lit || (warn && !round)
    readonly property color fill: lit ? host.accent : red
    width: round ? 26 : label.implicitWidth + (plain ? 8 : 22)
    height: 26
    radius: host.rr(13)
    // Solid ones darken a little under the pointer; the others take a faint fill
    color: solid ? (area.containsMouse ? Qt.darker(fill, 1.1) : fill)
         : plain ? "transparent"
         : round && warn && area.containsMouse ? Qt.rgba(red.r, red.g, red.b, 0.16)
         : Qt.rgba(host.fg.r, host.fg.g, host.fg.b, area.containsMouse ? 0.12 : 0.05)
    border.width: solid || plain ? 0 : 1
    border.color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.1)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }

    Text {
        textFormat: Text.PlainText
        id: label
        anchors.centerIn: parent
        text: pill.round ? pill.glyph : pill.text
        color: pill.solid ? (pill.lit ? pill.host.accentInk : "#ffffff")
             : pill.round && pill.warn && area.containsMouse ? pill.red
             : pill.plain && !area.containsMouse ? pill.host.muted
             : pill.host.fg
        font.family: Type.family(pill.round ? "glyphs" : "sans")
        font.pixelSize: pill.round ? 13 : Type.caption
        font.weight: pill.solid ? Type.strong : Font.Medium
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.clicked()
    }
}
