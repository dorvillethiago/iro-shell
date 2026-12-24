import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

// Covers one monitor with the lock screen's picture and its island at rest, to fade in before the
// screen locks and out after it unlocks: the windows go and come back, the island seems to stay. A lock can't be see-through, an ordinary window can. It stays behind
// the lock meanwhile, so it is already there when the lock ends.
PanelWindow {
    id: cover
    required property var themeData
    required property LockAuth auth
    property url wallpaper
    property url original
    property url blurred
    property int duration: 0        // of fading in and out
    property bool opaque: false     // hides what is behind
    property bool letThrough: false // the desktop gets keys and clicks again
    property bool locked: false     // the compositor says so
    readonly property alias ready: scene.ready
    signal drew()                   // a frame, once the desktop is let through

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "iro-lock-cover"
    WlrLayershell.layer: WlrLayer.Overlay
    // What is typed right after locking belongs to the lock, not to the window that had the focus.
    // Once locked it must not have the keyboard: the lock's own surface needs it.
    WlrLayershell.keyboardFocus: letThrough || locked ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    mask: letThrough ? nothing : null
    Region { id: nothing }

    Item {
        id: both
        anchors.fill: parent
        opacity: cover.opaque ? 1 : 0
        // As one picture: each fading on its own, the wallpaper would show through the island
        layer.enabled: opacity < 1
        Behavior on opacity { NumberAnimation { duration: cover.duration; easing.type: Motion.easeInOut } }
        LockScene {
            id: scene
            anchors.fill: parent
            themeData: cover.themeData
            wallpaper: cover.wallpaper
            original: cover.original
            blurred: cover.blurred
        }
        LockIsland {
            anchors.fill: parent
            themeData: cover.themeData
            auth: cover.auth
        }
    }
    // While the screen is locked nobody sees this window and it stops drawing. It has to be
    // awake before it can fade.
    Connections {
        target: cover.letThrough ? scene.Window.window : null
        function onFrameSwapped(): void { cover.drew(); }
    }
    FrameAnimation {
        running: cover.letThrough
        onTriggered: scene.Window.window?.update()
    }
    LockInput {
        auth: cover.auth
        // Nothing is checked before the screen is locked. After that it is, in case the keys
        // still come here: whoever types the right password has to get in.
        sends: cover.locked
        Component.onCompleted: forceActiveFocus()
    }
}
