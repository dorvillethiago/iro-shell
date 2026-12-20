import QtQuick
import ".."

// A row in a menu (an app's tray menu): a mark on the left (a glyph, a check, a radio dot or an app's
// picture), the words, and on the right a key or an arrow into a submenu.
Item {
    id: row

    property string glyph: ""
    property string image: ""
    property string swatch: ""       // a color shown as the mark, such as #ff8000
    property string text: ""
    property string hint: ""         // a key, in the mono font
    property bool checked: false
    property bool radio: false       // a choice among several
    property bool checkable: false
    property bool more: false        // opens a submenu
    property bool back: false        // leads back out of a submenu
    property bool usable: true      // greyed out and doing nothing when false
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color hoverColor: Defaults.surfaceVariant
    readonly property bool hovered: mouse.containsMouse
    property bool keyed: false       // the keys are on it

    signal activated()

    width: parent?.width ?? 0
    height: 34

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: row.hoverColor
        opacity: (row.hovered || row.keyed) && row.usable ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        KeyRing { shown: row.keyed; around: 0; radius: parent.radius; ringColor: row.accentColor }
    }

    // The mark: a check or radio dot when the row has one, else its glyph or picture.
    Text {
        id: mark
        x: 10
        width: 18
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        visible: row.back || row.checkable || (row.glyph !== "" && row.image === "" && row.swatch === "")
        text: row.back ? "󰁍"
            : row.checkable ? (row.radio ? (row.checked ? "󰐾" : "󰄰") : (row.checked ? "󰄬" : ""))
            : row.glyph
        font.family: Type.glyphs
        font.pixelSize: 14
        color: row.checkable && row.checked ? row.accentColor : row.mutedColor
    }
    Rectangle {
        objectName: "hubSwatch"
        x: 11
        width: 16
        height: 16
        radius: 5
        anchors.verticalCenter: parent.verticalCenter
        visible: row.swatch !== ""
        color: visible ? row.swatch : "transparent"
        border.color: Qt.alpha(row.fgColor, 0.25)
        border.width: 1
    }
    Image {
        x: 11
        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter
        visible: !row.back && !row.checkable && row.image !== ""
        source: visible ? row.image : ""
        sourceSize: Qt.size(16, 16)
        asynchronous: true
    }

    Text {
        x: 36
        width: parent.width - x - (side.visible ? side.width + 18 : arrow.visible ? arrow.width + 18 : 12)
        anchors.verticalCenter: parent.verticalCenter
        text: row.text
        textFormat: Text.PlainText   // menus come from other apps
        elide: Text.ElideRight
        font.family: Type.sans
        font.pixelSize: Type.body
        color: row.usable ? row.fgColor : row.mutedColor
    }

    Text {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: !row.more && text !== ""
        text: row.hint
        font.family: Type.mono
        font.pixelSize: Type.caption
        color: row.mutedColor
    }
    Text {
        id: arrow
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: row.more
        text: "󰅂"
        font.family: Type.glyphs
        font.pixelSize: 14
        color: row.mutedColor
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: row.usable
        cursorShape: Qt.PointingHandCursor
        onClicked: row.activated()
    }
}
