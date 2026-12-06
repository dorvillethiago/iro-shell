import QtQuick
import ".."
import "../settings"

// The star of a wallpaper you have: shown while its card is hovered, and always once starred.
// Its card counts as hovered while the pointer is here too (`containsMouse`), or the two
// would hide and show each other.
Rectangle {
    id: star

    required property WallpaperPage page
    property string path: ""          // the wallpaper in ~/Wallpapers; none, no star
    property bool cardHovered: false
    readonly property bool containsMouse: mouse.containsMouse
    readonly property bool starred: path !== "" && page.isFavorite(path)

    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 8
    width: 28
    height: 28
    radius: page.themeRadius === 0 ? 0 : 14
    color: Qt.rgba(0, 0, 0, mouse.containsMouse ? 0.75 : 0.55)
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    enabled: path !== ""
    opacity: path === "" ? 0 : starred || cardHovered || mouse.containsMouse ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Label {
        id: glyph
        theme: star.page.themeData
        face: "glyphs"
        anchors.centerIn: parent
        text: star.starred ? "󰓎" : "󰓒"
        color: star.starred ? (star.page.themeData.accent ?? Defaults.accent) : Defaults.white
        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        font.pixelSize: Type.icon
    }

    // Given a star, it springs: up quickly, then settles with a bounce.
    property bool ready: false
    Component.onCompleted: ready = true
    onStarredChanged: if (ready && starred && Motion.durFast > 0) pop.restart()
    SequentialAnimation {
        id: pop
        NumberAnimation { target: glyph; property: "scale"; to: 1.4; duration: Motion.durFast; easing.type: Motion.easeSnappy }
        NumberAnimation { target: glyph; property: "scale"; to: 1; duration: Motion.durSlow; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: star.page.toggleFavorite(star.path)
    }
}
