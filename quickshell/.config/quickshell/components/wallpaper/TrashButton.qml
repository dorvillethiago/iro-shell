import QtQuick
import ".."
import "../settings"

// Moves a wallpaper you have to the trash, from where the file manager can bring it back.
// Shown while its card is hovered; never on the wallpaper in use.
Rectangle {
    id: trash

    required property WallpaperPage page
    property string path: ""
    property bool cardHovered: false
    readonly property bool containsMouse: mouse.containsMouse
    readonly property bool shown: path !== "" && path !== page.activePath && (cardHovered || mouse.containsMouse)

    width: 28
    height: 28
    radius: page.themeRadius === 0 ? 0 : 14
    color: mouse.containsMouse ? (page.themeData.urgent ?? Defaults.urgent) : Qt.rgba(0, 0, 0, 0.55)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    enabled: shown
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Label {
        theme: trash.page.themeData
        face: "glyphs"
        anchors.centerIn: parent
        text: "󰩺"
        color: Defaults.white
        font.pixelSize: Type.icon
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: trash.page.trash(trash.path)
    }
}
