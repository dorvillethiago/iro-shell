import QtQuick
import ".."
import "../pages"

// The hover card's right side: a title over a line, something under them, and a picture at the
// edge. What plays and the app in front are both one of these.
Item {
    id: side

    property bool active: false      // the card shows (else a new text goes in at once)
    property color fg: Defaults.foreground
    property color muted: Defaults.foregroundMuted
    // When each part arrives
    required property Stagger wordsIn
    required property Stagger buttonsIn
    required property Stagger pictureIn
    property real shown: 1
    property string title
    property string line
    property real passing: 0         // the words pass with the picture, this far: down, or up below 0
    property bool lined: true
    property bool clickable: false
    default property alias under: underneath.data
    property alias picture: pictureBox.data
    signal clicked()
    anchors.fill: parent
    opacity: shown
    visible: shown > 0
    enabled: shown === 1
    MouseArea {
        x: words.x
        width: side.width - x
        height: parent.height
        cursorShape: Qt.PointingHandCursor
        enabled: side.clickable
        onClicked: side.clicked()
    }
    Column {
        id: words
        anchors.right: pictureBox.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Column {
            anchors.right: parent.right
            spacing: 1
            opacity: side.wordsIn.k
            transform: Translate { y: side.wordsIn.rise }
            SwapText {
                objectName: "hoverTitle"
                anchors.right: parent.right
                width: Math.min(implicitWidth, 180)
                elide: Text.ElideRight
                value: side.title
                instant: !side.active
                from: side.passing || 4
                away: side.passing
                color: side.fg
                font.pixelSize: Type.heading
                font.weight: Type.strong
            }
            SwapText {
                objectName: "hoverLine"
                anchors.right: parent.right
                visible: side.lined
                width: Math.min(implicitWidth, 180)
                elide: Text.ElideRight
                value: side.line
                instant: !side.active
                from: side.passing || 4
                away: side.passing
                delay: side.passing ? 50 : 0
                color: side.muted
                font.pixelSize: Type.caption
            }
        }
        Item {
            id: underneath
            anchors.right: parent.right
            width: childrenRect.width
            height: 28
            opacity: side.buttonsIn.k
            transform: Translate { y: side.buttonsIn.rise }
        }
    }
    Item {
        id: pictureBox
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 72
        height: 72
        opacity: side.pictureIn.k
        transform: Translate { y: side.pictureIn.rise }
    }
}
