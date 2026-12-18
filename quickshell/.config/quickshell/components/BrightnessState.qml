pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The brightness of every screen: the hardware's where it can be set, and where it can't,
// how far the shell dims the picture (DimOverlay).
Singleton {
    id: state

    // Not readonly, so that tests can hand in their own.
    property var outputs: Quickshell.screens.map(s => ({ name: s.name, model: s.model }))
    property var hardware: []     // { id, output, value }, from brightness.py
    property bool looked: false   // looking can take seconds
    property bool looking: false
    property bool again: false    // asked to look while something else was running
    property string error: ""
    property var touched: ({})    // id -> value set while looking: newer than what is read
    property var pending: ({})    // id -> value; the hardware takes one change at a time
    property bool busy: false     // Process.running turns true too late to tell
    readonly property bool saving: busy || Object.keys(pending).length > 0

    signal surfaceOpened()   // something opened that would lie above the dimming

    readonly property int lowest: 5
    readonly property int lowestDim: 20   // darker, and the way back is hard to see

    readonly property var script: ["python3", Quickshell.shellPath("scripts/brightness.py")]

    // { id, output, name, value, dims }; nothing until it is known which ones need dimming.
    readonly property var screens: !looked ? [] : outputs.map(o => {
        const hw = hardwareOf(o.name);
        return { id: hw?.id ?? "dim:" + o.name, output: o.name, name: o.model || o.name,
                 value: hw?.value ?? dimmed[o.name] ?? 100, dims: !hw };
    })

    readonly property var dimmed: JSON.parse(kept.dims || "{}")

    PersistentProperties {
        id: kept
        reloadableId: "brightness"
        property string dims: "{}"   // output -> percent, as text: objects don't survive a reload
    }

    Component.onCompleted: refresh()
    onOutputsChanged: refresh()

    // The built-in panel is the output named eDP, LVDS or DSI.
    function hardwareOf(output: string): var {
        return hardware.find(s => s.output !== "" && s.output === output)
            ?? (/^(eDP|LVDS|DSI)/.test(output) ? hardware.find(s => s.id.startsWith("panel:")) : undefined);
    }

    function screenOf(output: string): var {
        return screens.find(s => s.output === output) ?? null;
    }

    function dimOf(output: string): real {
        const s = screenOf(output);
        return s?.dims ? 1 - s.value / 100 : 0;
    }

    function glyph(output: string): string {
        const value = screenOf(output)?.value ?? 100;
        return value < 34 ? "󰃞" : value < 67 ? "󰃟" : "󰃠";
    }

    // Screens come and go, and monitors have buttons of their own.
    function refresh(): void {
        if (looking || saving) {
            again = true;
            return;
        }
        again = false;
        looking = true;
        touched = ({});
        listProc.running = true;
    }

    // A screen's brightness was set here (0-100), for whatever shows the change (Moments)
    signal levelSet(string output, int value)

    function set(output: string, value: real): void {
        const s = screenOf(output);
        if (!s) return;
        const v = Math.round(Math.max(s.dims ? lowestDim : lowest, Math.min(100, value)));
        error = "";
        levelSet(output, v);
        if (s.dims) {
            kept.dims = JSON.stringify(Object.assign({}, dimmed, { [output]: v }));
            return;
        }
        hardware = hardware.map(h => h.id === s.id ? Object.assign({}, h, { value: v }) : h);
        touched = Object.assign({}, touched, { [s.id]: v });
        pending = Object.assign({}, pending, { [s.id]: v });
        flush();
    }

    function step(output: string, delta: int): void {
        const s = screenOf(output);
        if (s) set(output, s.value + delta);
    }

    function flush(): void {
        const id = Object.keys(pending)[0];
        if (busy || id === undefined) return;
        const value = pending[id];
        const rest = Object.assign({}, pending);
        delete rest[id];
        busy = true;
        pending = rest;
        setProc.command = script.concat(["set", id, String(value)]);
        setProc.running = true;
    }

    function next(): void {
        flush();
        if (again) refresh();
    }

    Process {
        id: listProc
        command: state.script.concat(["list"])
        stdout: StdioCollector { id: listOut }
        onExited: {
            try {
                state.hardware = JSON.parse(listOut.text).map(s => Object.assign(s, { value: state.touched[s.id] ?? s.value }));
            } catch (e) {
                state.error = "The screens couldn't be read.";
            }
            state.looking = false;
            state.looked = true;
            Qt.callLater(state.next);   // once this process can be started again
        }
    }

    Process {
        id: setProc
        stderr: StdioCollector { id: setErr }
        onExited: code => {
            state.busy = false;
            if (code !== 0) {
                state.error = setErr.text.trim().split("\n").pop() || "Error: the screen didn't answer";
                state.again = true;   // show what it really is
            }
            Qt.callLater(state.next);
        }
    }
}
