import QtQuick
import ".."

// A level as the island draws it: a round-ended pill that fills from the left, its icon inside
// the fill, the number at the right. Dragged or scrolled; a click on the icon is `iconClicked`
// (the sound mutes there). `value` and `to` share a unit (1 is 100% of the sound; 100 for
// brightness); past `to` it can't go, under `from` neither, and a mark shows 1 when `to` is more
// (the sound above 100%).
Item {
    id: level

    required property var host
    property real value: 0
    property real from: 0
    property real to: 1
    property real full: 1           // where 100% is, for the mark and the number
    property string glyph
    property bool muted: false
    signal moved(real value)
    // A step of the wheel, up (1) or down (-1), from a value: by default 5% of the whole
    property var step: (value, direction) => Math.max(from, Math.min(to, value + direction * 0.05 * to))
    signal iconClicked()
    readonly property real shown: Math.max(0, Math.min(1, value / to))
    readonly property bool dragging: area.pressed
    objectName: "levelPill"

    width: parent?.width ?? 0
    height: 26

    Rectangle {
        id: track
        width: parent.width - 48
        height: parent.height
        radius: level.host.rr(height / 2)
        color: Qt.darker(level.host.surface, 1.25)
        Rectangle {
            id: fill
            // Never shorter than round: the icon sits in it
            width: Math.max(parent.height, parent.width * level.shown)
            height: parent.height
            radius: parent.radius
            color: level.muted ? level.host.idle : level.host.support
            Behavior on width { enabled: !area.pressed; NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        }
        // 100%, where it can go past it
        Rectangle {
            visible: level.to > level.full
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width * level.full / level.to
            width: 2
            height: 10
            radius: level.host.rr(1)
            color: fill.width > x ? level.host.surface : level.host.muted
            opacity: 0.6
        }
        MouseArea {
            id: area
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            property bool onIcon: false
            function valueAt(x: real): real {
                return Math.max(level.from, Math.min(1, x / width) * level.to);
            }
            onPressed: mouse => {
                onIcon = mouse.x < parent.height;
                if (!onIcon) level.moved(valueAt(mouse.x));
            }
            onPositionChanged: mouse => { if (!onIcon) level.moved(valueAt(mouse.x)); }
            onClicked: if (onIcon) level.iconClicked()
            onWheel: wheel => level.moved(level.step(level.value, wheel.angleDelta.y > 0 ? 1 : -1))
        }
        Text {
            textFormat: Text.PlainText
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            text: level.glyph
            color: level.muted ? level.host.fg : level.host.surface
            font.family: Type.glyphs
            font.pixelSize: 14
        }
    }
    Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(level.value / level.full * 100) + "%"
        color: level.host.muted
        font.family: Type.sans
        font.pixelSize: Type.caption
        font.features: { "tnum": 1 }
    }
}
