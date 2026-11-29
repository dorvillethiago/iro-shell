import QtQuick
import ".."

// Thin scroll position marker for `view`. Put it in the page's right gutter, never over content.
Rectangle {
    id: pill

    required property Flickable view
    required property var theme

    readonly property bool scrollable: view.visibleArea.heightRatio < 1.0
    width: 3
    radius: 1.5
    y: view.y + view.visibleArea.yPosition * view.height
    height: Math.max(16, view.visibleArea.heightRatio * view.height)
    color: theme.accent ?? Defaults.accent
    opacity: !scrollable ? 0.0 : (view.moving || view.dragging) ? 0.7 : 0.35
    visible: opacity > 0.001

    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
}
