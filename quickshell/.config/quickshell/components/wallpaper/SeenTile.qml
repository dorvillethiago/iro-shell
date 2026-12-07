import QtQuick
import ".."

// A picture seen lately, small, from Wallhaven's thumbnail. `marked` outlines it in the accent.
Item {
    id: tile

    required property WallpaperPage page
    required property var entry
    property bool marked: false
    signal picked(var entry)

    readonly property int radius: Math.max(4, page.cardRadius - 4)
    width: 88
    height: Math.round(width * 9 / 16)

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: tile.page.themeData.surface_variant ?? Defaults.surfaceVariant
        clip: true

        Image {
            id: picture
            anchors.fill: parent
            anchors.margins: tile.marked ? 3 : 0
            source: tile.entry.thumb ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 240
            opacity: status === Image.Ready ? (mouse.containsMouse || tile.marked ? 1 : 0.85) : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            Behavior on anchors.margins { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: "transparent"
        border.width: 2
        border.color: tile.page.themeData.accent ?? Defaults.accent
        opacity: tile.marked ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.picked(tile.entry)
    }
}
