pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Things worth a glance as they happen, in one place, for any layout that shows them (the
// island does; frame and tab don't listen). happened(kind, data):
//   "volume"        { value (0-1, can pass 1), muted }      AudioState.levelChanged
//   "brightness"    { output, value (0-100) }               BrightnessState.levelSet
//   "notification"  { notification }                         Notifications.toastRequested (not with Do Not Disturb)
//   "track"         { title, artist, artUrl, asked }         MediaState.trackChanged
//   "capslock"      { on }                                   the keyboard's Caps Lock light, read only while watchCapsLock
Singleton {
    id: moments

    signal happened(string kind, var data)

    Connections {
        target: AudioState
        function onLevelChanged(): void {
            moments.happened("volume", { value: AudioState.volume, muted: AudioState.muted });
        }
    }
    Connections {
        target: BrightnessState
        function onLevelSet(output: string, value: int): void {
            moments.happened("brightness", { output: output, value: value });
        }
    }
    Connections {
        target: Notifications
        function onToastRequested(notification: var): void {
            moments.happened("notification", { notification: notification });
        }
    }
    Connections {
        target: MediaState
        function onTrackChanged(asked: bool): void {
            moments.happened("track", { title: MediaState.title, artist: MediaState.artist, artUrl: MediaState.artUrl, asked: asked });
        }
    }

    // Caps Lock: the kernel doesn't announce the light, so it is read twice a second, and only
    // while someone shows it (as LockInfo reads it while locked)
    property bool watchCapsLock: false
    property var capsLights: []
    property bool capsLock: false
    property bool capsKnown: false
    onCapsLockChanged: if (capsKnown) happened("capslock", { on: capsLock })

    Process {
        id: findLights
        running: moments.watchCapsLock && moments.capsLights.length === 0
        command: ["sh", "-c", "ls -d /sys/class/leds/*capslock/brightness 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: moments.capsLights = text.split("\n").filter(l => l !== "")
        }
    }
    // The first keyboard's light, read again on each tick (no process)
    FileView {
        id: light
        path: moments.capsLights[0] ?? ""
        printErrors: false
        onLoaded: {
            moments.capsLock = text().trim() !== "0" && text().trim() !== "";
            moments.capsKnown = true;
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: moments.watchCapsLock && moments.capsLights.length > 0
        onTriggered: light.reload()
    }
    onWatchCapsLockChanged: if (!watchCapsLock) capsKnown = false
}
