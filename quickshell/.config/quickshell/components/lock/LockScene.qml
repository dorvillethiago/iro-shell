import QtQuick
import ".."

// The lock screen's picture without its words: the wallpaper, shaded. The cover that
// fades in before locking and out after it shows exactly the same.
Item {
    id: scene
    required property var themeData
    property url wallpaper
    property url blurred
    property bool asking: false     // a password is being typed
    readonly property bool ready: String(wallpaper) === "" || sharp.status === Image.Ready || sharp.status === Image.Error
    // Not before the first picture: the lock's has to look like the cover's from its first frame.
    property bool settled: false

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
        source: scene.wallpaper
        // Large pictures are read at the size they are shown.
        sourceSize.width: scene.width
        sourceSize.height: scene.height
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready && !scene.asking ? 1 : 0
        Behavior on opacity {
            enabled: scene.settled
            NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeInOut }
        }
    }
    // Keeps the corners readable on any picture
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, scene.asking ? 0.32 : 0.10)
        Behavior on color { ColorAnimation { duration: Motion.durSlow } }
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: parent.height * 0.65
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.72) }
        }
    }
}
