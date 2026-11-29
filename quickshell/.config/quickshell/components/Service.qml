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

    property bool busy: false      // Process.running turns true too late to tell
    property bool stopping: false
    property string started: ""    // the arguments it runs with
    readonly property string goal: wanted ? JSON.stringify(args) : ""

    onGoalChanged: apply()
    Component.onCompleted: apply()

    function apply(): void {
        if (goal === "") error = "";
        if (!busy) {
            if (goal !== "") start();
        } else if (goal !== started && !stopping) {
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
        onStarted: alive.restart()
        onExited: code => {
            const asked = service.stopping;
            alive.stop();
            service.busy = false;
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
