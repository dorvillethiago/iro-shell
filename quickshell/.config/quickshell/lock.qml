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
    // The picture the desktop shows, tinted to the theme or not (a link wallpaper.py keeps), and
    // the file it was made from
    readonly property url wallpaper: "file://" + Quickshell.env("HOME") + "/.cache/theme/shown-wallpaper"
    readonly property url original: themeData.wallpaper ? "file://" + themeData.wallpaper : ""
    readonly property url blurred: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_blur.jpg"
    readonly property string marker: Quickshell.env("IRO_LOCK_READY") ?? ""

    Component.onCompleted: {
        Quickshell.watchFiles = false;   // no reload while locked
        UserSettings.load();
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        blockLoading: true
        onLoaded: {
            try { root.themeData = JSON.parse(text()); } catch (e) {}
        }
    }

    // The island's shadow, as the desktop has it
    Binding { target: Shadow; property: "chosen"; value: root.themeData.frame_shadow ?? "off" }

    LockAuth {
        id: lockAuth
        onSucceeded: steps.leave()
    }

    LockInfo {
        id: lockInfo
        watchCaps: lockAuth.password !== "" || lockAuth.message !== ""
    }

    LockSteps {
        id: steps
        instant: Quickshell.env("IRO_LOCK_INSTANT") === "1"
        coversReady: covers.instances.length > 0 && covers.instances.every(c => c.ready)
        onEnded: Qt.exit(42)
        onUnlocked: {
            if (root.marker) Quickshell.execDetached(["rm", "-f", root.marker]);
            Sounds.play("unlock");   // only now: nothing about it can keep the screen locked
        }
    }

    WlSessionLock {
        id: lock
        locked: steps.locked
        // lock.sh waits for this before it reports that the screen is locked.
        onSecureStateChanged: {
            steps.secure = secure;
            if (secure && root.marker) Quickshell.execDetached(["touch", root.marker]);
        }

        WlSessionLockSurface {
            color: "#111111"

            LockScreen {
                anchors.fill: parent
                themeData: root.themeData
                auth: lockAuth
                info: lockInfo
                leaving: steps.leaving
                wallpaper: root.wallpaper
                original: root.original
                blurred: root.blurred
            }
        }
    }

    Variants {
        id: covers
        model: steps.wantsCovers ? Quickshell.screens : []
        LockCover {
            required property var modelData
            screen: modelData
            themeData: root.themeData
            auth: lockAuth
            wallpaper: root.wallpaper
            original: root.original
            blurred: root.blurred
            duration: steps.fade
            locked: steps.secure
            opaque: steps.covered
            letThrough: steps.revealing
            onDrew: steps.drawn()
        }
    }
}
