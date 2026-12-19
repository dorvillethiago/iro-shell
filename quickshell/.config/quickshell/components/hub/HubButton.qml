import QtQuick
import QtQuick.Effects
import ".."

// One icon in the hub's column: a glyph for Iro's own actions, or an app's picture for the
// tray. App pictures are shown in grey until hovered or chosen, so the column stays quiet.
Item {
    id: button

    property string glyph: ""
    property string image: ""
    property bool lit: false         // its view is open
    property bool attention: false
    property int iconSize: 20        // an app's picture; a glyph is a little smaller
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color hoverColor: Defaults.surfaceVariant
    readonly property bool hovered: mouse.containsMouse

    signal clicked(int buttons)
    signal scrolled(int delta, bool horizontal)

    width: 36
    height: 36

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: button.hoverColor
        opacity: button.hovered || button.lit ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    Text {
        anchors.centerIn: parent
        visible: button.glyph !== ""
        text: button.glyph
        font.family: Type.glyphs
        font.pixelSize: button.iconSize - 2
        color: button.lit ? button.accentColor : button.hovered ? button.fgColor : Qt.alpha(button.fgColor, 0.85)
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
    }

    Image {
        id: picture
        anchors.centerIn: parent
        visible: false
        source: button.image
        sourceSize: Qt.size(button.iconSize, button.iconSize)
        width: button.iconSize
        height: button.iconSize
        smooth: true
        asynchronous: true
    }
    MultiEffect {
        anchors.fill: picture
        visible: button.image !== ""
        source: picture
        saturation: button.hovered || button.lit ? 0 : -1
        opacity: button.hovered || button.lit ? 1 : 0.7
        Behavior on saturation { NumberAnimation { duration: Motion.durFast } }
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
    }

    Rectangle {
        objectName: "hubButtonAttention"
        visible: button.attention
        width: 7
        height: 7
        radius: 3.5
        x: parent.width - width - 5
        y: 5
        color: button.accentColor
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => button.clicked(event.button)
        onWheel: event => {
            const horizontal = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y);
            button.scrolled(horizontal ? event.angleDelta.x : event.angleDelta.y, horizontal);
        }
    }
}
