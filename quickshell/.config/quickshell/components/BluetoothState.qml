pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Bluetooth for the bar and its popover: the adapter, its devices and the pairing helper.
Singleton {
    id: bt

    // Not readonly, so that tests can hand in their own.
    property var adapter: Bluetooth.defaultAdapter
    property var devices: adapter?.devices?.values ?? []

    property bool open: false       // the popover is showing
    property bool adding: false     // looking for new devices
    property string error: ""
    property string unit: ""        // the service's state, read only without an adapter
    property string sysfs: "/sys/class/bluetooth"
    property string hardware: ""    // "yes" or "no", once it has been looked up
    property bool settled: false    // from then on, changes are animated
    property var question: null     // what the pairing helper asks: { id, kind, device, code }
    property var asked: ({})        // device path -> "connect" or "pair", until it settles
    property bool agentReady: false
    property bool agentStopping: false   // the old one hasn't exited yet
    property var waitingPair: null  // to pair once the helper is ready

    readonly property bool present: adapter !== null || hardware !== "no"
    readonly property bool blocked: adapter?.state === BluetoothAdapterState.Blocked
    readonly property bool on: adapter?.enabled ?? false
    readonly property var paired: sorted(devices.filter(d => d.paired || d.connected))
    readonly property var nearby: sorted(devices.filter(d => !d.paired && !d.connected && d.deviceName !== ""))
    readonly property var connected: paired.filter(d => d.connected)
    readonly property string glyph: !on ? "󰂲" : connected.length > 0 ? "󰂱" : "󰂯"
    readonly property string message: blocked ? "Bluetooth is blocked by a switch or airplane mode."
        : adapter ? ""
        : hardware === "no" ? "This computer has no Bluetooth adapter."
        : unit === "" ? ""
        : unit.startsWith("not-found") ? "Bluetooth needs the bluez package."
        : !unit.endsWith("\nactive") ? "The Bluetooth service isn't running."
        : "No Bluetooth adapter found."

    function sorted(list): var {
        return list.slice().sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name));
    }

    function icon(kind: string): string {
        if (kind.startsWith("audio-head")) return "󰋋";
        if (kind.startsWith("audio")) return "󰓃";
        if (kind === "input-keyboard") return "󰌌";
        if (kind === "input-mouse") return "󰍽";
        if (kind === "input-gaming") return "󰊴";
        if (kind === "phone") return "󰄜";
        if (kind === "computer") return "󰍹";
        return "󰂯";
    }

    function begin(): void {
        open = true;
        error = "";
        look();
        if (on) startAgent();
    }

    // Nothing goes on in the background: what can't be seen can't be answered.
    function end(): void {
        open = false;
        stopAdding();
        waitingPair = null;
        reply(false);
        for (const d of devices)
            if (asked[d.dbusPath] === "pair" && d.pairing) d.cancelPair();
        asked = ({});
        stopAgent();
    }

    onOnChanged: {
        if (on) {
            if (open) startAgent();
            return;
        }
        lookTimer.stop();
        adding = false;
        question = null;
        waitingPair = null;
        asked = ({});
        stopAgent();
    }
    // An adapter can be away for a moment, when the computer wakes up.
    onAdapterChanged: {
        if (adapter) lostTimer.stop();
        else lostTimer.restart();
    }
    Component.onCompleted: hardwareProc.running = true

    // /sys can't be watched, so this runs at the start, on opening and when an adapter is lost.
    // Without an adapter BlueZ doesn't start, so the hardware is asked about before its service.
    function look(): void {
        if (adapter) return;
        hardwareProc.running = true;
        if (open) unitProc.running = true;
    }

    function startAgent(): void {
        if (!agentStopping) agent.running = true;
    }

    function stopAgent(): void {
        agentReady = false;
        if (!agent.running) return;
        agentStopping = true;
        agent.running = false;
    }

    function togglePower(): void {
        if (!adapter || blocked) return;
        error = "";
        adapter.enabled = !adapter.enabled;
    }

    function startAdding(): void {
        if (!on) return;
        error = "";
        adding = true;
        adapter.discovering = true;
        lookTimer.restart();
    }

    function stopAdding(): void {
        lookTimer.stop();
        if (!adding) return;
        adding = false;
        if (adapter?.discovering) adapter.discovering = false;
    }

    function ask(device, what): void {
        const next = Object.assign({}, asked);
        if (what === "") delete next[device.dbusPath];
        else next[device.dbusPath] = what;
        asked = next;
    }

    function connectTo(device): void {
        error = "";
        ask(device, "connect");
        device.connect();
    }

    function disconnectFrom(device): void {
        error = "";
        ask(device, "");
        device.disconnect();
    }

    function pair(device): void {
        if (Object.values(asked).includes("pair")) return;   // one at a time: there is one code to show
        error = "";
        ask(device, "pair");
        if (agentReady) {
            device.pair();
        } else {
            waitingPair = device;
            startAgent();
        }
    }

    function cancelPair(device): void {
        ask(device, "");
        if (waitingPair === device) waitingPair = null;
        reply(false);
        if (device.pairing) device.cancelPair();
    }

    function forget(device): void {
        error = "";
        ask(device, "");
        device.forget();
    }

    function sawPairing(device): void {
        if (device.pairing || device.paired || asked[device.dbusPath] !== "pair") return;
        failSoon.device = device;   // the end of pairing can be told before its success
        failSoon.restart();
    }

    function sawPaired(device): void {
        if (!device.paired || asked[device.dbusPath] !== "pair") return;
        question = null;
        device.trusted = true;   // so it may connect by itself
        stopAdding();
        if (device.connected) ask(device, "");
        else connectTo(device);
    }

    function sawState(device): void {
        if (asked[device.dbusPath] !== "connect") return;
        if (device.state === BluetoothDeviceState.Connected) {
            ask(device, "");
        } else if (device.state === BluetoothDeviceState.Disconnected) {
            ask(device, "");
            error = "Couldn't connect to " + device.name + ". Is it on and near?";
        }
    }

    function reply(yes: bool): void {
        const q = question;
        question = null;
        if (q?.kind === "confirm") agent.write(q.id + (yes ? " yes\n" : " no\n"));
    }

    function nameOf(path: string): string {
        return devices.find(d => d.dbusPath === path)?.name ?? "The device";
    }

    function heard(line: string): void {
        let what = null;
        try { what = JSON.parse(line); } catch (e) { return; }
        if (agentStopping) return;
        if (what.kind === "ready") {
            agentReady = true;
            const device = waitingPair;
            waitingPair = null;
            if (device) device.pair();
        } else {
            question = what.kind === "cancel" ? null : what;
        }
    }

    Timer {
        id: failSoon
        property var device: null
        interval: 500
        onTriggered: {
            if (!device || device.paired || device.pairing || bt.asked[device.dbusPath] !== "pair") return;
            bt.ask(device, "");
            bt.question = null;
            bt.error = "Couldn't pair with " + device.name + ". Is it ready to pair?";
        }
    }

    Timer { id: lostTimer; interval: 1500; onTriggered: bt.look() }
    Timer { id: lookTimer; interval: 60000; onTriggered: bt.stopAdding() }

    Instantiator {
        model: ScriptModel { values: bt.devices }
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPairingChanged(): void { bt.sawPairing(modelData); }
            function onPairedChanged(): void { bt.sawPaired(modelData); }
            function onStateChanged(): void { bt.sawState(modelData); }
        }
    }

    Process {
        id: hardwareProc
        command: ["ls", bt.sysfs]   // the folder is missing without the kernel's Bluetooth
        stdout: StdioCollector {
            onStreamFinished: {
                bt.hardware = /^hci\d+$/m.test(text) ? "yes" : "no";
                Qt.callLater(() => bt.settled = true);
            }
        }
    }

    Process {
        id: unitProc
        command: ["systemctl", "show", "-p", "LoadState", "-p", "ActiveState", "--value", "bluetooth.service"]
        stdout: StdioCollector { onStreamFinished: bt.unit = text.trim() }
    }

    Process {
        id: agent
        // setpriv stops it when the shell dies, even from a crash.
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellPath("scripts/bluetooth-agent.py")]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => bt.heard(line) }
        onExited: {
            const planned = bt.agentStopping;
            bt.agentStopping = false;
            bt.agentReady = false;
            bt.question = null;
            if (planned) {
                if (bt.open && bt.on) bt.startAgent();
                return;
            }
            if (!bt.waitingPair) return;
            bt.ask(bt.waitingPair, "");
            bt.waitingPair = null;
            bt.error = "Couldn't start pairing. Is the Bluetooth service running?";
        }
    }
}
