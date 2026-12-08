import QtQuick
import ".."

// The lock screen's picture without its words: wallpaper, frame and side bar. The cover that
// fades in before locking and out after it shows exactly the same.
Item {
    id: scene
    required property var themeData
    required property var info
    property url wallpaper
    property url blurred
    property var today: new Date()
    property bool asking: false     // a password is being typed
    property bool leaving: false
    readonly property bool ready: String(wallpaper) === "" || sharp.status === Image.Ready || sharp.status === Image.Error
    // Not before the first picture: the lock's has to look like the cover's from its first frame.
    property bool settled: false
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int side: themeData.sidebar_width ?? 50

    onReadyChanged: if (ready) Qt.callLater(() => scene.settled = true)
    Component.onCompleted: if (ready) Qt.callLater(() => scene.settled = true)

    FontLoader {
        id: cjkFont
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }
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
    // The frame's shadow, as on the desktop; there from the first frame, like the picture
    FrameShadow {
        anchors.fill: parent
        themeData: scene.themeData
        animated: scene.settled
        openX: scene.side + scene.pad
        openY: scene.pad
        openW: scene.width - scene.side - 2 * scene.pad
        openH: scene.height - 2 * scene.pad
        openR: scene.themeData.container_radius ?? 16
    }
    // The desktop's frame, in the same place
    ChassisCutout {
        cutoutX: scene.side + scene.pad
        cutoutY: scene.pad
        cutoutW: scene.width - scene.side - 2 * scene.pad
        cutoutH: scene.height - 2 * scene.pad
        cornerR: scene.themeData.container_radius ?? 16
        chassisBg: scene.themeData.background ?? Defaults.background
    }
    LockRail {
        width: scene.side + scene.pad
        height: parent.height
        themeData: scene.themeData
        info: scene.info
        today: scene.today
        kanjiFont: cjkFont.name
        leaving: scene.leaving
    }
}
