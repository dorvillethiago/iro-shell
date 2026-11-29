pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Plays the microphone on the current output, so you can hear yourself. Always starts off.
Singleton {
    id: monitor

    readonly property string nodeName: "iro-mic-monitor"
    readonly property real startVolume: 0.3
    property bool on: false
    property bool stopping: false   // the old process hasn't exited yet
    property string error: ""

    readonly property PwNode node: Pipewire.nodes.values.find(n => n.isStream && n.name === monitor.nodeName) ?? null
    readonly property real volume: node?.audio?.volume ?? startVolume

    PwObjectTracker {
        objects: monitor.node ? [monitor.node] : []
    }

    function turnOn(): void {
        if (on || stopping) return;
        error = "";
        on = true;
        loopback.running = true;
    }

    function turnOff(): void {
        error = "";
        if (!on) return;
        on = false;
        stopping = loopback.running;
        loopback.running = false;
    }

    function toggle(): void {
        if (on) turnOff();
        else turnOn();
    }

    function setVolume(value): void {
        if (node?.audio) node.audio.volume = Math.max(0, Math.min(1, value));
    }

    Process {
        id: loopback
        // setpriv stops it when the shell dies, even from a crash. The first volume is part of
        // the stream's properties: setting it afterwards lets a moment through at 100%. They
        // are linear, and the slider is cubic.
        readonly property string first: Math.pow(monitor.startVolume, 3).toFixed(6)
        command: ["setpriv", "--pdeathsig", "TERM", "pw-loopback", "-n", "iro-mic-loopback", "-l", "20",
            "-o", "{ node.name=" + monitor.nodeName + " node.description=\"Mic monitor\" state.restore-props=false "
                + "node.param.Props={ channelVolumes=[ " + first + " " + first + " ] } }"]
        onExited: code => {
            monitor.stopping = false;
            if (!monitor.on) return;
            monitor.on = false;
            monitor.error = code === 127 ? "pw-loopback is missing: install pipewire-utils"
                                         : "Listening stopped: the audio server closed it";
        }
    }
}
