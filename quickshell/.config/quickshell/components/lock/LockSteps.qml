import QtQuick
import Quickshell
import ".."

// The order of things: cover, lock, and after the right password unlock and uncover. Nothing
// here waits for an animation to finish: timers decide, so a window that never shows up can't
// keep the screen from locking.
Scope {
    id: steps
    property bool instant: false        // before sleep: no fading first
    property bool coversReady: false    // their pictures are loaded
    property bool covered: false
    property bool locked: false
    property bool leaving: false
    property bool revealing: false
    readonly property int fade: Math.min(Math.round(Motion.durSlow * 1.4), 750)
    property bool secure: false         // the compositor says it is locked
    // With `instant` they come once it is locked: a window that appears together with the lock
    // can end up with the keyboard.
    readonly property bool wantsCovers: !instant || secure
    readonly property int longest: 1200  // ms until it locks, whatever happens
    signal unlocked()
    signal ended()

    Component.onCompleted: {
        if (instant) {
            covered = true;
            locked = true;
        } else {
            limit.start();
            patience.start();
            if (coversReady) cover();
        }
    }
    onCoversReadyChanged: if (coversReady) cover()

    function cover(): void {
        if (covered || locked) return;
        covered = true;
        closing.start();
    }
    function lockNow(): void {
        // Once only: a timer still running must not lock again after the password.
        for (const t of [limit, patience, closing]) t.stop();
        covered = true;
        locked = true;
    }
    // Only after the right password.
    function leave(): void {
        if (!locked) return;
        leaving = true;
        parting.start();
    }

    Timer {
        id: limit
        interval: steps.longest
        onTriggered: steps.lockNow()
    }
    Timer {
        id: patience    // a slow picture: the blurred one will do
        interval: 250
        onTriggered: steps.cover()
    }
    Timer {
        id: closing
        interval: steps.fade + 30    // and a frame more
        onTriggered: steps.lockNow()
    }
    Timer {
        id: parting     // the island goes home to rest, and the wallpaper is sharp again
        interval: Math.max(1, Math.min(Motion.homeLean + Motion.durHome + 30, 1200))
        onTriggered: {
            steps.revealing = true;
            steps.locked = false;
            steps.unlocked();
            lift.start();
        }
    }
    // A cover has drawn again. If none does, `lift` goes on without.
    function drawn(): void {
        if (revealing && covered) uncover();
    }
    function uncover(): void {
        lift.stop();
        covered = false;
        end.start();
    }
    Timer {
        id: lift
        interval: 400
        onTriggered: steps.uncover()
    }
    Timer {
        id: end         // the compositor has to hear about unlocking, too
        interval: Math.max(250, steps.fade + 100)
        onTriggered: steps.ended()
    }
}
