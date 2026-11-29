pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."

// What the lock screen shows besides the time, shared by every monitor. All of it is optional:
// whatever can't be read is left out.
Scope {
    id: info
    property bool watchCaps: false
    property bool capsLock: false
    property var notices: []        // [{ app, count }], newest first
    property var player: null
    readonly property string layout: ((UserSettings.values.layout || UserSettings.systemLayout) ?? "").split(/[:,]/)[0].toUpperCase()
    readonly property int unread: notices.reduce((n, x) => n + x.count, 0)

    // The shell is another process, and may not be running.
    function readNotices(text): void {
        try {
            const list = JSON.parse(text);
            notices = list.filter(x => typeof x.app === "string" && x.count > 0).slice(0, 4);
        } catch (e) {
            notices = [];
        }
    }
    Process {
        id: ask
        command: ["qs", "ipc", "call", "lock", "notices"]
        stdout: StdioCollector { id: answer }
        onExited: code => info.readNotices(code === 0 ? answer.text : "[]")
    }
    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ask.running = true
    }

    // Any keyboard's Caps Lock light. The kernel doesn't announce changes, so it is read while
    // a password is being typed.
    property var lights: []
    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*capslock/brightness"]
        stdout: StdioCollector { onStreamFinished: info.lights = text.trim().split("\n").filter(x => x !== "") }
    }
    Variants {
        id: lamps
        model: info.lights
        FileView {
            required property string modelData
            path: modelData
            blockLoading: true
            printErrors: false
        }
    }
    Timer {
        interval: 250
        running: info.watchCaps
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            let on = false;
            for (const lamp of lamps.instances) {
                lamp.reload();
                if (Number(lamp.text().trim()) > 0) on = true;
            }
            info.capsLock = on;
        }
    }

    // The player that plays, else one that is paused.
    function choose(players): var {
        return players.find(p => p.isPlaying) ?? players.find(p => p.playbackState === MprisPlaybackState.Paused) ?? null;
    }
    Instantiator {
        model: Mpris.players
        Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged(): void { info.player = info.choose(Mpris.players.values); }
        }
        onObjectAdded: info.player = info.choose(Mpris.players.values)
        onObjectRemoved: info.player = info.choose(Mpris.players.values)
    }
}
