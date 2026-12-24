import QtQuick
import ".."

// The lock screen's picture: the wallpaper just as the desktop shows it, blurred while a password
// is typed. The cover that fades in before locking and out after it shows exactly the same.
Item {
    id: scene
    required property var themeData
    property url wallpaper          // as the desktop shows it, tinted to the theme or not
    property url original           // the picture itself, when that one can't be read
    property url blurred
    property bool asking: false     // a password is being typed
    property bool unreadable: false
    readonly property url picture: String(wallpaper) === "" || unreadable ? original : wallpaper
    readonly property bool last: String(picture) === String(original) || String(original) === ""   // nothing else to try
    readonly property bool ready: String(picture) === "" || sharp.status === Image.Ready || (last && sharp.status === Image.Error)
    // Not before the first picture: the lock's has to look like the cover's from its first frame.
    property bool settled: false

    onWallpaperChanged: unreadable = false
    onReadyChanged: if (ready) Qt.callLater(() => scene.settled = true)
    Component.onCompleted: if (ready) Qt.callLater(() => scene.settled = true)

    Rectangle {
        anchors.fill: parent
        color: scene.themeData.surface ?? Defaults.surface
    }
    Image {
        anchors.fill: parent
        source: scene.blurred
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Image {
        id: sharp
        anchors.fill: parent
        source: scene.picture
        // Large pictures are read at the size they are shown.
        sourceSize.width: scene.width
        sourceSize.height: scene.height
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        onStatusChanged: if (status === Image.Error && !scene.last) scene.unreadable = true
        opacity: status === Image.Ready && !scene.asking ? 1 : 0
        Behavior on opacity {
            enabled: scene.settled
            NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeInOut }
        }
    }
    // Under the password, a little darker
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, scene.asking ? 0.28 : 0)
        Behavior on color { ColorAnimation { duration: Motion.durSlow } }
    }
}
