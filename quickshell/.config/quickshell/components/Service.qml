import QtQuick
import Quickshell
import Quickshell.Io

// A program that runs while `wanted`. It starts again when its arguments change or when it
// ends by itself, and setpriv stops it when the shell dies.
Scope {
    id: service
    required property string program
    property var args: []
    property bool wanted: false
    property string error: ""
    property int retryDelay: 5000
    signal said(string line)       // a line it printed

    property bool busy: false      // Process.running turns true too late to tell
    property bool up: false        // really started: stopped before that, it never says it ended
    property bool stopping: false
    property string started: ""    // the arguments it runs with
    readonly property string goal: wanted ? JSON.stringify(args) : ""

    // Once all of a change is in: `wanted` can turn true before `args` has followed, and it
    // would start with half of them
    onGoalChanged: Qt.callLater(apply)
    Component.onCompleted: apply()

    function apply(): void {
        if (goal === "") error = "";
        if (!busy) {
            if (goal !== "") start();
        } else if (goal !== started && up && !stopping) {
            stopping = true;
            proc.running = false;
        }
    }

    function start(): void {
        if (busy || goal === "") return;
        busy = true;
        stopping = false;
        started = goal;
        proc.command = ["setpriv", "--pdeathsig", "TERM", program].concat(args);
        proc.running = true;
    }

    Process {
        id: proc
        stdout: SplitParser { onRead: line => service.said(line) }
        onStarted: {
            service.up = true;
            alive.restart();
            service.apply();   // what changed while it was starting
        }
        onExited: code => {
            const asked = service.stopping;
            alive.stop();
            service.busy = false;
            service.up = false;
            service.stopping = false;
            if (asked) {
                Qt.callLater(service.start);   // once this process can be started again
                return;
            }
            service.error = code === 127 ? service.program + " is missing: install it, then restart the shell"
                                         : service.program + " stopped unexpectedly; trying again";
            if (code !== 127) retry.restart();
        }
    }
    Timer {
        id: retry
        interval: service.retryDelay
        onTriggered: service.start()
    }
    Timer {
        id: alive   // it runs fine again
        interval: service.retryDelay / 2
        onTriggered: service.error = ""
    }
}
