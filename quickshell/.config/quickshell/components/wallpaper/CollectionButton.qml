import QtQuick
import ".."
import "../settings"

// Opens the collections of a wallpaper you have (CollectionMenu): shown while its card is hovered
// and while that menu is open, in the accent when the picture is in any. Its card counts as
// hovered while the pointer is here too (`containsMouse`), or the two would hide and show each other.
Rectangle {
    id: button

    required property WallpaperPage page
    property string path: ""          // the wallpaper in ~/Wallpapers; none, no button
    property bool cardHovered: false
    readonly property bool containsMouse: mouse.containsMouse
    readonly property bool open: path !== "" && page.collectionMenu.isOpen && page.collectionMenu.path === path
    readonly property bool kept: path !== "" && page.collections.holds(path)

    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 8
    width: 28
    height: 28
    radius: page.themeRadius === 0 ? 0 : 14
    color: Qt.rgba(0, 0, 0, mouse.containsMouse || open ? 0.75 : 0.55)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    enabled: path !== ""
    opacity: path !== "" && (cardHovered || mouse.containsMouse || open) ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Label {
        theme: button.page.themeData
        face: "glyphs"
        anchors.centerIn: parent
        text: button.kept ? "󰉋" : "󰉗"
        color: button.kept ? (button.page.themeData.accent ?? Defaults.accent) : Defaults.white
        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        font.pixelSize: Type.icon
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.page.collectionMenu.openFor(button.path, button)
    }
}
