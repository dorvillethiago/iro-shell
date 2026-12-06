import QtQuick
import ".."

// Thin scroll position marker for `view`, a sibling of it. Put it in the gutter beside the view,
// never over content. Shown only while the view can scroll. It can be grabbed and dragged to
// scroll, and widens while the pointer is on it.
Rectangle {
    id: pill

    required property Flickable view
    required property var theme
    property int wideWidth: 6     // while hovered or dragged
    property int grabWidth: 12    // the invisible area that can be grabbed, centered on the marker
    readonly property bool scrollable: view.visibleArea.heightRatio < 1.0
    readonly property bool active: grab.containsMouse || grab.pressed

    width: active ? wideWidth : 3
    radius: width / 2
    y: view.y + view.visibleArea.yPosition * view.height
    height: Math.max(16, view.visibleArea.heightRatio * view.height)
    color: theme.accent ?? Defaults.accent
    opacity: !scrollable ? 0.0 : active ? 0.9 : (view.moving || view.dragging) ? 0.7 : 0.35
    visible: opacity > 0.001

    Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    MouseArea {
        id: grab
        anchors.horizontalCenter: parent.horizontalCenter
        width: pill.grabWidth
        height: parent.height
        enabled: pill.scrollable
        hoverEnabled: true
        preventStealing: true

        // Measured in the marker's parent, which doesn't move while the marker does.
        property real startY: 0
        property real startContentY: 0

        onPressed: mouse => {
            startY = mapToItem(pill.parent, 0, mouse.y).y;
            startContentY = pill.view.contentY;
        }
        onPositionChanged: mouse => {
            if (!pressed) return;
            const v = pill.view;
            const dy = mapToItem(pill.parent, 0, mouse.y).y - startY;
            // The marker moves by view.height for every contentHeight of content.
            const to = startContentY + dy * v.contentHeight / v.height;
            // The same ends as the wheel's, margins included (pages keep room above their footer).
            const first = v.originY - v.topMargin, last = v.originY + v.contentHeight + v.bottomMargin - v.height;
            v.contentY = Math.max(first, Math.min(last, to));
        }
    }
}
