import QtQuick

// The room the frame makes for Settings' pages on one screen. Settings is a process of its own
// and draws its pages there, on the frame's glass; the chassis cuts the desktop narrower by
// `width`. It draws nothing itself: the frame around the desktop is its background.
Item {
    id: slot

    // Settings' pages are out on this screen
    property bool open: false
    // Fold at once (the hub folds for a screenshot)
    property bool snap: false
    readonly property int openWidth: SettingsTabs.panelWidth
    // Where its right side is once out (beside the open bar), and so where the pages go, as
    // [x, y, width, height] in the screen: Settings places them there.
    property real openRight: 0
    readonly property var area: [Math.round(openRight - openWidth), Math.round(y), openWidth, Math.round(height)]

    // 0 folded, 1 out. Growing starts at once; folding waits for the pages to fade first
    // (Motion.settingsFoldWait). Which way it goes is read from where it goes: `open` may change
    // after the animation started.
    property real grow: open ? 1 : 0
    Behavior on grow {
        id: fold
        enabled: !slot.snap
        SequentialAnimation {
            PauseAnimation { duration: fold.targetValue > 0 ? 0 : Motion.settingsFoldWait }
            NumberAnimation {
                duration: fold.targetValue > 0 ? Motion.durNormal : Motion.durExit
                easing.type: Motion.easeEmphasized
            }
        }
    }
    readonly property bool folded: grow < 0.01

    width: grow * openWidth
}
