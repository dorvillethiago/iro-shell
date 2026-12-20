import QtQuick
import ".."

// A row of an island page: a round icon (lit when it is the one in use), the name, and at the right
// what it says about itself, or, under the pointer, what can be done (`actions`, in its place)
Item {
    id: row

    required property var host
    property string glyph
    property bool lit: false
    property string name
    property string status: ""       // at the right, muted
    property string statusGlyph: ""  // or a glyph there (a lock)
    property bool clickable: true
    readonly property bool hovered: hover.hovered
    property bool keepActions: false // the actions stay without the pointer (a question asked)
    readonly property bool showActions: (hovered || keepActions) && actionRow.children.length > 0 && actionsWanted
    property bool actionsWanted: true
    default property alias actions: actionRow.data
    signal clicked()

    width: parent?.width ?? 0
    height: 36
    readonly property int inset: 6   // the icon and the buttons, in from the hover's rounded edges

    Rectangle {
        anchors.fill: parent
        radius: row.host.rr(Math.max(6, row.host.tileRadius - 6))
        color: Qt.rgba(row.host.fg.r, row.host.fg.g, row.host.fg.b, 0.06)
        opacity: row.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
    }
    // (a handler: the row's buttons don't take the hover from it)
    HoverHandler { id: hover }
    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (row.clickable) row.clicked()
    }
    Rectangle {
        id: knob
        x: row.inset
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        radius: row.host.rr(12)
        color: row.lit ? row.host.accent : row.host.idle
        Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: row.glyph
            color: row.lit ? row.host.accentInk : row.host.fg
            font.family: Type.glyphs
            font.pixelSize: 12
            Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        }
    }
    Text {
        textFormat: Text.PlainText
        anchors.left: knob.right
        anchors.leftMargin: 10
        anchors.right: side.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.name
        color: row.host.fg
        font.family: Type.sans
        font.pixelSize: Type.body
        elide: Text.ElideRight
    }
    // What it says, or what can be done: one fades for the other
    Item {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: row.inset
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(says.visible ? says.implicitWidth : 0, row.showActions ? actionRow.implicitWidth : 0)
        height: parent.height
        Text {
            textFormat: Text.PlainText
            id: says
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: row.statusGlyph !== "" ? row.statusGlyph : row.status
            color: row.host.muted
            font.family: Type.family(row.statusGlyph !== "" ? "glyphs" : "sans")
            font.pixelSize: row.statusGlyph !== "" ? 13 : Type.caption
            opacity: row.showActions ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
        Row {
            id: actionRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            opacity: row.showActions ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
    }
}
