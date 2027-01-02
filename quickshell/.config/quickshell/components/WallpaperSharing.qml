pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keeps the wallpapers and collections the same on several computers, through the folder chosen in
// Settings > Wallpaper > Share (theme/shared.py does the copying). A drive says nothing of what
// other computers put there, and asking all the time would keep it awake: it looks after login,
// when the wallpapers are opened and after a change here. In the shell only; Settings asks by IPC.
Singleton {
    id: sharing

    readonly property string folder: UserSettings.values.wallpaper_folder ?? ""
    property int settle: 10000      // after login, which has enough to do
    property int retry: 60000       // a drive that wasn't there at login yet: once more
    property int pause: 1500        // several changes in a row are one
    property bool started: false
    property bool running: false    // our own flag: Process.running turns true late
    property bool again: false
    signal synced()                 // the collections may have a file now

    function begin(): void { first.start(); }
    function sync(): void {
        if (!started || folder === "") return;
        if (running) again = true;
        else soon.restart();
    }
    onFolderChanged: sync()

    Timer {
        id: first
        interval: sharing.settle
        onTriggered: {
            sharing.started = true;
            late.armed = true;
            sharing.sync();
        }
    }
    Timer {
        id: late
        property bool armed: false
        interval: sharing.retry
        onTriggered: sharing.sync()
    }
    Timer {
        id: soon
        interval: sharing.pause
        onTriggered: {
            if (sharing.running || sharing.folder === "") return;
            sharing.running = true;
            proc.running = true;
        }
    }
    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/theme/shared.py", "sync"]
        stdout: StdioCollector { id: out }
        onExited: {
            sharing.running = false;
            sharing.synced();
            if (late.armed && out.text.includes('"missing"')) late.start();
            late.armed = false;
            if (sharing.again) {
                sharing.again = false;
                Qt.callLater(sharing.sync);
            }
        }
    }
}
