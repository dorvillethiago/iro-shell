pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The choices made in Settings that settings/settings.py keeps. Changes show at once and are
// saved one command at a time; if one is refused, the saved values come back.
Singleton {
    id: settings

    property var values: ({})
    property var defaults: ({})
    property bool hasTouchpad: false
    property string systemLayout: ""
    property var layouts: []
    property string error: ""
    readonly property bool ready: Object.keys(defaults).length > 0
    property bool busy: false   // a save is running; Process.running turns true too late to tell
    readonly property bool saving: busy || Object.keys(pending).length > 0
    readonly property int changes: Object.keys(defaults).filter(k => values[k] !== defaults[k]).length

    property var pending: ({})   // changed while a save was running

    readonly property var script: ["python3", Quickshell.env("HOME") + "/dotfiles/settings/settings.py"]

    function set(key, value): void {
        if (!ready || values[key] === value) return;
        error = "";
        values = Object.assign({}, values, { [key]: value });
        pending = Object.assign({}, pending, { [key]: value });
        flush();
    }

    function reset(): void {
        if (busy) return;
        error = "";
        pending = {};
        run(["reset"]);
    }

    function flush(): void {
        const keys = Object.keys(pending);
        if (busy || keys.length === 0) return;
        const args = keys.map(k => k + "=" + pending[k]);
        pending = {};
        run(["set"].concat(args));
    }

    function run(args): void {
        busy = true;
        saveProc.command = script.concat(args);
        saveProc.running = true;
    }

    function load(): void {
        getProc.running = true;
        if (layouts.length === 0) layoutsProc.running = true;
    }

    function layoutName(id): string {
        return layouts.find(l => l.id === id)?.name ?? id;
    }

    Process {
        id: getProc
        command: settings.script.concat(["get"])
        stdout: StdioCollector { id: getOut }
        onExited: code => {
            if (settings.saving) return;   // its answer is newer
            try {
                const data = JSON.parse(getOut.text);
                settings.values = data.values;
                settings.defaults = data.defaults;
                settings.hasTouchpad = data.touchpad;
                settings.systemLayout = data.system_layout;
            } catch (e) {
                settings.error = "Error: couldn't read the settings";
            }
        }
    }

    Process {
        id: layoutsProc
        command: settings.script.concat(["layouts"])
        stdout: StdioCollector { id: layoutsOut }
        onExited: code => {
            try { settings.layouts = JSON.parse(layoutsOut.text); } catch (e) { settings.layouts = []; }
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector { id: saveOut }
        stderr: StdioCollector { id: saveErr }
        onExited: code => {
            settings.busy = false;
            if (code !== 0) {
                settings.pending = {};
                settings.error = saveErr.text.trim().split("\n").pop() || "Error: the settings weren't saved";
                getProc.running = true;
                return;
            }
            try {
                settings.values = Object.assign({}, JSON.parse(saveOut.text).values, settings.pending);
            } catch (e) {
                getProc.running = true;
            }
            Qt.callLater(settings.flush);   // once this process can be started again
        }
    }
}
