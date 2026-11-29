import QtQuick
import ".."

// A level bar to drag or scroll, with an icon and a percentage.
Rectangle {
    id: track

    required property AudioPopover page
    property string icon: ""
    property real value: 0
    property bool muted: false
    property bool dragging: false
    signal moved(real value)
    signal stepped(real delta)

    width: parent?.width ?? 0
    height: 24
    radius: track.page.cornerRadius === 0 ? 0 : Math.min(12, track.page.cornerRadius)
    color: Qt.rgba(255, 255, 255, 0.05)
    border.color: mouseArea.containsMouse ? track.page.accentColor : track.page.borderColor
    border.width: 1
    clip: true

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    // Progress Fill Bar
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.max(0, Math.min(parent.width, parent.width * track.value))
        radius: track.page.cornerRadius === 0 ? 0 : Math.min(12, track.page.cornerRadius)
        color: track.muted ? track.page.mutedColor : track.page.accentColor
        opacity: track.muted ? 0.35 : 0.85

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        Behavior on width {
            enabled: !track.dragging
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
    }

    // Slider Text Overlay
    Item {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: track.icon
            font.family: Type.glyphs
            font.pixelSize: 11
            color: track.muted ? track.page.urgentColor :
                   (track.value > 0.15 ? Defaults.accentText : track.page.fgColor)
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(track.value * 100) + "%"
            font.family: Type.mono
            font.pixelSize: Type.badge
            font.bold: true
            color: track.muted ? track.page.mutedColor :
                   (track.value > 0.85 ? Defaults.accentText : track.page.fgColor)
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function updateFromMouse(mouseX): void {
            let ratio = Math.max(0.0, Math.min(1.0, mouseX / track.width));
            track.moved(ratio);
        }

        onPressed: mouse => {
            track.dragging = true;
            updateFromMouse(mouse.x);
        }
        onPositionChanged: mouse => {
            if (pressed) {
                updateFromMouse(mouse.x);
            }
        }
        onReleased: track.dragging = false
        onCanceled: track.dragging = false
        onWheel: wheel => {
            if (wheel.angleDelta.y > 0) {
                track.stepped(0.05);
            } else if (wheel.angleDelta.y < 0) {
                track.stepped(-0.05);
            }
        }
    }
}
