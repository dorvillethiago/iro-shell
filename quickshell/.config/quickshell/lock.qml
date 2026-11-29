pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "components"
import "components/lock"

// The lock screen. scripts/lock.sh runs it as a process of its own, so nothing that happens to
// the shell can unlock it, and starts swaylock if it fails. Only a correct password makes it
// end with status 42; the compositor keeps the screen locked however else it ends.
ShellRoot {
    id: root
    property var themeData: ({})
    property bool unlocked: false

    Component.onCompleted: {
        Quickshell.watchFiles = false;   // no reload while locked
        UserSettings.load();
        lock.locked = true;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        blockLoading: true
        onLoaded: {
            try { root.themeData = JSON.parse(text()); } catch (e) {}
        }
    }

    LockAuth {
        id: auth
        onSucceeded: {
            root.unlocked = true;
            leave.start();
        }
    }

    LockInfo {
        id: info
        watchCaps: auth.password !== "" || auth.message !== ""
    }

    WlSessionLock {
        id: lock
        // lock.sh waits for this before it reports that the screen is locked.
        onSecureStateChanged: {
            const ready = Quickshell.env("IRO_LOCK_READY");
            if (secure && ready) Quickshell.execDetached(["touch", ready]);
        }

        WlSessionLockSurface {
            id: surface
            color: "#111111"

            LockScreen {
                anchors.fill: parent
                themeData: root.themeData
                auth: auth
                info: info
                leaving: root.unlocked
                wallpaper: root.themeData.wallpaper ? "file://" + root.themeData.wallpaper : ""
                blurred: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_blur.jpg"
            }
        }
    }

    // Lets the screen fade, unlocks, and gives the compositor time to hear about it.
    Timer {
        id: leave
        interval: Math.max(1, Motion.durNormal)
        onTriggered: {
            lock.locked = false;
            exit.start();
        }
    }
    Timer {
        id: exit
        interval: 200
        onTriggered: Qt.exit(42)
    }
}
